import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart' hide MultipartFile;
import 'package:image_picker/image_picker.dart';
import 'package:photo_view/photo_view.dart';
import 'package:photo_view/photo_view_gallery.dart';
import 'package:reorderable_grid_view/reorderable_grid_view.dart';
import 'package:video_player/video_player.dart';
import 'package:zchat/api/moments.dart';
import 'package:zchat/common/constants.dart';
import 'package:zchat/common/icon.dart';
import 'package:zchat/common/toast.dart';
import 'package:zchat/model/contact.dart';
import 'package:zchat/stores/contact.dart';
import 'package:zchat/widgets/contact_avatar.dart';
import 'package:zchat/widgets/modal.dart';
import 'package:zchat/theme/app_theme.dart';
import 'package:zchat/widgets/dialog.dart';

bool isSupportedMomentVideo(String fileName) {
  return fileName.toLowerCase().endsWith('.mp4');
}

bool isValidMomentVideoDuration(Duration duration) {
  return duration > Duration.zero &&
      duration <= const Duration(seconds: GlobalConstants.momentVideoMaxSeconds);
}

String formatMomentVideoDuration(Duration duration) {
  final minutes = duration.inMinutes.remainder(60).toString().padLeft(2, '0');
  final seconds = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
  return '$minutes:$seconds';
}

String? momentVideoValidationError({
  required String fileName,
  int? size,
  Duration? duration,
}) {
  if (!isSupportedMomentVideo(fileName)) {
    return '仅支持 MP4 视频';
  }
  if (size != null) {
    if (size <= 0) return '视频文件无效';
    if (size > GlobalConstants.momentVideoMaxSize) {
      return '视频不能大于${GlobalConstants.momentVideoMaxMB}MB';
    }
  }
  if (duration != null && !isValidMomentVideoDuration(duration)) {
    return duration > const Duration(seconds: GlobalConstants.momentVideoMaxSeconds)
        ? '视频时长不能超过${GlobalConstants.momentVideoMaxSeconds}秒'
        : '无法读取视频信息';
  }
  return null;
}

typedef MomentVideoDurationReader = Future<Duration> Function(String path);

Future<Duration> _readMomentVideoDuration(String path) async {
  final controller = VideoPlayerController.file(File(path));
  try {
    await controller.initialize();
    return controller.value.duration;
  } finally {
    await controller.dispose();
  }
}

// 朋友圈发布页面
class MomentsPublishPage extends StatefulWidget {
  final MomentVideoDurationReader? durationReader;

  const MomentsPublishPage({super.key, this.durationReader});

  @override
  State<MomentsPublishPage> createState() => _MomentsPublishPageState();
}

class _MomentsPublishPageState extends State<MomentsPublishPage> {
  // 图片最大数量
  final _maxImageCount = 9;

  // 文本内容
  String _text = '';

  // 文本输入框焦点控制器
  final _focusNode = FocusNode();

  // 图片列表
  final List<XFile> _imageList = [];
  // 单个视频（与图片列表互斥）
  XFile? _videoFile;
  Duration _videoDuration = Duration.zero;

  // 可见类型: 0-公开, 1-私密, 2-部分可见, 3-不给谁看
  int _visibleType = 0;

  // 可见类型为2或3时选中的联系人ID列表
  List<String> _visibleUserIds = [];

  // 联系人store（用于获取联系人信息）
  final _contactStore = Get.find<UserContactController>();

  // 选中的联系人信息（从store中查找）
  List<UserContactRes> get _visibleContacts {
    return _visibleUserIds
        .map((id) => _contactStore.getUserContact(id))
        .where((c) => c != null)
        .cast<UserContactRes>()
        .toList();
  }

  // 可见类型选项
  static const List<Map<String, dynamic>> _visibleOptions = [
    {'label': '公开', 'desc': '所有人可见', 'value': 0},
    {'label': '私密', 'desc': '仅自己可见', 'value': 1},
    {'label': '部分可见', 'desc': '选中的朋友可见', 'value': 2},
    {'label': '不给谁看', 'desc': '选中的朋友不可见', 'value': 3},
  ];

