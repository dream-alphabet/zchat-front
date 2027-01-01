import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart' hide MultipartFile;
import 'package:image_cropper/image_cropper.dart';
import 'package:image_picker/image_picker.dart';
import 'package:zchat/api/user.dart';
import 'package:zchat/common/constants.dart';
import 'package:zchat/common/icon.dart';
import 'package:zchat/common/toast.dart';
import 'package:zchat/common/websocket.dart';
import 'package:zchat/model/user.dart';
import 'package:zchat/stores/token.dart';
import 'package:zchat/stores/user.dart';
import 'package:zchat/widgets/contact_avatar.dart';
import 'package:zchat/widgets/dialog.dart';
import 'package:zchat/widgets/ink_click.dart';
import 'package:zchat/widgets/modal.dart';
import 'package:zchat/widgets/page_header.dart';
import 'package:zchat/widgets/wechat_switch.dart';
import 'package:zchat/theme/app_theme.dart';

// 用户中心页面
class MyPage extends StatefulWidget {
  const MyPage({super.key});

  @override
  State<MyPage> createState() => _MyPageState();
}

class _MyPageState extends State<MyPage> {
  // 用户store
  final _userController = Get.find<UserController>();

  // 修改头像
  bool _isUploadingAvatar = false;

  Future<void> _updateAvatar(ImageSource source) async {
    if (_isUploadingAvatar) return;
    setState(() => _isUploadingAvatar = true);
    try {
      final XFile? image;
      try {
        image = await ImagePicker().pickImage(source: source);
      } catch (_) {
        ToastUtils.showGlobalToast(msg: '选择图片失败');
        return;
      }
      if (image == null || !mounted) return;
      final CroppedFile? croppedFile;
      try {
        croppedFile = await ImageCropper().cropImage(
          sourcePath: image.path,
          uiSettings: [
            AndroidUiSettings(
              toolbarTitle: '裁剪头像',
              toolbarColor: AppColors.mediaBlack,
              toolbarWidgetColor: AppColors.onMedia,
              initAspectRatio: CropAspectRatioPreset.original,
              lockAspectRatio: true,
            ),
            IOSUiSettings(title: '裁剪头像'),
          ],
        );
      } catch (_) {
        ToastUtils.showGlobalToast(msg: '裁剪图片失败');
        return;
      }
      if (croppedFile == null || !mounted) return;
      final avatar = File(croppedFile.path);
      try {
        final fileSize = await avatar.length();
        if (fileSize > GlobalConstants.avatarMaxSize) {
          ToastUtils.showGlobalToast(
            msg: '头像不能大于${GlobalConstants.avatarMaxMB}MB',
          );
          return;
        }
        final file = await MultipartFile.fromFile(avatar.path);
        await updateUserAvatarApi(UpdateAvatarReq(avatar: file));
        if (!mounted) return;
        AvatarGlobal.refresh(_userController.userInfo.value?.userId ?? '-1');
        ToastUtils.showGlobalToast(msg: '头像已更新');
      } catch (_) {
        // request.dart 已弹提示
      }
    } finally {
      if (mounted) setState(() => _isUploadingAvatar = false);
    }
  }

  // 显示修改头像sheet
  void _showUpdateSheet() {
    showImageSourceSheet(context, _updateAvatar);
  }

  // 切换添加类型(加我为朋友时需要验证)
  bool _isSavingJoinType = false;

  bool get _joinTypeVerified =>
      (_userController.userInfo.value?.joinType ?? 1) == 1;

  Future<void> _toggleJoinType(bool value) async {
    if (_isSavingJoinType) return;
    setState(() => _isSavingJoinType = true);
    try {
      final user = await updateUserInfoApi(
        UpdateUserInfoReq(joinType: value ? 1 : 0),
      );
      if (!mounted) return;
      _userController.userInfo.value = user;
      ToastUtils.showGlobalToast(msg: value ? '已开启验证' : '已关闭验证');
    } catch (_) {
      // request.dart 已弹提示
    } finally {
      if (mounted) setState(() => _isSavingJoinType = false);
    }
  }

