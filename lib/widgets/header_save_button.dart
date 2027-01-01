import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:zchat/theme/app_theme.dart';

// PageHeader 右上角统一的“完成”按钮：44dp 热区，保存中转圈并禁用
class HeaderSaveButton extends StatelessWidget {
  final bool busy;
  // 未改动时置灰不可点，避免“点一下完成”提交无变化请求
  final bool enabled;
  final VoidCallback onPressed;

  const HeaderSaveButton({
    super.key,
    required this.busy,
    this.enabled = true,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final clickable = enabled && !busy;
    return Semantics(
      button: true,
      label: '保存',
      enabled: clickable,
      excludeSemantics: true,
      onTap: clickable ? onPressed : null,
      child: TextButton(
        onPressed: clickable ? onPressed : null,
        style: TextButton.styleFrom(
          minimumSize: Size(48.w, 48.h),
          padding: EdgeInsets.symmetric(horizontal: 10.w),
          foregroundColor: palette.link,
          disabledForegroundColor: palette.textHint,
        ),
        child: busy
            ? SizedBox(
                width: 16.w,
                height: 16.w,
                child: const CircularProgressIndicator(strokeWidth: 2),
              )
            : const Text('完成'),
      ),
    );
  }
}
