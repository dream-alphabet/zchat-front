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
import 'package:zchat/theme/app_theme.dart';
import 'package:zchat/widgets/header_save_button.dart';
import 'package:zchat/widgets/page_header.dart';
import 'package:zchat/widgets/unsaved_changes_guard.dart';

// 好友备注
class FriendRemarkPage extends StatefulWidget {
  const FriendRemarkPage({super.key});

  @override
  State<FriendRemarkPage> createState() => _FriendRemarkPageState();
}

class _FriendRemarkPageState extends State<FriendRemarkPage> {
  // 备注输入框控制器
  final _remarkController = TextEditingController();

  // 备注
  String _remark = '';
  String _savedRemark = '';

  // 联系人id
  String _contactId = '';

  // 联系人store
  final _userContactController = Get.find<UserContactController>();

  // 会话store
  final _sessionStore = Get.find<ChatSessionStore>();

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (ModalRoute.of(context) != null) {
        // 接收路由参数
        final params =
            ModalRoute.of(context)!.settings.arguments as Map<String, dynamic>;
        _contactId = params['contactId'];
        final contact = _userContactController.findUserContact(_contactId, UserContactTypeEnum.user);
        if (contact != null) {
          setState(() {
            _savedRemark = contact.remark ?? '';
            _remark = _savedRemark;
            _remarkController.text = _remark;
          });
        }
      }
    });
  }

  // 更新备注
  bool _isSaving = false;
  bool get _hasUnsavedChanges => _remarkController.text != _savedRemark;

  void _updateRemark() async {
    if (_isSaving || !_hasUnsavedChanges) return;
    setState(() => _isSaving = true);
    try {
      await updateContactSettingApi(
        UpdateContactSettingReq(contactId: _contactId, remark: _remark),
      );
      if (!mounted) return;
      _savedRemark = _remark;
      // 修改本地store remark
      _userContactController.updateContact(_contactId, remark: _remark);
      _sessionStore.updateRemark(_remark, contactId: _contactId);
      Navigator.pop(context);
      ToastUtils.showGlobalToast(msg: '更新成功');
    } catch (_) {
      // request.dart 已弹提示
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  // 构建输入框
  Widget _buildInput() {
    final palette = AppPalette.of(context);
    return Padding(
      padding: EdgeInsetsGeometry.symmetric(horizontal: 16.w),
      child: Column(
        crossAxisAlignment: .start,
        spacing: 8.h,
        children: [
          Text(
            '备注',
            style: Theme.of(context).textTheme.bodySmall!.copyWith(
              color: palette.textSecondary,
            ),
          ),
          TextField(
            controller: _remarkController,
            onChanged: (value) {
              setState(() {
                _remark = value;
              });
            },
            style: Theme.of(context).textTheme.bodyMedium!.copyWith(
              color: palette.textPrimary,
            ),
            decoration: InputDecoration(
              filled: true,
              fillColor: palette.inputBg,
              hintText: '添加备注',
              hintStyle: Theme.of(context).textTheme.bodyMedium!.copyWith(
                color: palette.textHint,
              ),
              constraints: BoxConstraints(),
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
                title: '设置备注',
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
              _buildInput(),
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
