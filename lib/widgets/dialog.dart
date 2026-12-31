import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:zchat/theme/app_theme.dart';

// 自定义对话框：替代系统 CupertinoAlertDialog / AlertDialog，颜色圆角全部走主题 token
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
      return Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        insetPadding: EdgeInsets.symmetric(horizontal: 32.w),
        child: Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(16.r),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(24.w, 24.h, 24.w, 8.h),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (title != null && title.isNotEmpty) ...[
                      Text(
                        title,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 17.sp,
                          fontWeight: FontWeight.w600,
                          color: palette.textPrimary,
                        ),
                      ),
                      SizedBox(height: 10.h),
                    ],
                    ConstrainedBox(
                      constraints: BoxConstraints(maxHeight: 360.h),
                      child: SingleChildScrollView(
                        child: Text(
                          content,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 15.sp,
                            height: 1.45,
                            color: palette.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(height: 8.h),
              Container(
                height: 0.5,
                color: palette.divider,
              ),
              if (actions.length == 1)
                _buildActionButton(ctx, actions.first, expand: true)
              else
                Row(
                  children: [
                    for (var i = 0; i < actions.length; i++) ...[
                      if (i > 0) Container(width: 0.5, height: 52.h, color: palette.divider),
                      Expanded(
                        child: _buildActionButton(ctx, actions[i], expand: false),
                      ),
                    ],
                  ],
                ),
            ],
          ),
        ),
      );
    },
  );
}

// 对话框按钮：文字按钮（取消用次要色，确认用主色/危险色）
Widget _buildActionButton(
  BuildContext context,
  AppDialogAction action, {
  required bool expand,
}) {
  final palette = AppPalette.of(context);
  final color = switch (action.style) {
    AppDialogActionStyle.primary => AppColors.primary,
    AppDialogActionStyle.danger => AppColors.danger,
    AppDialogActionStyle.normal => palette.textSecondary,
  };
  return Semantics(
    button: true,
    label: action.label,
    child: InkWell(
      onTap: () {
        Navigator.pop(context, action.result);
        action.onTap?.call();
      },
      child: SizedBox(
        width: expand ? double.infinity : null,
        height: 52.h,
        child: Center(
          child: Text(
            action.label,
            style: TextStyle(
              fontSize: 16.sp,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ),
      ),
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
