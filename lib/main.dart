import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get_storage/get_storage.dart';
import 'package:zchat/common/app_bootstrap.dart';
import 'package:zchat/routes/index.dart';
import 'package:zchat/stores/token.dart';

void main() async {
  // 确保 WidgetsBinding 已初始化
  WidgetsFlutterBinding.ensureInitialized();
  // 初始化 ScreenUtil，必须在 runApp 之前
  ScreenUtil.ensureScreenSize();
  await initializeBeforeRunApp();
  runApp(getRootWidget());
  unawaited(_bootstrap());
}

// runApp 前必须就绪的异步初始化（单独抽出以便回归测试启动顺序）
Future<void> initializeBeforeRunApp() async {
  // MainPage 会在首帧注册 MessageController 并读取本地未读数，存储必须先就绪
  await GetStorage.init();
  // 首帧的 Image.network 会初始化并复用全局 HttpClient，证书必须在 runApp 前生效
  await _initHttpsTrust();
}

Future<void> _bootstrap() async {
  try {
    // 提前初始化 token，保证后续图片/文件请求就能带上登录 token
    await tokenManager.init();
  } finally {
    if (!appReady.isCompleted) appReady.complete();
  }
}

Future<void> _initHttpsTrust() async {
  try {
    // 自签名证书只信任随包内置的 CA（用于局域网/自建 HTTPS 服务）
    final cert = await rootBundle.load('lib/assets/certs/zchat_ca.pem');
    final context = SecurityContext(withTrustedRoots: false);
    context.setTrustedCertificatesBytes(cert.buffer.asUint8List());
    HttpOverrides.global = _ZchatHttpOverrides(context);
  } catch (_) {
    // 证书资源缺失时继续使用系统根证书，由请求层报错
  }
}

class _ZchatHttpOverrides extends HttpOverrides {
  final SecurityContext _context;

  _ZchatHttpOverrides(this._context);

  @override
  HttpClient createHttpClient(SecurityContext? context) {
    return super.createHttpClient(_context);
  }
}
