import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import 'package:zchat/api/contact.dart';
import 'package:zchat/common/toast.dart';
import 'package:zchat/model/contact.dart';
import 'package:zchat/model/enums/contact.dart';
import 'package:zchat/stores/contact.dart';
import 'package:zchat/widgets/contact_avatar.dart';
import 'package:zchat/widgets/header_save_button.dart';
import 'package:zchat/widgets/page_header.dart';
import 'package:zchat/widgets/unsaved_changes_guard.dart';
import 'package:zchat/theme/app_theme.dart';

// 我在群里的昵称
class GroupNicknamePage extends StatefulWidget {
  const GroupNicknamePage({super.key});

  @override
  State<GroupNicknamePage> createState() => _GroupNicknamePageState();
}

class _GroupNicknamePageState extends State<GroupNicknamePage> {
  // 群聊信息
  String _groupId = '';

  // 群聊昵称输入框控制器
  final _groupNicknameController = TextEditingController();

  // 群聊昵称
  String _groupNickname = '';

  // 联系人store
  final _userContactController = Get.find<UserContactController>();

  @override
  void initState() {
    super.initState();
    // 接收路由参数
    Future.microtask(() {
      if (ModalRoute.of(context) != null) {
        final params =
            ModalRoute.of(context)!.settings.arguments as Map<String, dynamic>;
        setState(() {
          _groupId = params['groupId'];
          final contact = _userContactController.findUserContact(
            _groupId,
            UserContactTypeEnum.group,
          );
          if (contact != null) {
            _savedGroupNickname = contact.groupNickname ?? '';
            _groupNickname = _savedGroupNickname;
            _groupNicknameController.text = _groupNickname;
          }
        });
      }
    });
  }

  // 修改群昵称
  bool _isSaving = false;
  String _savedGroupNickname = '';
  bool get _hasUnsavedChanges =>
      _groupNickname.trim() != _savedGroupNickname;

  void _updateGroupNickname() async {
    if (_isSaving || !_hasUnsavedChanges) return;
    final nickname = _groupNickname.trim();
    setState(() => _isSaving = true);
    try {
      await updateContactSettingApi(
        UpdateContactSettingReq(
          contactId: _groupId,
          groupNickname: nickname,
        ),
      );
      if (!mounted) return;
      _savedGroupNickname = nickname;
      // 更新本地store的群昵称（空字符串表示清空）
      _userContactController.updateContact(
        _groupId,
        groupNickname: nickname,
      );
      Navigator.pop(context);
      ToastUtils.showGlobalToast(msg: '更新成功');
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
        '昵称修改后，只会在群内显示，群内成员都可以看见。',
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodySmall!.copyWith(
          color: AppPalette.of(context).textSecondary,
        ),
      ),
    );
  }

  // 构建输入框
  Widget _buildInput() {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 25.w, vertical: 10.w),
      child: Row(
        crossAxisAlignment: .center,
        spacing: 10.w,
        children: [
          ContactAvatar(contactId: _groupId, shape: .rectangle),
          Expanded(
            child: TextField(
              controller: _groupNicknameController,
              onChanged: (value) => setState(() => _groupNickname = value),
              textInputAction: .done,
              maxLength: 20,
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
                hintText: '请输入昵称',
                hintStyle: Theme.of(context).textTheme.bodyMedium!.copyWith(
                  color: AppPalette.of(context).textHint,
                ),
                border: InputBorder.none,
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
                  title: '我在群里的昵称',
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
                      onPressed: _updateGroupNickname,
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
    _groupNicknameController.dispose();
    super.dispose();
  }
}
