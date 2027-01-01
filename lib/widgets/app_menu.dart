import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:zchat/theme/app_theme.dart';

/// 自定义菜单默认宽度（逻辑像素，调用方对齐右边缘时用同一常量）
class AppMenuWidth {
  AppMenuWidth._();

  static const double value = 170;
}

// 菜单项
class AppMenuItem {
  final String label;
  final IconData? icon;
  final Color? iconColor;
  final bool destructive;
  final VoidCallback onTap;

  const AppMenuItem({
    required this.label,
    this.icon,
    this.iconColor,
    this.destructive = false,
    required this.onTap,
  });
}

// 计算菜单左上角坐标：右侧、底部都夹取在屏幕内，菜单不能滚出可视区
@visibleForTesting
Offset computeAppMenuOffset({
  required Offset position,
  required Size screenSize,
  required double menuWidth,
  required double menuHeight,
  double gap = 6,
  double marginRight = 8,
  double marginBottom = 8,
}) {
  var left = position.dx;
  if (left + menuWidth > screenSize.width - marginRight) {
    left = screenSize.width - menuWidth - marginRight;
  }
  if (left < 0) left = 0;

  var top = position.dy + gap;
  final maxTop = screenSize.height - menuHeight - marginBottom;
  if (top > maxTop) top = maxTop;
  if (top < 0) top = 0;
  return Offset(left, top);
}

// 在指定位置弹出 Material 菜单（showMenu / PopupMenuItem）。
// 返回关闭回调；页面销毁或路由切换时调用它，避免菜单残留在上层页面。
VoidCallback showAppMenu(
  BuildContext context,
  Offset position,
  List<AppMenuItem> items, {
  double width = AppMenuWidth.value,
}) {
  final screenSize = MediaQuery.of(context).size;
  final offset = computeAppMenuOffset(
    position: position,
    screenSize: screenSize,
    menuWidth: width.w,
    menuHeight: items.length * 48.h,
    gap: 6.h,
    marginRight: 8.w,
    marginBottom: 8.h,
  );
  final palette = AppPalette.of(context);
  final navigator = Navigator.of(context, rootNavigator: true);
  var closed = false;
  // showMenu 当 left > right 时按 right 锚定：用菜单右边缘（offset.dx + width）换算 right
  final right =
      (screenSize.width - (offset.dx + width.w)).clamp(0.0, screenSize.width);
  showMenu<void>(
    context: context,
    position: RelativeRect.fromLTRB(
      screenSize.width - right,
      offset.dy,
      right,
      screenSize.height - offset.dy,
    ),
    color: palette.menuBg,
    elevation: 8,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.lg.r),
      side: BorderSide(color: palette.divider, width: 1),
    ),
    items: [
      for (final item in items)
        PopupMenuItem<void>(
          height: 48.h,
          padding: EdgeInsets.symmetric(horizontal: 14.w),
          onTap: item.onTap,
          child: Row(
            spacing: 10.w,
            children: [
              if (item.icon != null)
                Icon(
                  item.icon,
                  size: 20.w,
                  color: item.destructive
                      ? palette.dangerText
                      : (item.iconColor ?? AppColors.primary),
                ),
              Expanded(
                child: Text(
                  item.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: item.destructive
                            ? palette.dangerText
                            : palette.textPrimary,
                      ),
                ),
              ),
            ],
          ),
        ),
    ],
  ).whenComplete(() => closed = true);
  return () {
    if (closed) return;
    closed = true;
    navigator.pop();
  };
}
