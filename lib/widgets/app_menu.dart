import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:zchat/theme/app_theme.dart';

/// 自定义菜单默认宽度（逻辑像素，调用方对齐右边缘时用同一常量）
class AppMenuWidth {
  AppMenuWidth._();

  static const double value = 170;
}

// 自定义下拉/长按菜单项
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

// 在指定位置弹出自定义菜单（替代 PopupMenuButton / showMenu），白/深 surface + 圆角 12
// 返回关闭回调；页面销毁或路由切换时需调用它，避免透明遮罩残留在上层页面
VoidCallback showAppMenu(
  BuildContext context,
  Offset position,
  List<AppMenuItem> items, {
  double width = AppMenuWidth.value,
}) {
  final overlay = Overlay.of(context);
  final screenSize = MediaQuery.of(context).size;
  late OverlayEntry entry;
  void close() {
    if (entry.mounted) entry.remove();
  }

  // 菜单定位：优先放在点击点下方，靠右/靠底时夹取进屏幕
  final offset = computeAppMenuOffset(
    position: position,
    screenSize: screenSize,
    menuWidth: width.w,
    menuHeight: items.length * 48.h,
    gap: 6.h,
    marginRight: 8.w,
    marginBottom: 8.h,
  );
  final left = offset.dx;
  final top = offset.dy;

  entry = OverlayEntry(
    builder: (ctx) {
      final p = AppPalette.of(ctx);
      return Stack(
        children: [
          // 点击外部关闭
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: close,
              child: const ColoredBox(color: Colors.transparent),
            ),
          ),
          Positioned(
            left: left,
            top: top,
            width: width.w,
            child: Material(
              color: p.surface,
              elevation: 8,
              shadowColor: Colors.black26,
              borderRadius: BorderRadius.circular(AppRadius.lg.r),
              clipBehavior: Clip.antiAlias,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final item in items)
                    Semantics(
                      button: true,
                      label: item.label,
                      child: InkWell(
                        onTap: () {
                          close();
                          item.onTap();
                        },
                        child: Container(
                          height: 48.h,
                          padding: EdgeInsets.symmetric(horizontal: 14.w),
                          child: Row(
                            spacing: 10.w,
                            children: [
                              if (item.icon != null)
                                Icon(
                                  item.icon,
                                  size: 20.w,
                                  color: item.destructive
                                      ? AppColors.danger
                                      : (item.iconColor ?? AppColors.primary),
                                ),
                              Expanded(
                                child: Text(
                                  item.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 15.sp,
                                    color: item.destructive
                                        ? AppColors.danger
                                        : p.textPrimary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      );
    },
  );
  overlay.insert(entry);
  return close;
}