  // 退出登录
  void _logout() async {
    final result = await showPromptDialog(
      context,
      '是否确定退出登录',
      showCancel: true,
      confirmText: '退出登录',
      destructive: true,
    );
    if (result == null || !result) {
      return;
    }
    // 后端删除登录信息（失败也要清理本地登录态，避免离线时无法退出）
    try {
      await logoutApi();
    } catch (_) {
      // request.dart 已弹提示
    }
    // WS 4001 路径可能已先清理并跳转登录页，此时不再重复 push 登录页
    final handledByWebSocket = tokenManager.getToken().isEmpty;
    // 清理本地登录态、内存 store 与 websocket 连接
    await clearLocalSession();
    if (!mounted || handledByWebSocket) return;
    // 关闭所有页面并跳转到登录页面
    Navigator.pushNamedAndRemoveUntil(
      context,
      RoutePath.login,
      (route) => false,
    );
  }


  // 性别显示文案
  String get _genderText {
    final gender = _userController.userInfo.value?.gender;
    if (gender == null) {
      return '未设置';
    }
    return gender == 1 ? '男' : '女';
  }

  // 签名显示文案
  String get _personDescText {
    final desc = _userController.userInfo.value?.personDesc;
    if (desc == null || desc.isEmpty) {
      return '未填写';
    }
    return desc;
  }

