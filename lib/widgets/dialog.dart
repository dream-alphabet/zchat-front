import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:zchat/theme/app_theme.dart';

// Material 3 对话框：牌子色由主题 token 控制，破坏性操作保留 danger 文案色
Future<T?> showAppDialog<T>({
  required BuildContext context,
  String? title,
  required String content,
  List<AppDialogAction> actions = const [],
  bool barrierDismissible = false,
}) {
  return showDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    builder: (ctx) {
      final palette = AppPalette.of(ctx);
      return AlertDialog(
        backgroundColor: palette.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16.r),
        ),
        title: (title == null || title.isEmpty)
            ? null
            : Text(
                title,
                textAlign: TextAlign.center,
                style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                      color: palette.textPrimary,
                    ),
              ),
        content: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: 360.h),
          child: SingleChildScrollView(
            child: Text(
              content,
              textAlign: TextAlign.center,
              style: Theme.of(ctx).textTheme.bodyMedium?.copyWith(
                    height: 1.45,
                    color: palette.textSecondary,
                  ),
            ),
          ),
        ),
        actions: [
          for (final action in actions)
            _buildActionButton<T>(ctx, action, palette),
        ],
        actionsPadding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 4.h),
        actionsAlignment: MainAxisAlignment.end,
      );
    },
  );
}

// 对话框按钮：Material TextButton（取消用次要色，确认用主色/危险色）
Widget _buildActionButton<T>(
  BuildContext context,
  AppDialogAction action,
  AppPalette palette,
) {
  final color = switch (action.style) {
    AppDialogActionStyle.primary => palette.link,
    AppDialogActionStyle.danger => palette.dangerText,
    AppDialogActionStyle.normal => palette.textSecondary,
  };
  return TextButton(
    onPressed: () {
      Navigator.pop(context, action.result);
      action.onTap?.call();
    },
    style: TextButton.styleFrom(
      foregroundColor: color,
      minimumSize: Size(48.w, 48.h),
      padding: EdgeInsets.symmetric(horizontal: 14.w),
    ),
    child: Text(
      action.label,
      style: Theme.of(context).textTheme.labelLarge?.copyWith(color: color),
    ),
  );
}

enum AppDialogActionStyle { normal, primary, danger }

class AppDialogAction<T> {
  final String label;
  final T? result;
  final VoidCallback? onTap;
  final AppDialogActionStyle style;

  const AppDialogAction(
    this.label, {
    this.result,
    this.onTap,
    this.style = AppDialogActionStyle.primary,
  });
}

// 弹出内容dialog(查看完整文本)
Future<void> showContentDialog(
  BuildContext context, {
  required String title,
  required String content,
}) {
  return showAppDialog<void>(
    context: context,
    title: title,
    content: content,
    actions: [
      AppDialogAction('关闭', style: AppDialogActionStyle.primary),
    ],
  );
}

// 弹出确认dialog：破坏性操作请传 confirmText（如"退出登录"/"删除"）并设 destructive: true
Future<bool?> showPromptDialog(
  BuildContext context,
  String content, {
  bool showCancel = false,
  VoidCallback? onCancel,
  VoidCallback? onConfirm,
  String confirmText = '确定',
  bool destructive = false,
}) {
  return showAppDialog<bool>(
    context: context,
    content: content,
    actions: [
      if (showCancel)
        AppDialogAction<bool>(
          '取消',
          result: false,
          onTap: onCancel,
          style: destructive
              ? AppDialogActionStyle.normal
              : AppDialogActionStyle.primary,
        ),
      AppDialogAction<bool>(
        confirmText,
        result: true,
        onTap: onConfirm,
        style: destructive
            ? AppDialogActionStyle.danger
            : AppDialogActionStyle.primary,
      ),
    ],
  );
}
