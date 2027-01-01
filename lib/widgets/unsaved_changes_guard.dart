import 'package:flutter/material.dart';
import 'package:zchat/widgets/dialog.dart';

// 返回前检查未保存修改：脏数据时确认放弃，否则直接返回
Future<void> confirmDiscardAndPop(
  BuildContext context, {
  required bool Function() isDirty,
}) async {
  if (!isDirty()) {
    Navigator.pop(context);
    return;
  }
  final discard = await showPromptDialog(
    context,
    '放弃未保存的修改？',
    showCancel: true,
    confirmText: '放弃修改',
    destructive: true,
  );
  if (discard == true && context.mounted) {
    Navigator.pop(context);
  }
}

// 拦截系统返回：有未保存修改时先确认
class UnsavedChangesPopScope extends StatelessWidget {
  final bool Function() isDirty;
  final Widget child;

  const UnsavedChangesPopScope({
    super.key,
    required this.isDirty,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        confirmDiscardAndPop(context, isDirty: isDirty);
      },
      child: child,
    );
  }
}