  // 是否正在发布中
  bool _isPublishing = false;

  // 是否没有输入任何内容(文本，图片，视频)
  bool get _isEmpty =>
      _text.trim().isEmpty && _imageList.isEmpty && _videoFile == null;

  // 添加图片
  void _addImage(ImageSource source) async {
    if (_imageList.length >= _maxImageCount) {
      ToastUtils.showGlobalToast(msg: '最多只能上传9张图片');
      return;
    }
    // 选择图片
    final picker = ImagePicker();
    // 最多可以选几张图片
    final limit = _maxImageCount - _imageList.length;
    List<XFile> images = [];
    try {
      if (source == ImageSource.gallery) {
        images = await picker.pickMultiImage(limit: limit);
      } else if (source == ImageSource.camera) {
        final image = await picker.pickImage(source: source);
        if (image == null) {
          return;
        }
        images.add(image);
      }
    } catch (_) {
      if (mounted) {
        ToastUtils.showGlobalToast(msg: '选择图片失败');
      }
      return;
    }
    if (!mounted) return;
    // 添加图片到图片列表(最多取前MaxCount张)
    setState(() {
      _imageList.addAll(images.take(limit));
    });
  }

  // 选择单个视频，客户端先校验格式、大小和时长，服务端会再次校验
  Future<void> _pickVideo(ImageSource source) async {
    if (_imageList.isNotEmpty) {
      ToastUtils.showGlobalToast(msg: '图片和视频不能同时发布');
      return;
    }
    if (_videoFile != null) {
      ToastUtils.showGlobalToast(msg: '只能上传一个视频');
      return;
    }
    XFile? video;
    try {
      video = await ImagePicker().pickVideo(source: source);
    } catch (_) {
      if (mounted) ToastUtils.showGlobalToast(msg: '选择视频失败');
      return;
    }
    if (video == null || !mounted) return;
    var error = momentVideoValidationError(fileName: video.name);
    if (error != null) {
      ToastUtils.showGlobalToast(msg: error);
      return;
    }
    int size;
    try {
      size = await video.length();
    } catch (_) {
      if (mounted) ToastUtils.showGlobalToast(msg: '读取视频失败');
      return;
    }
    error = momentVideoValidationError(fileName: video.name, size: size);
    if (error != null) {
      ToastUtils.showGlobalToast(msg: error);
      return;
    }
    try {
      final duration =
          await (widget.durationReader ?? _readMomentVideoDuration)(video.path);
      if (!mounted) return;
      error = momentVideoValidationError(
        fileName: video.name,
        size: size,
        duration: duration,
      );
      if (error != null) {
        ToastUtils.showGlobalToast(msg: error);
        return;
      }
      setState(() {
        _videoFile = video;
        _videoDuration = duration;
      });
    } catch (_) {
      if (mounted) ToastUtils.showGlobalToast(msg: '无法读取视频信息');
    }
  }

