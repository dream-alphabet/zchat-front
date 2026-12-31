import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zchat/stores/token.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('读取本地存储失败时 init 按未登录处理，不读取安全存储旧 token', () async {
    const prefsChannel = MethodChannel('plugins.flutter.io/shared_preferences');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(prefsChannel, (call) async {
      throw PlatformException(code: 'boom');
    });
    String? stored = 'old-secure-token';
    const secureChannel = MethodChannel(
      'plugins.it_nomads.com/flutter_secure_storage',
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(secureChannel, (call) async {
      if (call.method == 'read') return stored;
      if (call.method == 'delete') {
        stored = null;
        return null;
      }
      if (call.method == 'write') {
        stored = (call.arguments as Map)['value'] as String?;
        return null;
      }
      return null;
    });

    await tokenManager.init();

    expect(tokenManager.getToken(), isEmpty);
    expect(stored, 'old-secure-token');
  });
}
