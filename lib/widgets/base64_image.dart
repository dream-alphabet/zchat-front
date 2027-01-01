import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:zchat/theme/app_theme.dart';

// base64图片
class Base64Image extends StatelessWidget {
  final String base64String;
  final void Function() onRefreshCaptcha;

  const Base64Image({
    super.key,
    required this.base64String,
    required this.onRefreshCaptcha,
  });

  @override
  Widget build(BuildContext context) {
    if (base64String.isEmpty) {
      return _buildErrorWidget(context);
    }
    // 移除可能的 data:image/...;base64, 前缀
    final String data = base64String.contains(',')
        ? base64String.split(',').last
        : base64String;

    try {
      final Uint8List bytes = base64.decode(data);
      return Semantics(
        button: true,
        label: '刷新验证码',
        excludeSemantics: true,
        onTap: onRefreshCaptcha,
        child: GestureDetector(
          onTap: onRefreshCaptcha,
          child: Image.memory(
            bytes,
            width: 100.w,
            height: 48.w,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => _buildErrorWidget(context),
          ),
        ),
      );
    } catch (e) {
      // 解码失败时显示占位图
      return _buildErrorWidget(context);
    }
  }

  Widget _buildErrorWidget(BuildContext context) {
    final palette = AppPalette.of(context);
    return Semantics(
      button: true,
      label: '刷新验证码',
      excludeSemantics: true,
      onTap: onRefreshCaptcha,
      child: GestureDetector(
        onTap: onRefreshCaptcha,
        child: Container(
          width: 100.w,
          height: 48.w,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: palette.inputBg,
            borderRadius: BorderRadius.circular(8.r),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 4.w,
            children: [
              Icon(Icons.refresh, size: 16.sp, color: palette.textSecondary),
              Text(
                '点击刷新',
                style: Theme.of(context).textTheme.labelMedium!.copyWith(
                  color: palette.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
