import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:gal/gal.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:zchat/common/utils.dart';
import 'package:zchat/model/common.dart';
import 'package:zchat/model/group.dart';
import 'package:zchat/widgets/contact_avatar.dart';
import 'package:zchat/widgets/dialog.dart';
import 'package:zchat/widgets/page_header.dart';
import 'package:zchat/widgets/qrcode.dart';
import 'package:zchat/theme/app_theme.dart';

// 群二维码
class GroupQrcodePage extends StatefulWidget {
  const GroupQrcodePage({super.key});

  @override
  State<GroupQrcodePage> createState() => _GroupQrcodePageState();
}

class _GroupQrcodePageState extends State<GroupQrcodePage> {
  // 群聊信息
  Group? _group;

  // 二维码key
  final _qrcodeKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    // 接收路由参数
    Future.microtask(() {
      if (ModalRoute.of(context) != null) {
        final params =
            ModalRoute.of(context)!.settings.arguments as Map<String, dynamic>;
        setState(() {
          _group = params['group'];
        });
      }
    });
  }

  // 保存二维码到相册
  void _saveToGallery() async {
    if (_group == null) {
      if (mounted) showPromptDialog(context, '群信息不可用，请返回重试');
      return;
    }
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

  // 构建群聊二维码
  Widget _buildQrCode() {
    // 二维码数据
    final data = QrCodeData(
      type: QrCodeType.person.type,
      data: _group?.groupId ?? '',
    );
    return RepaintBoundary(
      key: _qrcodeKey,
      child: Container(
        color: AppColors.qrBackground,
        padding: EdgeInsets.all(12.w),
        child: Qrcode(data: jsonEncode(data.toJson()), size: 250),
      ),
    );
  }

  // 构建主要内容
  Widget _buildMain() {
    if (_group == null) {
      return Padding(
        padding: EdgeInsets.symmetric(horizontal: 24.w),
        child: Text(
          '群信息不可用，请返回重试',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyMedium!.copyWith(
            color: AppPalette.of(context).textSecondary,
          ),
        ),
      );
    }
    return Column(
      children: [
        ContactAvatar(contactId: _group?.groupId ?? '', shape: .rectangle),
        SizedBox(height: 10.w),
        Text(
          '群聊：${_group?.groupName}',
          style: Theme.of(context).textTheme.titleLarge!.copyWith(
            color: AppPalette.of(context).textPrimary,
          ),
        ),
        SizedBox(height: 20.h),
        _buildQrCode(),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return Scaffold(
      backgroundColor: palette.surface,
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: palette.overlay,
        child: SafeArea(
          child: Column(
            mainAxisAlignment: .spaceBetween,
            children: [
              PageHeader(
                title: '',
                showLeftBackIcon: true,
                showRightIcon: false,
              ),
              if (_group == null)
                Expanded(child: Center(child: _buildMain()))
              else ...[
                _buildMain(),
                Padding(
                  padding: EdgeInsetsGeometry.only(bottom: 20.h),
                  child: Semantics(
                    button: true,
                    label: '保存图片',
                    excludeSemantics: true,
                    onTap: _saveToGallery,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(AppRadius.md.r),
                      onTap: _saveToGallery,
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: 20.w,
                          vertical: 10.h,
                        ),
                        child: Text(
                          '保存图片',
                          style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                            color: palette.link,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
