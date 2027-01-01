import 'package:get/get.dart';
import 'package:zchat/api/user.dart';
import 'package:zchat/model/user.dart';
import 'package:zchat/stores/token.dart';

// 用户信息store
class UserController extends GetxController {
  // 用户信息
  final userInfo = (null as UserInfo?).obs;
  // 加载状态，供页面区分“正在加载”和“加载失败可重试”
  final loading = false.obs;
  final loadFailed = false.obs;

  // 获取用户信息
  Future<void> getUserInfo({String? expectedToken}) async {
    final token = expectedToken ?? tokenManager.getToken();
    loading.value = true;
    loadFailed.value = false;
    try {
      final info = await getUserInfoApi();
      if (tokenManager.getToken() != token) {
        return;
      }
      userInfo.value = info;
    } catch (_) {
      if (tokenManager.getToken() != token) {
        return;
      }
      loadFailed.value = true;
      rethrow;
    } finally {
      if (tokenManager.getToken() == token) {
        loading.value = false;
      }
    }
  }
}
