import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import 'package:zchat/common/constants.dart';
import 'package:zchat/common/icon.dart';
import 'package:zchat/common/utils.dart';
import 'package:zchat/model/common.dart';
import 'package:zchat/stores/user.dart';
import 'package:zchat/theme/app_theme.dart';
import 'package:zchat/widgets/page_header.dart';
import 'package:zchat/widgets/qrcode.dart';

// 添加朋友
class AddFriendPage extends StatefulWidget {
  const AddFriendPage({super.key});

  @override
  State<AddFriendPage> createState() => _AddFriendPageState();
}

class _AddFriendPageState extends State<AddFriendPage> {
  // 用户信息store
  final _userController = Get.find<UserController>();

  // 搜索框
  Widget _buildSearch() {
    return Container(
      width: double.infinity,
      height: 48.h,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24.r),
        color: AppPalette.of(context).inputBg,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        spacing: 8.w,
        children: [
          Icon(MyIcon.search, size: 20.w, color: AppPalette.of(context).textHint),
          Text(
            '搜索 邮箱 / 用户名 / 群号',
            style: Theme.of(context).textTheme.bodySmall!.copyWith(
              color: AppPalette.of(context).textHint,
            ),
          ),
        ],
      ),
    );
  }

  // 功能行：图标 + 标题 + 说明 + 右侧箭头
  Widget _buildActionRow({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    bool showBorder = true,
  }) {
    final palette = AppPalette.of(context);
    return Semantics(
      button: true,
      label: '$title，$subtitle',
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: EdgeInsets.symmetric(vertical: 12.h),
          decoration: BoxDecoration(
            border: showBorder
                ? Border(bottom: BorderSide(color: palette.divider, width: 0.5))
                : null,
          ),
          child: Row(
            spacing: 14.w,
            children: [
              Container(
                width: 40.w,
                height: 40.w,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: palette.iconBg,
                  borderRadius: BorderRadius.circular(AppRadius.md.w),
                ),
                child: Icon(icon, size: 22.w, color: AppColors.primary),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 2.h,
                  children: [
                    Text(
                      title,
                      style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                        color: palette.textPrimary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: Theme.of(context).textTheme.labelMedium!.copyWith(
                        color: palette.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(MyIcon.arrowRight, color: palette.arrowRight, size: 15.w),
            ],
          ),
        ),
      ),
    );
  }

  // 二维码
  Widget _buildQrCode() {
    // 二维码数据
    final data = QrCodeData(
      type: QrCodeType.person.type,
      data: _userController.userInfo.value?.userId ?? '',
    );
    return Qrcode(data: jsonEncode(data.toJson()), size: 200);
  }

  @override
  Widget build(BuildContext context) {
    final myId = _userController.userInfo.value?.userId ?? '';
    final palette = AppPalette.of(context);
    return Scaffold(
      backgroundColor: palette.surface,
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: palette.overlay,
        child: SafeArea(
          child: Column(
            children: [
              PageHeader(
                title: '添加朋友',
                showLeftBackIcon: true,
                showRightIcon: false,
                showBorder: false,
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: EdgeInsets.symmetric(horizontal: 20.w),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(height: 10.h),
                      Semantics(
                        button: true,
                        label: '搜索联系人',
                        excludeSemantics: true,
                        onTap: () {
                          Navigator.pushNamed(context, RoutePath.searchContact);
                        },
                        child: InkWell(
                          onTap: () {
                            Navigator.pushNamed(context, RoutePath.searchContact);
                          },
                          borderRadius: BorderRadius.circular(20.r),
                          child: _buildSearch(),
                        ),
                      ),
                      SizedBox(height: 12.h),
                      _buildActionRow(
                        icon: MyIcon.scan,
                        title: '扫一扫',
                        subtitle: '扫描二维码名片',
                        onTap: () {
                          Navigator.pushNamed(context, RoutePath.scan);
                        },
                      ),
                      _buildActionRow(
                        icon: MyIcon.groupChat,
                        title: '群聊',
                        subtitle: '查找群聊，扫码加入群聊',
                        onTap: () {
                          // 搜索页支持按群号查找群聊；扫码入口在“扫一扫”
                          Navigator.pushNamed(context, RoutePath.searchContact);
                        },
                      ),
                      _buildActionRow(
                        icon: MyIcon.messageAdd,
                        title: '创建群聊',
                        subtitle: '选择好友，创建一个新群聊',
                        showBorder: false,
                        onTap: () {
                          Navigator.pushNamed(context, RoutePath.createGroup);
                        },
                      ),
                      SizedBox(height: 24.h),
                      Column(
                        children: [
                          _buildQrCode(),
                          SizedBox(height: 12.h),
                          Text(
                            '扫码加我为朋友',
                            style: Theme.of(context).textTheme.bodySmall!.copyWith(
                              color: palette.textSecondary,
                            ),
                          ),
                          SizedBox(height: 6.h),
                          Semantics(
                            button: true,
                            label: '复制我的 ID',
                            excludeSemantics: true,
                            onTap: () {
                              copyText(myId);
                            },
                            child: InkWell(
                              onTap: () {
                                copyText(myId);
                              },
                              borderRadius: BorderRadius.circular(AppRadius.sm.w),
                              child: Padding(
                                padding: EdgeInsets.symmetric(
                                  horizontal: 8.w,
                                  vertical: 6.h,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  spacing: 8.w,
                                  children: [
                                    Text(
                                      '我的 ID：$myId',
                                      style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                                        color: palette.textPrimary,
                                      ),
                                    ),
                                    Icon(
                                      Icons.copy,
                                      size: 16.sp,
                                      color: palette.textSecondary,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: 24.h),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
