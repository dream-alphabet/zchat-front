import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:zchat/theme/app_theme.dart';

// 空内容组件：插画 + 一句事实说明 + 可选主操作按钮
class ChatBlank extends StatelessWidget {
  final String msg;
  final String? actionText;
  final VoidCallback? onAction;

  const ChatBlank({
    super.key,
    required this.msg,
    this.actionText,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      spacing: 20.w,
      children: [
        Image.asset(
          'lib/assets/images/chat-blank.png',
          width: 113.w,
          height: 107.w,
        ),
        Text(
          msg,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyMedium!.copyWith(
            height: 1.5,
            color: AppPalette.of(context).textSecondary,
          ),
        ),
        if (actionText != null && onAction != null)
          PrimaryButton(
            text: actionText!,
            width: 140.w,
            height: 48,
            onPressed: onAction,
          ),
      ],
    );
  }
}