  // 发布动态
  Future<void> _publish() async {
    if (_isEmpty || _isPublishing) return;
    // 部分可见/不给谁看必须选择联系人，否则后端校验必拒绝
    if ((_visibleType == 2 || _visibleType == 3) && _visibleUserIds.isEmpty) {
      ToastUtils.showGlobalToast(msg: '请选择联系人');
      return;
    }
    setState(() => _isPublishing = true);
    var published = false;
    try {
      final mediaFiles = _videoFile != null ? <XFile>[_videoFile!] : _imageList;
      // 校验总大小，避免超过 nginx/后端单请求限制
      if (mediaFiles.isNotEmpty) {
        var totalSize = 0;
        for (final f in mediaFiles) {
          totalSize += await f.length();
        }
        if (totalSize > GlobalConstants.uploadMaxSize) {
          ToastUtils.showGlobalToast(
            msg: '文件总大小不能超过${GlobalConstants.uploadMaxMB}MB',
          );
          return;
        }
      }
      if (!mounted) return;
      // 构建可见用户JSON
      String? visibleUsers;
      if ((_visibleType == 2 || _visibleType == 3) &&
          _visibleUserIds.isNotEmpty) {
        visibleUsers = '[${_visibleUserIds.map((id) => '"$id"').join(',')}]';
      }
      // 构建文件列表（异步读取，避免大图同步读盘阻塞 UI）
      final files = await Future.wait(
        mediaFiles.map((f) => MultipartFile.fromFile(f.path, filename: f.name)),
      );
      if (!mounted) return;
      await publishMomentsApi(
        content: _text.trim(),
        files: files,
        visibleType: _visibleType,
        visibleUsers: visibleUsers,
      );
      if (!mounted) return;
      ToastUtils.showGlobalToast(msg: '发布成功');
      published = true;
      Navigator.pop(context);
    } catch (_) {
      // request.dart 已处理toast提示
    } finally {
      if (!published && mounted) {
        setState(() => _isPublishing = false);
      }
    }
  }

  // 取消发布：有内容时先确认，避免误触丢草稿
  Future<void> _cancelPublish() async {
    // 发布请求已发出，退出页面无法中止它，直接拦住避免"确认放弃后后台仍发布成功"
    if (_isPublishing) {
      ToastUtils.showGlobalToast(msg: '正在发布，请稍候');
      return;
    }
    if (_isEmpty) {
      Navigator.pop(context);
      return;
    }
    final ok = await showPromptDialog(
      context,
      '放弃这条动态？',
      showCancel: true,
      confirmText: '放弃',
      destructive: true,
    );
    if (ok == true && mounted) {
      Navigator.pop(context);
    }
  }

