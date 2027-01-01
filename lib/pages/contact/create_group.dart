import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart' hide MultipartFile;
import 'package:dio/dio.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:image_picker/image_picker.dart';
import 'package:zchat/api/group.dart';
import 'package:zchat/common/constants.dart';
import 'package:zchat/common/toast.dart';
import 'package:zchat/model/group.dart';
import 'package:zchat/widgets/modal.dart';
import 'package:zchat/widgets/page_header.dart';

import '../../stores/contact.dart';
import '../../stores/session.dart';
import 'package:zchat/theme/app_theme.dart';

// 创建群聊
class CreateGroupPage extends StatefulWidget {
  const CreateGroupPage({super.key});

  @override
  State<CreateGroupPage> createState() => _CreateGroupPageState();
}

class _CreateGroupPageState extends State<CreateGroupPage> {
  // 联系人store
  final _userContactController = Get.find<UserContactController>();

  // 聊天会话store
  final _chatSessionStore = Get.find<ChatSessionStore>();

  // 群公告输入框控制器
  final _groupNoticeController = TextEditingController();

  // 群名称输入框控制器
  final _groupNameController = TextEditingController();

  // 用户选择的群封面
  File? _cover;
  // 是否正在创建
  bool _isCreating = false;

  // 创建群聊
  void _create() async {
    if (_isCreating) return;
    // 群名称
    final groupName = _groupNameController.text.trim();
    // 群名称不能为空
    if (groupName.isEmpty) {
      return ToastUtils.showGlobalToast(msg: '群名称不能为空');
    }
    _isCreating = true;
    try {
      MultipartFile? cover;
      // 如果上传了群封面，校验大小
      if (_cover != null) {
        // 文件大小
        final fileSize = await _cover!.length();
        // 校验文件大小
        if (fileSize > GlobalConstants.avatarMaxSize) {
          ToastUtils.showGlobalToast(
            msg: '群封面不能大于${GlobalConstants.avatarMaxMB}MB',
          );
          return;
        }
        // 封装multipart
        cover = await MultipartFile.fromFile(_cover!.path);
      }
      // 群公告
      final groupNotice = _groupNoticeController.text.trim();
      await createGroupApi(
        CreateGroupReq(
          groupName: groupName,
          groupNotice: groupNotice,
          cover: cover,
        ),
      );
      await ToastUtils.showGlobalToastAsync(msg: '创建成功');
      if (!mounted) return;
      Navigator.pop(context);
      // 更新会话和群聊列表
      await _userContactController.getGroupList();
      await _chatSessionStore.getSessionList();
    } catch (_) {
      // request.dart 已弹提示
    } finally {
      _isCreating = false;
    }
  }

