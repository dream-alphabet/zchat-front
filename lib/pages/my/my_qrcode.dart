import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:gal/gal.dart';
import 'package:get/get.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:zchat/common/constants.dart';
import 'package:zchat/common/icon.dart';
import 'package:zchat/common/utils.dart';
import 'package:zchat/model/common.dart';
import 'package:zchat/stores/user.dart';
import 'package:zchat/widgets/contact_avatar.dart';
import 'package:zchat/widgets/dialog.dart';
import 'package:zchat/widgets/page_header.dart';
import 'package:zchat/widgets/qrcode.dart';
import 'package:zchat/theme/app_theme.dart';

// 我的二维码
class MyQrcodePage extends StatefulWidget {
  const MyQrcodePage({super.key});

  @override
  State<MyQrcodePage> createState() => _MyQrcodePageState();
}

class _MyQrcodePageState extends State<MyQrcodePage> {
  // 用户store
  final _userController = Get.find<UserController>();
  // 二维码key
  final _qrcodeKey = GlobalKey();

  // 保存二维码到相册
  void _saveToGallery() async {
    try {
      // 判断是否有相册权限
      final status = await requestGalleryPermission();
      if (!status.isGranted) {
        if (mounted) showPromptDialog(context, '没有权限, 请重试');
        return;
      }
      if (!mounted) return;
      final boundry =
          _qrcodeKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      // 没有获取到二维码widget
      if (boundry == null) {
        if (mounted) showPromptDialog(context, '保存失败');
        return;
      }
      // 转换成图片
      final image = await boundry.toImage();
      final byteData = await image.toByteData(format: .png);
      if (!mounted) return;
      if (byteData == null) {
        if (mounted) showPromptDialog(context, '保存失败');
        return;
      }
      // 保存图片
      await Gal.putImageBytes(byteData.buffer.asUint8List());
      if (mounted) showPromptDialog(context, '保存成功');
    } catch (_) {
      if (mounted) showPromptDialog(context, '保存失败');
    }
  }

  // 构建二维码
  Widget _buildQrCode() {
    // 二维码数据
    final data = QrCodeData(
      type: QrCodeType.person.type,
      data: _userController.userInfo.value?.userId ?? '',
    );
    return Padding(
      padding: EdgeInsetsGeometry.symmetric(vertical: 40.w),
      child: RepaintBoundary(
        key: _qrcodeKey,
        child: Container(
          color: AppColors.qrBackground,
          padding: EdgeInsets.all(12.w),
          child: Qrcode(data: jsonEncode(data.toJson())),
        ),
      ),
    );
  }

  // 构建二维码操作区域
  Widget _buildQrcodeBtns() {
    return Row(
      mainAxisAlignment: .center,
      spacing: 16.w,
      children: [
        Semantics(
          button: true,
          label: '扫一扫',
          excludeSemantics: true,
          onTap: () {
            Navigator.pushNamed(context, RoutePath.scan);
          },
          child: TextButton.icon(
            onPressed: () {
              Navigator.pushNamed(context, RoutePath.scan);
            },
            icon: Icon(MyIcon.scan, size: 18.w),
            label: const Text('扫一扫'),
            style: TextButton.styleFrom(
              minimumSize: Size(48.w, 48.h),
              foregroundColor: AppPalette.of(context).link,
            ),
          ),
        ),
        Semantics(
          button: true,
          label: '保存到相册',
          excludeSemantics: true,
          onTap: _saveToGallery,
          child: TextButton.icon(
            onPressed: _saveToGallery,
            icon: Icon(Icons.download_rounded, size: 18.w),
            label: const Text('保存到相册'),
            style: TextButton.styleFrom(
              minimumSize: Size(48.w, 48.h),
              foregroundColor: AppPalette.of(context).link,
            ),
          ),
        ),
      ],
    );
  }

  // 构建我的二维码区域
  Widget _buildMyQrCode() {
    return Padding(
      padding: EdgeInsetsGeometry.symmetric(horizontal: 10.w),
      child: Container(
        width: double.infinity,
        padding: .all(15.w),
        decoration: BoxDecoration(
          borderRadius: .circular(AppRadius.lg.r),
          color: AppPalette.of(context).surface,
          border: Border.all(color: AppPalette.of(context).divider, width: 0.5),
        ),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: .start,
              spacing: 10.w,
              children: [
                Icon(
                  MyIcon.myQrCode,
                  color: AppColors.primary,
                  size: 18.sp,
                ),
                Text(
                  '添加我为朋友',
                  style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                    color: AppPalette.of(context).textPrimary,
                  ),
                ),
                Expanded(child: SizedBox()),
                ContactAvatar(
                  contactId: _userController.userInfo.value?.userId ?? '',
                  shape: .rectangle,
                ),
                Text(
                  _userController.userInfo.value?.nickname ?? '',
                  style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                    color: AppPalette.of(context).textPrimary,
                  ),
                ),
              ],
            ),
            _buildQrCode(),
            Text(
              '扫二维码，添加我为朋友',
              style: Theme.of(context).textTheme.bodySmall!.copyWith(
                color: AppPalette.of(context).textSecondary,
              ),
            ),
            SizedBox(height: 32.h),
            _buildQrcodeBtns(),
            SizedBox(height: 24.h),
          ],
        ),
      ),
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
          child: ListView(
            children: [
              PageHeader(
                title: '我的二维码',
                showLeftBackIcon: true,
                showRightIcon: false,
                showBorder: true,
              ),
              SizedBox(height: 12.h),
              _buildMyQrCode(),
            ],
          ),
        ),
      ),
    );
  }
}
