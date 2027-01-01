import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import 'package:zchat/api/contact.dart';
import 'package:zchat/common/toast.dart';
import 'package:zchat/model/contact.dart';
import 'package:zchat/model/enums/contact.dart';
import 'package:zchat/stores/contact.dart';
import 'package:zchat/stores/session.dart';
import 'package:zchat/widgets/contact_avatar.dart';
import 'package:zchat/widgets/header_save_button.dart';
import 'package:zchat/widgets/page_header.dart';
import 'package:zchat/widgets/unsaved_changes_guard.dart';
import 'package:zchat/theme/app_theme.dart';

// 群备注
class GroupRemarkPage extends StatefulWidget {
  const GroupRemarkPage({super.key});

  @override
  State<GroupRemarkPage> createState() => _GroupRemarkPageState();
}

class _GroupRemarkPageState extends State<GroupRemarkPage> {
  // 群聊信息
  String _groupId = '';

  // 备注输入框控制器
  final _remarkController = TextEditingController();

  // 备注
  String _remark = '';

  // 联系人store
  final _userContactController = Get.find<UserContactController>();

  // 会话store
  final _sessionStore = Get.find<ChatSessionStore>();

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
            _savedRemark = contact.remark ?? '';
            _remark = _savedRemark;
            _remarkController.text = _remark;
          }
        });
      }
    });
  }

  // 更新备注
  bool _isSaving = false;
  String _savedRemark = '';
  bool get _hasUnsavedChanges => _remarkController.text != _savedRemark;

  void _updateRemark() async {
    if (_isSaving || !_hasUnsavedChanges) return;
    setState(() => _isSaving = true);
    try {
      await updateContactSettingApi(
        UpdateContactSettingReq(contactId: _groupId, remark: _remark),
      );
      if (!mounted) return;
      _savedRemark = _remark;
      // 修改本地store remark
      _userContactController.updateContact(_groupId, remark: _remark);
      _sessionStore.updateRemark(_remark, contactId: _groupId);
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
        '群聊的备注仅自己可见',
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
              controller: _remarkController,
              onChanged: (value) => setState(() => _remark = value),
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
                hintText: '请输入备注',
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
                  title: '群备注',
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
                      onPressed: _updateRemark,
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
    _remarkController.dispose();
    super.dispose();
  }
}
