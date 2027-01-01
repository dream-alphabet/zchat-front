import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:zchat/api/group.dart';
import 'package:zchat/common/toast.dart';
import 'package:zchat/model/group.dart';
import 'package:zchat/widgets/contact_avatar.dart';
import 'package:zchat/widgets/header_save_button.dart';
import 'package:zchat/widgets/page_header.dart';
import 'package:zchat/widgets/unsaved_changes_guard.dart';
import 'package:zchat/theme/app_theme.dart';

// 群名称
class GroupNamePage extends StatefulWidget {
  const GroupNamePage({super.key});

  @override
  State<GroupNamePage> createState() => _GroupNamePageState();
}

class _GroupNamePageState extends State<GroupNamePage> {
  // 群聊信息
  Group? _group;

  // 群名称输入框控制器（预填当前群名，直接改而不是从占位提示重打）
  final _groupNameController = TextEditingController();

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
          _groupNameController.text = _group?.groupName ?? '';
        });
      }
    });
  }

  bool _isSaving = false;

  bool get _hasUnsavedChanges =>
      _groupNameController.text.trim() != (_group?.groupName ?? '');

  // 更新群名称
  void _updateGroupName() async {
    if (_isSaving || !_hasUnsavedChanges) return;
    final newGroupName = _groupNameController.text.trim();
    if (newGroupName.isEmpty) {
      ToastUtils.showGlobalToast(msg: '群名称不能为空');
      return;
    }
    setState(() => _isSaving = true);
    try {
      await updateGroupApi(
        _group!.groupId,
        UpdateGroupReq(groupName: newGroupName),
      );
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
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 20.w),
      child: Text(
        '修改群聊名称后，将在群内通知其他成员。',
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodySmall!.copyWith(
          color: AppPalette.of(context).textSecondary,
        ),
      ),
    );
  }

  // 构建输入框
  Widget _buildInput() {
    final palette = AppPalette.of(context);
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 16.w),
      child: Row(
        crossAxisAlignment: .center,
        spacing: 10.w,
        children: [
          ContactAvatar(contactId: _group?.groupId ?? '', shape: .rectangle),
          Expanded(
            child: TextField(
              controller: _groupNameController,
              onChanged: (_) => setState(() {}),
              style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                color: palette.textPrimary,
              ),
              textInputAction: .done,
              maxLength: 50,
              maxLines: 1,
              // 隐藏计数文本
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
                constraints: BoxConstraints(minHeight: 48.h),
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
          ),
        ],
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
                  title: '修改群聊名称',
                  showLeftBackIcon: true,
                  onBack: () => confirmDiscardAndPop(
                    context,
                    isDirty: () => _hasUnsavedChanges,
                  ),
                  showRightIcon: true,
                  showBorder: true,
                  rightIconList: [
                    HeaderSaveButton(
                      busy: _isSaving,
                      enabled: _hasUnsavedChanges,
                      onPressed: _updateGroupName,
                    ),
                  ],
                ),
                SizedBox(height: 16.h),
                _buildNotice(),
                SizedBox(height: 12.h),
                _buildInput(),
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
    _groupNameController.dispose();
    super.dispose();
  }
}