  // 顶部个人信息卡片
  Widget _buildUserCard() {
    final palette = AppPalette.of(context);
    return Container(
      width: double.infinity,
      color: palette.surface,
      // 纵向留白略微收紧，保证离线横幅出现时首屏仍能完整看到“退出登录”
      padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 10.h),
      child: Row(
        spacing: 14.w,
        children: [
          Semantics(
            button: true,
            label: '修改头像',
            enabled: !_isUploadingAvatar,
            excludeSemantics: true,
            onTap: _isUploadingAvatar ? null : _showUpdateSheet,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _isUploadingAvatar ? null : _showUpdateSheet,
              child: SizedBox(
                width: 64.w,
                height: 64.w,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: ContactAvatar(
                        contactId:
                            _userController.userInfo.value?.userId ?? '-1',
                        size: 64,
                      ),
                    ),
                    if (_isUploadingAvatar)
                      const Positioned.fill(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: AppColors.shadowMedium,
                            shape: BoxShape.circle,
                          ),
                          child: Center(
                            child: SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppColors.onMedia,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 4.w,
              children: [
                Text(
                  _userController.userInfo.value?.nickname ?? '',
                  style: Theme.of(context).textTheme.headlineSmall!.copyWith(
                    color: palette.textPrimary,
                  ),
                ),
                Text(
                  _userController.userInfo.value?.email ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall!.copyWith(
                    color: palette.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // 值文案(灰色)
  Widget _buildValueText(String text) {
    return Text(
      text,
      style: Theme.of(context).textTheme.bodySmall!.copyWith(
        color: AppPalette.of(context).textHint,
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }

  // 列表导航行(图标+标题+值+箭头)
  Widget _buildNavRow({
    Widget? leading,
    required String title,
    Widget? trailing,
    String? semanticsValue,
    bool showBorder = false,
    VoidCallback? onTap,
  }) {
    final palette = AppPalette.of(context);
    final label = semanticsValue == null || semanticsValue.isEmpty
        ? title
        : '$title，$semanticsValue';
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: InkClick(
        backgroundColor: palette.surface,
        onTap: onTap,
        child: Container(
          height: AppSizes.listRowMinHeight.h,
          padding: EdgeInsets.symmetric(horizontal: 16.w),
          decoration: BoxDecoration(
            border: showBorder
                ? Border(
                    bottom: BorderSide(
                      color: palette.divider,
                      width: 0.5,
                    ),
                  )
                : null,
          ),
          child: Row(
            mainAxisAlignment: .spaceBetween,
            children: [
              if (leading != null) ...[leading, SizedBox(width: 12.w)],
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                    color: palette.textPrimary,
                  ),
                ),
              ),
              if (trailing != null) ...[
                SizedBox(width: 10.w),
                // Flexible防止长文本(如个性签名)撑爆行布局
                Expanded(
                  child: Align(alignment: .centerEnd, child: trailing),
                ),
              ],
              SizedBox(width: 6.w),
              Icon(
                MyIcon.arrowRight,
                color: palette.arrowRight,
                size: 15.w,
              ),
            ],
          ),
        ),
      ),
    );
  }

  // 退出登录按钮
  Widget _buildLogoutBtn() {
    final palette = AppPalette.of(context);
    return Semantics(
      button: true,
      label: '退出登录',
      excludeSemantics: true,
      onTap: _logout,
      child: InkClick(
        backgroundColor: palette.surface,
        onTap: _logout,
        child: Container(
          height: AppSizes.listRowMinHeight.h,
          alignment: Alignment.center,
          child: Text(
            '退出登录',
            style: Theme.of(context).textTheme.bodyMedium!.copyWith(
              color: AppPalette.of(context).dangerText,
              fontWeight: FontWeight.w500,
            ),
          ),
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
          child: Column(
            children: [
              PageHeader(
                title: '我的',
                large: true,
                showBorder: false,
              ),
              Expanded(
                child: ListView(
                  children: [
                    // 顶部个人信息卡片
                    Obx(() => _buildUserCard()),
                    SizedBox(height: 4.h),
                    // 朋友圈、我的二维码
                    Container(
                      color: palette.surface,
                      child: Column(
                      children: [
                        _buildNavRow(
                          leading: Icon(
                            Icons.photo_library_outlined,
                            size: 20.w,
                            color: AppColors.primary,
                          ),
                          title: '朋友圈',
                          showBorder: true,
                          onTap: () =>
                              Navigator.pushNamed(context, RoutePath.moments),
                        ),
                        _buildNavRow(
                          leading: Icon(
                            MyIcon.myQrCode,
                            size: 20.w,
                            color: AppColors.primary,
                          ),
                          title: '我的二维码',
                          showBorder: true,
                          onTap: () =>
                              Navigator.pushNamed(context, RoutePath.myQRCode),
                        ),
                        _buildNavRow(
                          leading: Icon(
                            Icons.star_border_rounded,
                            size: 20.w,
                            color: AppColors.primary,
                          ),
                          title: '收藏',
                          showBorder: true,
                          onTap: () =>
                              Navigator.pushNamed(context, RoutePath.favorite),
                        ),
                        _buildNavRow(
                          leading: Icon(
                            Icons.block_outlined,
                            size: 20.w,
                            color: AppColors.primary,
                          ),
                          title: '黑名单',
                          onTap: () =>
                              Navigator.pushNamed(context, RoutePath.blacklist),
                        ),
                      ],
                      ),
                    ),
                    SizedBox(height: 6.h),
                    // 性别、个性签名、添加类型
                    Obx(
                      () => Container(
                        color: palette.surface,
                        child: Column(
                        children: [
                          _buildNavRow(
                            leading: Icon(
                              Icons.person_outline_rounded,
                              size: 20.w,
                              color: AppColors.primary,
                            ),
                            title: '性别',
                            trailing: _buildValueText(_genderText),
                            semanticsValue: _genderText,
                            showBorder: true,
                            onTap: () =>
                                Navigator.pushNamed(context, RoutePath.gender),
                          ),
                          _buildNavRow(
                            leading: Icon(
                              Icons.edit_outlined,
                              size: 20.w,
                              color: AppColors.primary,
                            ),
                            title: '个性签名',
                            trailing: _buildValueText(_personDescText),
                            semanticsValue: _personDescText,
                            showBorder: true,
                            onTap: () => Navigator.pushNamed(
                              context,
                              RoutePath.personDesc,
                            ),
                          ),
                          InkClick(
                            backgroundColor: palette.surface,
                            onTap: () => _toggleJoinType(!_joinTypeVerified),
                            child: ConstrainedBox(
                              constraints: BoxConstraints(
                                minHeight: AppSizes.listRowMinHeight.h,
                              ),
                              child: Padding(
                                padding: EdgeInsets.symmetric(
                                  horizontal: 16.w,
                                  vertical: 8.h,
                                ),
                              child: Row(
                                spacing: 12.w,
                                children: [
                                  Icon(
                                    Icons.person_add_outlined,
                                    size: 20.w,
                                    color: AppColors.primary,
                                  ),
                                  Expanded(
                                    child: Text(
                                      '加我为朋友时需要验证',
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                                        color: palette.textPrimary,
                                      ),
                                    ),
                                  ),
                                  WeChatSwitch(
                                    value: _joinTypeVerified,
                                    onChanged: _toggleJoinType,
                                    label: '加我为朋友时需要验证',
                                    busy: _isSavingJoinType,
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
                    SizedBox(height: 6.h),
                    // 帮助与反馈
                    Container(
                      color: palette.surface,
                      child: _buildNavRow(
                        leading: Icon(
                          Icons.help_outline_rounded,
                          size: 20.w,
                          color: AppColors.primary,
                        ),
                        title: '帮助',
                        onTap: () => Navigator.pushNamed(
                          context,
                          RoutePath.helpFeedback,
                        ),
                      ),
                    ),
                    SizedBox(height: 6.h),
                    // 退出登录
                    _buildLogoutBtn(),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