  // 修改群封面
  Future<void> _updateCover(ImageSource source) async {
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
            toolbarTitle: '裁剪图片',
            toolbarColor: AppColors.mediaBlack,
            toolbarWidgetColor: AppColors.onMedia,
            initAspectRatio: CropAspectRatioPreset.original,
            lockAspectRatio: true,
          ),
          IOSUiSettings(title: '裁剪图片'),
        ],
      );
    } catch (_) {
      ToastUtils.showGlobalToast(msg: '裁剪图片失败');
      return;
    }
    if (croppedFile == null || !mounted) return;
    final cover = File(croppedFile.path);
    setState(() {
      _cover = cover;
    });
  }

  // 显示修改群封面sheet
  void _showUpdateSheet() {
    showImageSourceSheet(context, _updateCover);
  }

  // 群封面
  Widget _buildGroupCover() {
    final palette = AppPalette.of(context);
    return Padding(
      padding: .fromLTRB(16.w, 8.h, 16.w, 8.h),
      child: Column(
        crossAxisAlignment: .start,
        spacing: 8.h,
        children: [
          Text(
            '群封面',
            style: Theme.of(context).textTheme.bodySmall!.copyWith(
              color: palette.textSecondary,
            ),
          ),
          // 上传区域
          Semantics(
            button: true,
            label: '设置群封面',
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _showUpdateSheet,
              child: _cover == null
                  ? Container(
                      width: 96.w,
                      height: 96.w,
                      decoration: BoxDecoration(
                        color: palette.inputBg,
                        borderRadius: .circular(AppRadius.lg.r),
                      ),
                      alignment: .center,
                      child: Icon(
                        Icons.add_photo_alternate_outlined,
                        color: palette.textHint,
                        size: 32.w,
                      ),
                    )
                  : ClipRRect(
                      borderRadius: .circular(AppRadius.lg.r),
                      clipBehavior: .antiAlias,
                      child: Image.file(
                        _cover!,
                        width: 96.w,
                        height: 96.w,
                        fit: .cover,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  // 群名称
  Widget _buildGroupName() {
    final palette = AppPalette.of(context);
    return Padding(
      padding: .symmetric(horizontal: 16.w, vertical: 8.h),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8.h,
        children: [
          Text(
            '群名称',
            style: Theme.of(context).textTheme.bodySmall!.copyWith(
              color: palette.textSecondary,
            ),
          ),
          TextField(
            controller: _groupNameController,
            textInputAction: TextInputAction.done,
            style: Theme.of(context).textTheme.bodyMedium!.copyWith(
              color: palette.textPrimary,
            ),
            maxLength: 50,
            maxLines: 1,
            // 去掉计数文本
            buildCounter:
                (
                  context, {
                  required currentLength,
                  required isFocused,
                  required maxLength,
                }) => const SizedBox.shrink(),
            decoration: InputDecoration(
              filled: true,
              fillColor: palette.inputBg,
              hintText: '请输入群名称',
              hintStyle: Theme.of(context).textTheme.bodyMedium!.copyWith(
                color: palette.textHint,
              ),
              contentPadding: EdgeInsets.symmetric(
                horizontal: 14.w,
                vertical: 12.h,
              ),
              isDense: true,
              border: OutlineInputBorder(
                borderSide: BorderSide.none,
                borderRadius: BorderRadius.circular(AppRadius.lg.r),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // 群公告
  Widget _buildGroupNotice() {
    final palette = AppPalette.of(context);
    return Padding(
      padding: .symmetric(horizontal: 16.w, vertical: 8.h),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8.h,
        children: [
          Text(
            '群公告',
            style: Theme.of(context).textTheme.bodySmall!.copyWith(
              color: palette.textSecondary,
            ),
          ),
          TextField(
            controller: _groupNoticeController,
            textInputAction: TextInputAction.done,
            style: Theme.of(context).textTheme.bodyMedium!.copyWith(
              color: palette.textPrimary,
            ),
            maxLength: 500,
            maxLines: 3,
            // 去掉计数文本
            buildCounter:
                (
                  context, {
                  required currentLength,
                  required isFocused,
                  required maxLength,
                }) => const SizedBox.shrink(),
            decoration: InputDecoration(
              filled: true,
              fillColor: palette.inputBg,
              hintText: '请输入群公告',
              hintStyle: Theme.of(context).textTheme.bodyMedium!.copyWith(
                color: palette.textHint,
              ),
              contentPadding: EdgeInsets.symmetric(
                horizontal: 14.w,
                vertical: 12.h,
              ),
              isDense: true,
              border: OutlineInputBorder(
                borderSide: BorderSide.none,
                borderRadius: BorderRadius.circular(AppRadius.lg.r),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // 创建按钮
  Widget _buildCreateBtn() {
    return PrimaryButton(
      text: '创建',
      width: 160.w,
      height: 48,
      onPressed: _create,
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
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PageHeader(
                  title: '创建群聊',
                  showLeftBackIcon: true,
                  showRightIcon: false,
                  showBorder: true,
                ),
                SizedBox(height: 8.h),
                _buildGroupCover(),
                _buildGroupName(),
                _buildGroupNotice(),
                SizedBox(height: 40.h),
                Center(child: _buildCreateBtn()),
                SizedBox(height: 24.h),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
