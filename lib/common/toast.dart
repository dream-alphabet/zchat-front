import 'dart:async';

import 'package:fluttertoast/fluttertoast.dart';
import 'package:flutter/material.dart';
import 'package:zchat/routes/index.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

// 全局Toast工具类
class ToastUtils {
  static late FToast _fToast;
  static bool _isShow = false;
  // 正在显示期间的后续消息排队，避免"发送失败"紧接"发送成功"被静默吞掉
  static final List<_ToastItem> _queue = [];
  static Timer? _hideTimer;

  // 初始化全局 FToast
  static void init([BuildContext? context]) {
    _fToast = FToast();
    // 使用全局上下文初始化
    _fToast.init(context ?? globalNavigatorKey.currentContext!);
  }

  static Widget _buildToast(String msg) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 20.w, vertical: 12.h),
      decoration: BoxDecoration(
        color: Colors.black54,
        borderRadius: BorderRadius.circular(8.r),
      ),
      child: Text(msg, style: TextStyle(color: Colors.white)),
    );
  }

  static void _showNext() {
    if (_isShow || _queue.isEmpty) return;
    final item = _queue.removeAt(0);
    _isShow = true;
    _fToast.showToast(
      child: _buildToast(item.msg),
      gravity: ToastGravity.CENTER,
      toastDuration: item.duration,
    );
    _hideTimer?.cancel();
    _hideTimer = Timer(item.duration, () {
      _isShow = false;
      _hideTimer = null;
      _showNext();
    });
  }

  // 显示全局Toast
  static void showGlobalToast({
    required String msg,
    Duration duration = const Duration(milliseconds: 1500),
  }) {
    // 队列过长时丢弃最旧的，只保留最近 3 条
    if (_queue.length >= 3) {
      _queue.removeAt(0);
    }
    _queue.add(_ToastItem(msg, duration));
    _showNext();
  }

  // 显示全局Toast(Future版), 返回值为是否真的弹出了toast；与队列共用同一个显示状态机，避免两个定时器互相清零
  static Future<bool> showGlobalToastAsync({
    required String msg,
    Duration duration = const Duration(milliseconds: 1500),
  }) async {
    if (_isShow) {
      return false;
    }
    _queue.insert(0, _ToastItem(msg, duration));
    _showNext();
    await Future.delayed(duration);
    return true;
  }
}

class _ToastItem {
  final String msg;
  final Duration duration;

  _ToastItem(this.msg, this.duration);
}
