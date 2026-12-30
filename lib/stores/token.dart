import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

// token持久化存储的key
const _tokenKey = 'token';

// token管理器
class TokenManager {
  final _secureStorage = const FlutterSecureStorage();

  // 内存缓存：getToken 是同步接口，供请求拦截器/图片 URL 立即读取
  String _token = '';

  // 初始化token（从安全存储读取，并迁移旧版本明文 SharedPreferences 里的 token）
  Future<void> init() async {
    try {
      _token = await _secureStorage.read(key: _tokenKey) ?? '';
    } catch (_) {
      // 安全存储不可用（如真机 Keystore 异常）时不阻塞首屏，按未登录处理
      _token = '';
    }
    if (_token.isNotEmpty) {
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    final legacy = prefs.getString(_tokenKey) ?? '';
    if (legacy.isNotEmpty) {
      _token = legacy;
      try {
        await _secureStorage.write(key: _tokenKey, value: legacy);
        await prefs.remove(_tokenKey);
      } catch (_) {
        // 迁移写入失败时保留旧值，下次启动再试
      }
    }
  }

  // 设置token
  Future<void> setToken(String token) async {
    _token = token;
    await _secureStorage.write(key: _tokenKey, value: token);
  }

  // 获取token
  String getToken() {
    return _token;
  }

  // 删除token
  Future<void> removeToken() async {
    _token = '';
    await _secureStorage.delete(key: _tokenKey);
  }

  // 文件/媒体请求统一走请求头鉴权，避免 token 出现在 URL 与访问日志里
  Map<String, String> get authHeaders {
    final token = getToken();
    return token.isEmpty ? const {} : {'token': token};
  }
}

// 只有一个实例
final tokenManager = TokenManager();
