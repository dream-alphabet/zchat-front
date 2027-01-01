import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import 'package:zchat/api/group.dart';
import 'package:zchat/common/toast.dart';
import 'package:zchat/model/group.dart';
import 'package:zchat/stores/user.dart';
import 'package:zchat/widgets/header_save_button.dart';
import 'package:zchat/widgets/unsaved_changes_guard.dart';
import 'package:zchat/widgets/page_header.dart';
import 'package:zchat/theme/app_theme.dart';

// 群公告
class GroupNoticePage extends StatefulWidget {
  const GroupNoticePage({super.key});

  @override
  State<GroupNoticePage> createState() => _GroupNoticePageState();
}

class _GroupNoticePageState extends State<GroupNoticePage> {
  // 群聊信息
  Group? _group;

  // 群公告输入框控制器
  final _groupNoticeController = TextEditingController();

  // 用户store
  final _userController = Get.find<UserController>();

  // 当前用户是否是群主
  bool get isGroupOwner =>
      _userController.userInfo.value?.userId == _group?.groupOwnerId;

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
          _savedNotice = _group?.groupNotice ?? '';
          _groupNoticeController.text = _savedNotice;
        });
      }
    });
  }

  bool _isSaving = false;
  String _savedNotice = '';

  bool get _hasUnsavedChanges =>
      _groupNoticeController.text.trim() != _savedNotice;

  // 修改群公告
  void _updateGroupNotice() async {
    if (_isSaving || !_hasUnsavedChanges) return;
    final newNotice = _groupNoticeController.text.trim();
    setState(() => _isSaving = true);
    try {
      await updateGroupApi(
        _group!.groupId,
        UpdateGroupReq(groupNotice: newNotice),
      );
      _savedNotice = newNotice;
      if (!mounted) return;
      Navigator.pop(context);
      ToastUtils.showGlobalToast(msg: '修改成功');
    } catch (_) {
      // request.dart 已弹提示
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  // 构建提示（标题已移到 PageHeader）
  Widget _buildNotice() {
    if (!isGroupOwner) return const SizedBox.shrink();
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 20.w),
      child: Text(
        '修改群公告后，将在群内通知其他成员。',
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodySmall!.copyWith(
          color: AppPalette.of(context).textSecondary,
        ),
      ),
    );
  }

  // 构建群公告输入框
  Widget _buildInput() {
    final palette = AppPalette.of(context);
    final border = OutlineInputBorder(
      borderRadius: .circular(AppRadius.lg.r),
      borderSide: BorderSide(color: palette.divider, width: 1.w),
    );
    return Padding(
      padding: EdgeInsetsGeometry.symmetric(horizontal: 16.w),
      child: TextField(
        controller: _groupNoticeController,
        onChanged: (_) => setState(() {}),
        textInputAction: .done,
        maxLength: 500,
        maxLines: 5,
        style: Theme.of(context).textTheme.bodyMedium!.copyWith(
          color: palette.textPrimary,
        ),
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
          enabledBorder: border,
          focusedBorder: border.copyWith(
            borderSide: BorderSide(color: AppColors.primary, width: 1.w),
          ),
          border: border,
        ),
      ),
    );
  }

  // 构建查看群公告区域
  Widget _buildGroupNoticeView() {
    final palette = AppPalette.of(context);
    final hasNotice = _group != null && _group!.groupNotice.isNotEmpty;
    return Container(
      width: double.infinity,
      margin: EdgeInsets.symmetric(horizontal: 16.w),
      padding: EdgeInsets.all(14.w),
      decoration: BoxDecoration(
        color: palette.surface,
        border: .all(color: palette.divider, width: 0.5),
        borderRadius: .circular(AppRadius.lg.r),
      ),
      child: Text(
        hasNotice ? _group!.groupNotice : '暂无群公告',
        style: Theme.of(context).textTheme.bodyMedium!.copyWith(
          height: 1.45,
          color: hasNotice ? palette.textPrimary : palette.textHint,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return UnsavedChangesPopScope(
      isDirty: () => _hasUnsavedChanges,
      child: Scaffold(
        backgroundColor: palette.surface,
        body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: palette.overlay,
        child: SafeArea(
          child: Column(
            children: [
              PageHeader(
                title: isGroupOwner ? '修改群公告' : '群公告',
                showLeftBackIcon: true,
                onBack: () => confirmDiscardAndPop(
                  context,
                  isDirty: () => _hasUnsavedChanges,
                ),
                showRightIcon: isGroupOwner,
                showBorder: true,
                rightIconList: isGroupOwner
                    ? [
                        HeaderSaveButton(
                          busy: _isSaving,
                          enabled: _hasUnsavedChanges,
                          onPressed: _updateGroupNotice,
                        ),
                      ]
                    : const [],
              ),
              SizedBox(height: 20.h),
              _buildNotice(),
              if (isGroupOwner) SizedBox(height: 12.h),
              isGroupOwner ? _buildInput() : _buildGroupNoticeView(),
              Expanded(child: SizedBox()),
            ],
          ),
        ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _groupNoticeController.dispose();
    super.dispose();
  }
}
