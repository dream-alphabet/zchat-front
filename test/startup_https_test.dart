import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zchat/main.dart' as app;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('runApp 前安装内置 CA 的 HttpOverrides', () async {
    const pathChannel = MethodChannel('plugins.flutter.io/path_provider');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      pathChannel,
      (call) async => Directory.systemTemp.createTempSync('zchat_https_test_').path,
    );
    HttpOverrides.global = null;
    addTearDown(() => HttpOverrides.global = null);

    await app.initializeBeforeRunApp();

    expect(HttpOverrides.current, isNotNull);
  });
}
