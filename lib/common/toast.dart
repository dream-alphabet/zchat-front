import 'dart:async';

import 'package:flutter/material.dart';
import 'package:zchat/routes/index.dart';

// 全局轻提示：统一走 Material SnackBar（可排队、可被读屏播报）
class ToastUtils {
  // 保留兼容入口：SnackBar 由 MaterialApp.scaffoldMessengerKey 承载，无需单独初始化
  static void init([BuildContext? context]) {}

  // 显示全局 SnackBar
  static void showGlobalToast({
    required String msg,
    Duration duration = const Duration(milliseconds: 1500),
  }) {
    final messenger = globalScaffoldMessengerKey.currentState;
    if (messenger == null) return;
    messenger.showSnackBar(
      SnackBar(
        content: Text(msg),
        duration: duration,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  // 显示全局 SnackBar(Future 版)，返回是否真的弹出了
  static Future<bool> showGlobalToastAsync({
    required String msg,
    Duration duration = const Duration(milliseconds: 1500),
  }) async {
    final messenger = globalScaffoldMessengerKey.currentState;
    if (messenger == null) return false;
    messenger.showSnackBar(
      SnackBar(
        content: Text(msg),
        duration: duration,
        behavior: SnackBarBehavior.floating,
      ),
    );
    await Future.delayed(duration);
    return true;
  }
}