  // 构建顶部区域
  Widget _buildTop() {
    final palette = AppPalette.of(context);
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 6.h),
      child: Row(
        mainAxisAlignment: .spaceBetween,
        children: [
          Semantics(
            button: true,
            label: '取消',
            excludeSemantics: true,
            onTap: _cancelPublish,
            child: InkWell(
              onTap: _cancelPublish,
              borderRadius: BorderRadius.circular(AppRadius.md.w),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: 8.w,
                  vertical: 12.h,
                ),
                child: Text(
                  '取消',
                  style: Theme.of(context).textTheme.bodyLarge!.copyWith(
                    color: palette.textPrimary,
                  ),
                ),
              ),
            ),
          ),
          Text(
            '发表动态',
            style: Theme.of(context).textTheme.titleMedium!.copyWith(
              color: palette.textPrimary,
            ),
          ),
          PrimaryButton(
            text: '发表',
            height: 48,
            busy: _isPublishing,
            onPressed: _isEmpty ? null : _publish,
          ),
        ],
      ),
    );
  }

  // 文本输入框
  Widget _buildTextInput() {
    return TextField(
      onChanged: (value) {
        setState(() {
          _text = value;
        });
      },
      maxLength: 1000,
      maxLines: 3,
      focusNode: _focusNode,
      buildCounter:
          (
            context, {
            required currentLength,
            required isFocused,
            required maxLength,
          }) => SizedBox(),
      style: Theme.of(context).textTheme.bodyLarge!.copyWith(
        color: AppPalette.of(context).textPrimary,
      ),
      decoration: InputDecoration(
        filled: false,
        hintText: '这一刻的想法…',
        hintStyle: Theme.of(context).textTheme.bodyLarge!.copyWith(
          color: AppPalette.of(context).textHint,
        ),
        border: .none,
        constraints: BoxConstraints(),
        contentPadding: EdgeInsets.zero,
      ),
      textInputAction: .done,
      autofocus: false,
    );
  }

  // 上传按钮
  Widget _buildUpload({Key? key}) {
    final palette = AppPalette.of(context);
    return Semantics(
      button: true,
      label: _imageList.isEmpty ? '添加图片或视频' : '添加图片',
      child: GestureDetector(
        key: key,
        behavior: HitTestBehavior.opaque,
        onTap: () {
          _focusNode.unfocus();
          _showMediaPickerSheet();
        },
        child: Container(
          width: 96.w,
          height: 96.w,
          decoration: BoxDecoration(
            color: palette.inputBg,
            borderRadius: BorderRadius.circular(AppRadius.lg.r),
          ),
          child: Icon(
            Icons.add,
            color: palette.textHint,
            size: 30.w,
          ),
        ),
      ),
    );
  }

  // 预览图片
  void _previewImage(int index) async {
    final controller = PageController(initialPage: index);
    await Navigator.push(
      context,
      PageRouteBuilder(
        pageBuilder: (context, animation, secondaryAnimation) => Scaffold(
          backgroundColor: AppColors.mediaBlack,
          body: GestureDetector(
            onTap: () {
              Navigator.pop(context);
            },
            child: PhotoViewGallery.builder(
              pageController: controller,
              scrollPhysics: const BouncingScrollPhysics(),
              builder: (BuildContext context, int index) {
                return PhotoViewGalleryPageOptions(
                  imageProvider: FileImage(File(_imageList[index].path)),
                  minScale: PhotoViewComputedScale.contained,
                  maxScale: PhotoViewComputedScale.covered * 2,
                  heroAttributes: PhotoViewHeroAttributes(
                    tag: _imageList[index].path,
                  ),
                );
              },
              itemCount: _imageList.length,
            ),
          ),
        ),
      ),
    );
    controller.dispose();
  }

  // 删除图片
  void _removeImage(int index) {
    setState(() {
      _imageList.removeAt(index);
    });
  }

  void _showMediaPickerSheet() {
    showMyBottomSheet(context, [
      if (_videoFile == null) ...[
        SheetItem('从相册中选择图片', () => _addImage(ImageSource.gallery)),
        SheetItem('拍照', () => _addImage(ImageSource.camera)),
      ],
      if (_imageList.isEmpty) ...[
        SheetItem('从相册中选择视频', () => _pickVideo(ImageSource.gallery)),
        SheetItem('拍摄视频', () => _pickVideo(ImageSource.camera)),
      ],
    ]);
  }

  void _removeVideo() {
    setState(() {
      _videoFile = null;
      _videoDuration = Duration.zero;
    });
  }

  // 已选视频占位（含删除按钮）
  Widget _buildVideoItem() {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(8.r),
          child: Container(
            width: 100.w,
            height: 100.w,
            color: AppColors.mediaPlaceholder,
            alignment: Alignment.center,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: 4.h,
              children: [
                Icon(
                  Icons.play_circle_outline_rounded,
                  color: AppColors.onMedia,
                  size: 36.w,
                ),
                Text(
                  formatMomentVideoDuration(_videoDuration),
                  style: Theme.of(context).textTheme.labelSmall!.copyWith(
                    color: AppColors.onMedia,
                  ),
                ),
              ],
            ),
          ),
        ),
        Positioned(
          top: 0,
          right: 0,
          child: Semantics(
            button: true,
            label: '删除视频',
            excludeSemantics: true,
            onTap: _removeVideo,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _removeVideo,
              child: SizedBox(
                width: 48.w,
                height: 48.w,
                child: Center(
                  child: Container(
                    width: 22.w,
                    height: 22.w,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppColors.mediaScrim,
                    ),
                    child: Icon(
                      Icons.close,
                      color: AppColors.onMedia,
                      size: 14.w,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  // 构建单张图片项（含右上角删除按钮）
  Widget _buildImageItem(int index, {required Key key}) {
    final imageFile = _imageList[index];
    return Stack(
      key: key,
      clipBehavior: Clip.none,
      children: [
        // 图片缩略图
        Hero(
          tag: imageFile.path,
          child: GestureDetector(
            onTap: () => _previewImage(index),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8.r),
              child: Image.file(
                File(imageFile.path),
                width: 100.w,
                height: 100.w,
                fit: BoxFit.cover,
              ),
            ),
          ),
        ),
        // 右上角删除按钮：视觉 22dp 圆点，命中区 44×44dp
        Positioned(
          top: 0,
          right: 0,
          child: Semantics(
            button: true,
            label: '删除图片',
            excludeSemantics: true,
            onTap: () => _removeImage(index),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _removeImage(index),
              child: SizedBox(
                width: 48.w,
                height: 48.w,
                child: Center(
                  child: Container(
                    width: 22.w,
                    height: 22.w,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppColors.mediaScrim,
                    ),
                    child: Icon(Icons.close, color: AppColors.onMedia, size: 14.w),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  // 媒体(图片)上传区域（支持拖拽排序）
  Widget _buildImageUpload() {
    if (_videoFile != null) {
      return Align(
        alignment: Alignment.centerLeft,
        child: _buildVideoItem(),
      );
    }
    final bool showUpload = _imageList.length < _maxImageCount;
    return ReorderableGridView.count(
      crossAxisCount: 3,
      shrinkWrap: true,
      physics: NeverScrollableScrollPhysics(), // 禁用内部滚动
      childAspectRatio: 1.0, // 正方形
      crossAxisSpacing: 8.w,
      mainAxisSpacing: 8.w,
      clipBehavior: Clip.none, // 允许关闭按钮溢出
      // 上传按钮放在footer中，不会被包装为可拖拽项
      footer: showUpload
          ? [_buildUpload(key: const ValueKey('__upload__'))]
          : null,
      onReorder: (oldIndex, newIndex) {
        setState(() {
          final item = _imageList.removeAt(oldIndex);
          // 此package的newIndex已经是移除后的目标位置，无需再调整
          _imageList.insert(newIndex, item);
        });
      },
      // 只有图片参与拖拽排序，每个child必须有key
      children: List.generate(_imageList.length, (index) {
        return _buildImageItem(index, key: ValueKey(_imageList[index].path));
      }),
    );
  }

  // 当前选中的可见类型标签
  String get _visibleLabel {
    return _visibleOptions.firstWhere(
      (o) => o['value'] == _visibleType,
    )['label'];
  }

  // 跳转联系人选择页
  void _selectVisibleUsers() async {
    final result = await Navigator.pushNamed(
      context,
      RoutePath.contactSelect,
      arguments: {'multiSelect': true, 'selectedIds': _visibleUserIds},
    );
    if (result != null && result is List<String>) {
      setState(() {
        _visibleUserIds = result;
      });
    }
  }

  // 移除已选联系人
  void _removeVisibleUser(String userId) {
    setState(() {
      _visibleUserIds.remove(userId);
    });
  }

  // 构建可见类型选择行
  Widget _buildVisibleTypeRow() {
    return GestureDetector(
      onTap: () {
        _focusNode.unfocus();
        showMyBottomSheet(
          context,
          _visibleOptions.map((option) {
            return SheetItem(
              option['label'],
              () {
                setState(() {
                  final nextType = option['value'];
                  if (_visibleType != nextType) {
                    _visibleType = nextType;
                    _visibleUserIds = [];
                  }
                });
              },
              subtitle: option['desc'],
              selected: option['value'] == _visibleType,
            );
          }).toList(),
        );
      },
      child: Container(
        padding: EdgeInsets.symmetric(vertical: 14.h),
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(color: AppPalette.of(context).divider, width: 0.5),
            bottom: BorderSide(color: AppPalette.of(context).divider, width: 0.5),
          ),
        ),
        child: Row(
          spacing: 8.w,
          children: [
            Icon(MyIcon.personCard, size: 20.w, color: AppPalette.of(context).textSecondary),
            Text(
              '谁可以看',
              style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                color: AppPalette.of(context).textPrimary,
              ),
            ),
            const Spacer(),
            Text(
              _visibleLabel,
              style: Theme.of(context).textTheme.bodySmall!.copyWith(
                color: AppPalette.of(context).textHint,
              ),
            ),
            Icon(
              Icons.chevron_right,
              color: AppPalette.of(context).arrowRight,
              size: 20.w,
            ),
          ],
        ),
      ),
    );
  }

  // 构建已选联系人区域
  Widget _buildVisibleContactsSection() {
    final contacts = _visibleContacts;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(vertical: 12.w),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: AppPalette.of(context).divider,
            width: 0.5,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8.h,
        children: [
          // 已选联系人列表
          if (contacts.isNotEmpty)
            Wrap(
              spacing: 8.w,
              runSpacing: 8.w,
              children: List.generate(contacts.length, (index) {
                final contact = contacts[index];
                return Container(
                  padding: EdgeInsets.only(left: 10.w, right: 2.w),
                  decoration: BoxDecoration(
                    color: AppPalette.of(context).inputBg,
                    borderRadius: BorderRadius.circular(AppRadius.pill.r),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 6.w,
                    children: [
                      ContactAvatar(
                        contactId: contact.contactId,
                        size: 22,
                        shape: .rectangle,
                      ),
                      Text(
                        contact.contactName,
                        style: Theme.of(context).textTheme.bodySmall!.copyWith(
                          color: AppPalette.of(context).textPrimary,
                        ),
                      ),
                      Semantics(
                        button: true,
                        label: '移除联系人 ${contact.contactName}',
                        excludeSemantics: true,
                        onTap: () => _removeVisibleUser(contact.contactId),
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => _removeVisibleUser(contact.contactId),
                          child: SizedBox(
                            width: 48.w,
                            height: 48.w,
                            child: Center(
                              child: Icon(
                                Icons.close,
                                size: 14.w,
                                color: AppPalette.of(context).textHint,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ),
          // 选择联系人入口
          GestureDetector(
            onTap: _selectVisibleUsers,
            child: Container(
              padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 8.w),
              decoration: BoxDecoration(
                color: AppPalette.of(context).inputBg,
                borderRadius: BorderRadius.circular(AppRadius.pill.r),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 4.w,
                children: [
                  Icon(
                    Icons.add,
                    size: 16.w,
                    color: AppPalette.of(context).textHint,
                  ),
                  Text(
                    contacts.isEmpty ? '选择联系人' : '继续添加',
                    style: Theme.of(context).textTheme.bodySmall!.copyWith(
                      color: AppPalette.of(context).textHint,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // 选项配置区域
  Widget _buildConfig() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildVisibleTypeRow(),
        // 可见类型为2(部分可见)或3(不给谁看)时显示联系人选择
        if (_visibleType == 2 || _visibleType == 3)
          _buildVisibleContactsSection(),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return PopScope(
      // 系统返回/侧滑统一走取消确认，避免误丢未发表内容；空内容仍直接退出
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _cancelPublish();
      },
      child: Scaffold(
        backgroundColor: palette.surface,
        body: AnnotatedRegion<SystemUiOverlayStyle>(
          value: palette.overlay
              .copyWith(systemNavigationBarColor: Colors.transparent),
          child: SafeArea(
            child: Column(
              children: [
                // 顶栏固定，不随内容/键盘滚动出视口
                _buildTop(),
                Expanded(
                  child: ListView(
                    children: [
                      SizedBox(height: 16.h),
                      Padding(
                        padding: EdgeInsets.symmetric(horizontal: 20.w),
                        child: Column(
                          crossAxisAlignment: .start,
                          spacing: 12.h,
                          children: [
                            _buildTextInput(),
                            _buildImageUpload(),
                            _buildConfig(),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }
}
