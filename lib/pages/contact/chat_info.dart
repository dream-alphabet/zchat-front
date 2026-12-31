import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:zchat/common/constants.dart';
import 'package:zchat/common/icon.dart';
import 'package:zchat/widgets/ink_click.dart';
import 'package:zchat/widgets/page_header.dart';
import 'package:zchat/theme/app_theme.dart';

// 聊天信息
class ChatInfoPage extends StatefulWidget {
  const ChatInfoPage({super.key});

  @override
  State<ChatInfoPage> createState() => _ChatInfoPageState();
}

class _ChatInfoPageState extends State<ChatInfoPage> {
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
  Widget _buildRow(Widget child, {GestureTapCallback? onTap}) {
    final palette = AppPalette.of(context);
    return InkClick(
      onTap: onTap,
      backgroundColor: palette.surface,
      child: Container(
        width: double.infinity,
        margin: EdgeInsets.symmetric(horizontal: 16.w),
        padding: EdgeInsets.symmetric(vertical: 14.h),
        child: child,
      ),
    );
  }

  // 构建需要跳转页面的行
  Widget _buildNavigateRow(String text, String routePath) {
    return _buildRow(
      Row(
        mainAxisAlignment: .spaceBetween,
        children: [
          Text(
            text,
            style: TextStyle(
              fontSize: 15.sp,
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
                title: '聊天信息',
                showLeftBackIcon: true,
                showRightIcon: false,
                showBorder: true,
              ),
              SizedBox(height: 8.h),
              _buildNavigateRow('朋友设置', RoutePath.friendSetting),
              SizedBox(height: 8.h),
              _buildNavigateRow('查找聊天记录', RoutePath.chatHistory),
            ],
          ),
        ),
      ),
    );
  }
}
