import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:zchat/common/icon.dart';
import 'package:zchat/common/constants.dart';
import 'package:zchat/widgets/app_menu.dart';
import 'package:zchat/theme/app_theme.dart';

// 页面头部组件
class PageHeader extends StatefulWidget {
  final String title;
  // 是否显示右侧图标
  final bool showRightIcon;
  // 是否显示左侧返回图标
  final bool showLeftBackIcon;
  final bool showBorder;
  // 为空时跟随主题（浅色白 / 深色 surfaceDark）
  final Color? backgroundColor;
  final void Function()? onBack;
  final List<Widget> rightIconList;
  // 图标颜色，为空时跟随主题
  final Color? iconColor;
  // 为 true 时标题靠左放大（一级页面，类似 iOS Large Title 的顶部）
  final bool large;

  const PageHeader({
    required this.title,
    this.showRightIcon = true,
    this.showLeftBackIcon = false,
    this.showBorder = true,
    this.backgroundColor,
    this.onBack,
    this.rightIconList = const [],
    this.iconColor,
    this.large = false,
    super.key,
  });

  @override
  State<PageHeader> createState() => _PageHeaderState();
}

class _PageHeaderState extends State<PageHeader> {
  // 打开中的自定义菜单关闭回调，页面销毁时兜底关闭避免透明遮罩残留
  VoidCallback? _closeMenu;

  @override
  void dispose() {
    _closeMenu?.call();
    super.dispose();
  }

  // 44×44 最小点击热区 + 屏幕阅读器标签
  Widget _tapTarget({
    required String label,
    required VoidCallback onTap,
    required Widget child,
  }) {
    return Semantics(
      button: true,
      label: label,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22.w),
        child: SizedBox(
          width: 44.w,
          height: 44.w,
          child: Center(child: child),
        ),
      ),
    );
  }

  // 构建右侧图标列表(默认是搜索和添加图标，可以通过rightIconList属性覆盖)
  Widget _buildIconList(AppPalette palette) {
    final iconColor = widget.iconColor ?? palette.textPrimary;
    return Row(
      spacing: 4.w,
      children: widget.rightIconList.isEmpty
          ? [
              _tapTarget(
                label: '搜索',
                onTap: () {
                  // 跳转到搜索联系人页面
                  Navigator.pushNamed(context, RoutePath.searchContact);
                },
                child: Icon(MyIcon.search, size: 24.w, color: iconColor),
              ),
              // 自定义菜单（不用 PopupMenuButton）
              Semantics(
                button: true,
                label: '更多操作',
                child: InkWell(
                  borderRadius: BorderRadius.circular(22.w),
                  onTap: () {
                    final box = context.findRenderObject() as RenderBox?;
                    if (box == null) return;
                    final offset = box.localToGlobal(Offset.zero);
                    _closeMenu?.call();
                    _closeMenu = showAppMenu(
                      context,
                      Offset(offset.dx + box.size.width - AppMenuWidth.value.w, offset.dy + box.size.height),
                      [
                        AppMenuItem(
                          label: '创建群聊',
                          icon: MyIcon.groupChat,
                          onTap: () => Navigator.pushNamed(context, RoutePath.createGroup),
                        ),
                        AppMenuItem(
                          label: '添加朋友',
                          icon: MyIcon.newFriend,
                          onTap: () => Navigator.pushNamed(context, RoutePath.addFriend),
                        ),
                        AppMenuItem(
                          label: '扫一扫',
                          icon: MyIcon.scan,
                          onTap: () => Navigator.pushNamed(context, RoutePath.scan),
                        ),
                      ],
                    );
                  },
                  child: SizedBox(
                    width: 44.w,
                    height: 44.w,
                    child: Center(
                      child: Icon(MyIcon.add, size: 24.w, color: iconColor),
                    ),
                  ),
                ),
              ),
            ]
          : widget.rightIconList,
    );
  }

  // 构建左侧返回图标
  Widget _buildLeftBackIcon(Color color) {
    return _tapTarget(
      label: '返回',
      onTap: () {
        // 如果没有传递onBack，默认回退上一页
        final onBack = widget.onBack;
        if (onBack != null) {
          onBack();
          return;
        }
        Navigator.pop(context);
      },
      child: Icon(Icons.arrow_back_ios_new_rounded, size: 20.sp, color: color),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final iconColor = widget.iconColor ?? palette.textPrimary;
    return Container(
      width: double.infinity,
      constraints: BoxConstraints(minHeight: 50.h),
      decoration: BoxDecoration(
        color: widget.backgroundColor ?? palette.chrome,
        border: widget.showBorder
            ? Border(
                bottom: BorderSide(color: palette.divider, width: 1.w),
              )
            : null,
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (widget.large)
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: EdgeInsets.only(
                  left: 16.w,
                  top: 4.h,
                  bottom: 4.h,
                ),
                child: Text(
                  widget.title,
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontSize: 20.sp,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.2.sp,
                  ),
                ),
              ),
            )
          else
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 96.w, vertical: 4.h),
              child: Text(
                widget.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 16.sp,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          if (widget.showLeftBackIcon)
            Positioned(
              left: 6.w,
              child: _buildLeftBackIcon(iconColor),
            ),
          if (widget.showRightIcon)
            Positioned(right: 8.w, child: _buildIconList(palette)),
        ],
      ),
    );
  }
}
