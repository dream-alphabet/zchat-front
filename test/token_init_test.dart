import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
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

  test('迁移明文 token 到安全存储失败时清掉明文并要求重新登录', () async {
    SharedPreferences.setMockInitialValues({'token': 'legacy-token'});
    const secureChannel = MethodChannel(
      'plugins.it_nomads.com/flutter_secure_storage',
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(secureChannel, (call) async {
      if (call.method == 'read') return null;
      if (call.method == 'write') {
        throw PlatformException(code: 'keystore-unavailable');
      }
      if (call.method == 'delete') return null;
      return null;
    });

    await tokenManager.init();

    expect(tokenManager.getToken(), isEmpty);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('token'), isNull);
    expect(prefs.getBool('token_cleared'), isTrue);
  });

  test('安全存储读取失败时不回退使用明文 token', () async {
    SharedPreferences.setMockInitialValues({'token': 'legacy-token'});
    const secureChannel = MethodChannel(
      'plugins.it_nomads.com/flutter_secure_storage',
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(secureChannel, (call) async {
      if (call.method == 'read') {
        throw PlatformException(code: 'keystore-unavailable');
      }
      if (call.method == 'delete') return null;
      if (call.method == 'write') return null;
      return null;
    });

    await tokenManager.init();

    expect(tokenManager.getToken(), isEmpty);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('token'), isNull);
    expect(prefs.getBool('token_cleared'), isTrue);
  });

  test('删除与重新登录并发时按调用顺序保存新 token', () async {
    SharedPreferences.setMockInitialValues({});
    final deleteStarted = Completer<void>();
    final deleteGate = Completer<void>();
    String? stored = 'old-token';
    const channel = MethodChannel(
      'plugins.it_nomads.com/flutter_secure_storage',
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'read') return stored;
      if (call.method == 'write') {
        stored = (call.arguments as Map)['value'] as String?;
        return null;
      }
      if (call.method == 'delete') {
        if (!deleteStarted.isCompleted) {
          deleteStarted.complete();
          await deleteGate.future;
        }
        stored = null;
        return null;
      }
      return null;
    });
    await tokenManager.setToken('old-token');
    final removing = tokenManager.removeToken();
    await deleteStarted.future;
    final setting = tokenManager.setToken('new-token');
    deleteGate.complete();
    await Future.wait([removing, setting]);

    expect(tokenManager.getToken(), 'new-token');
    expect(stored, 'new-token');
  });
}
