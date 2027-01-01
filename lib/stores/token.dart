import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

// token持久化存储的key
const _tokenKey = 'token';
// 安全存储清理/写入失败标记：存在时忽略安全存储里的旧 token，避免重启后旧账号自动登录
const _tokenClearedKey = 'token_cleared';

// token管理器
class TokenManager {
  final _secureStorage = const FlutterSecureStorage();

  // 内存缓存：getToken 是同步接口，供请求拦截器/图片 URL 立即读取
  String _token = '';
  // 登录态变化通知：离线横幅等需要随 token 清空/设置重建
  final tokenRevision = ValueNotifier<int>(0);
  // 安全存储的写/删按调用顺序串行执行，避免 401 清理和重新登录交错删掉新 token
  Future<void>? _storageQueue;

  Future<void> _enqueueStorage(Future<void> Function() action) {
    final previous = _storageQueue;
    final completer = Completer<void>();
    _storageQueue = completer.future;
    return () async {
      try {
        if (previous != null) {
          await previous;
        }
      } catch (_) {
        // 上一次存储操作失败不能阻塞后续操作
      }
      try {
        await action();
      } finally {
        completer.complete();
      }
    }();
  }

  void _setToken(String value) {
    if (_token == value) return;
    _token = value;
    tokenRevision.value++;
  }

  // 初始化token（从安全存储读取，并迁移旧版本明文 SharedPreferences 里的 token）
  Future<void> init() async {
    // 登录后 MainPage 也会调用 init；已有内存 token 时不能再用存储覆盖，否则安全存储写失败时刚登录的会话会被清掉
    if (_token.isNotEmpty) {
      return;
    }
    // 上次清理/写入失败时安全存储里可能是旧账号 token，必须先忽略并清理
    var wasCleared = false;
    try {
      final prefs = await SharedPreferences.getInstance();
      wasCleared = prefs.getBool(_tokenClearedKey) ?? false;
      if (wasCleared) {
        await prefs.remove(_tokenKey);
      }
    } catch (_) {
      // 本地存储不可用时按未登录处理，不能绕过清理标记去读安全存储里的旧 token
      return;
    }
    if (wasCleared) {
      try {
        await _secureStorage.delete(key: _tokenKey);
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove(_tokenClearedKey);
      } catch (_) {
        // 删除失败时保留标记，下次启动继续忽略旧 token
      }
      _setToken('');
      return;
    }
    try {
      _setToken(await _secureStorage.read(key: _tokenKey) ?? '');
    } catch (_) {
      // 安全存储不可用（如真机 Keystore 异常）时不阻塞首屏，按未登录处理
      _setToken('');
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove(_tokenKey);
        await prefs.setBool(_tokenClearedKey, true);
      } catch (_) {}
      return;
    }
    if (_token.isNotEmpty) {
      return;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final legacy = prefs.getString(_tokenKey) ?? '';
      if (legacy.isNotEmpty) {
        try {
          await _secureStorage.write(key: _tokenKey, value: legacy);
          await prefs.remove(_tokenKey);
          _setToken(legacy);
        } catch (_) {
          // 迁移失败不能继续使用或保留明文 token
          _setToken('');
          try {
            await prefs.remove(_tokenKey);
            await prefs.setBool(_tokenClearedKey, true);
          } catch (_) {}
        }
      }
    } catch (_) {
      // 本地存储不可用时按未登录处理
    }
  }

  // 设置token：安全存储写失败时内存里的 token 仍然生效，只是下次启动需重新登录，不能卡死登录流程
  Future<void> setToken(String token) {
    return _enqueueStorage(() async {
      _setToken(token);
      var written = false;
      try {
        await _secureStorage.write(key: _tokenKey, value: token);
        written = true;
      } catch (_) {
        // 部分设备 Keystore 异常
      }
      try {
        final prefs = await SharedPreferences.getInstance();
        if (written) {
          await prefs.remove(_tokenClearedKey);
        } else {
          // 写入失败：标记安全存储不可信，并尽力删掉旧 token，避免重启后读回旧账号
          await prefs.setBool(_tokenClearedKey, true);
          try {
            await _secureStorage.delete(key: _tokenKey);
          } catch (_) {
            // 旧 token 仍可能残留，由 token_cleared 标记兜底
          }
        }
      } catch (_) {
        // 本地存储不可用时仅内存 token 生效
      }
    });
  }

  // 获取token
  String getToken() {
    return _token;
  }

  // 删除token
  Future<void> removeToken() {
    return _enqueueStorage(() async {
      _setToken('');
      var deleted = false;
      try {
        await _secureStorage.delete(key: _tokenKey);
        deleted = true;
      } catch (_) {
        // 删除失败时由下面的标记兜底
      }
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove(_tokenKey);
        if (deleted) {
          await prefs.remove(_tokenClearedKey);
        } else {
          await prefs.setBool(_tokenClearedKey, true);
        }
      } catch (_) {
        // 本地存储不可用时仅内存 token 生效
      }
    });
  }

  // 文件/媒体请求统一走请求头鉴权，避免 token 出现在 URL 与访问日志里
  Map<String, String> get authHeaders {
    final token = getToken();
    return token.isEmpty ? const {} : {'token': token};
  }
}

// 只有一个实例
final tokenManager = TokenManager();
