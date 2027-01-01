import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:zchat/common/constants.dart';
import 'package:zchat/common/icon.dart';
import 'package:zchat/widgets/ink_click.dart';
import 'package:zchat/widgets/page_header.dart';
import 'package:zchat/theme/app_theme.dart';

// 好友设置
class FriendSettingPage extends StatefulWidget {
  const FriendSettingPage({super.key});

  @override
  State<FriendSettingPage> createState() => _FriendSettingPageState();
}

class _FriendSettingPageState extends State<FriendSettingPage> {
  // 联系人id
  String _contactId = '';

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (ModalRoute.of(context) != null) {
        // 接收路由参数
        final params =
            ModalRoute.of(context)!.settings.arguments as Map<String, dynamic>;
        _contactId = params['contactId'];
      }
    });
  }

  // 构建cell行
  Widget _buildRow(
    Widget child, {
    GestureTapCallback? onTap,
    bool showBorder = false,
  }) {
    final palette = AppPalette.of(context);
    return InkClick(
      onTap: onTap,
      backgroundColor: palette.surface,
      child: Container(
        width: double.infinity,
        margin: EdgeInsets.symmetric(horizontal: 16.w),
        constraints: BoxConstraints(minHeight: AppSizes.listRowMinHeight.h),
        alignment: Alignment.centerLeft,
        decoration: BoxDecoration(
          border: Border(
            bottom: showBorder
                ? BorderSide(
                    width: 0.5,
                    color: palette.divider,
                  )
                : .none,
          ),
        ),
        child: child,
      ),
    );
  }

  // 构建需要跳转页面的行
  Widget _buildNavigateRow(
    String text,
    String routePath, {
    bool showBorder = false,
  }) {
    return _buildRow(
      showBorder: showBorder,
      Row(
        mainAxisAlignment: .spaceBetween,
        children: [
          Text(
            text,
            style: Theme.of(context).textTheme.bodyMedium!.copyWith(
              color: AppPalette.of(context).textPrimary,
            ),
          ),
          Icon(
            MyIcon.arrowRight,
            size: 16.sp,
            color: AppPalette.of(context).arrowRight,
          ),
        ],
      ),
      onTap: () {
        Navigator.pushNamed(
          context,
          routePath,
          arguments: {'contactId': _contactId},
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return Scaffold(
      backgroundColor: palette.sectionBg,
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: palette.overlay,
        child: SafeArea(
          child: Column(
            children: [
              PageHeader(
                title: '朋友设置',
                showLeftBackIcon: true,
                showRightIcon: false,
                showBorder: true,
              ),
              _buildNavigateRow('备注', RoutePath.friendRemark, showBorder: true),
              _buildNavigateRow('朋友权限', RoutePath.friendAuthority),
            ],
          ),
        ),
      ),
    );
  }
}
