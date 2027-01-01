import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import 'package:zchat/api/user.dart';
import 'package:zchat/common/toast.dart';
import 'package:zchat/model/user.dart';
import 'package:zchat/stores/user.dart';
import 'package:zchat/widgets/header_save_button.dart';
import 'package:zchat/widgets/unsaved_changes_guard.dart';
import 'package:zchat/widgets/page_header.dart';
import 'package:zchat/theme/app_theme.dart';

// 个性签名编辑
class PersonDescPage extends StatefulWidget {
  const PersonDescPage({super.key});

  @override
  State<PersonDescPage> createState() => _PersonDescPageState();
}

class _PersonDescPageState extends State<PersonDescPage> {
  // 用户store
  final _userController = Get.find<UserController>();
  // 签名输入框控制器
  final _descController = TextEditingController();

  @override
  void initState() {
    super.initState();
    // 设置当前签名
    _descController.text = _userController.userInfo.value?.personDesc ?? '';
  }

  bool _isSaving = false;

  bool get _hasUnsavedChanges =>
      _descController.text.trim() !=
      (_userController.userInfo.value?.personDesc ?? '');

  // 保存个性签名(空文本则清空签名)
  Future<void> _save() async {
    if (_isSaving || !_hasUnsavedChanges) return;
    setState(() => _isSaving = true);
    try {
      final desc = _descController.text.trim();
      final user = await updateUserInfoApi(UpdateUserInfoReq(personDesc: desc));
      _userController.userInfo.value = user;
      ToastUtils.showGlobalToast(msg: '已保存');
      if (!mounted) return;
      Navigator.pop(context);
    } catch (_) {
      // request.dart 已弹提示
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return UnsavedChangesPopScope(
      isDirty: () => _hasUnsavedChanges,
      child: Scaffold(
        backgroundColor: palette.sectionBg,
        body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: palette.overlay,
        child: SafeArea(
          child: Column(
            children: [
              PageHeader(
                title: '个性签名',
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
                    onPressed: _save,
                  ),
                ],
              ),
              Container(
                width: double.infinity,
                margin: EdgeInsets.fromLTRB(16.w, 12.h, 16.w, 0),
                color: palette.surface,
                padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 10.h),
                child: TextField(
                  controller: _descController,
                  onChanged: (_) => setState(() {}),
                  maxLength: 200,
                  maxLines: 3,
                  style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                    color: palette.textPrimary,
                  ),
                  decoration: InputDecoration(
                    border: InputBorder.none,
                    hintText: '请输入个性签名',
                    hintStyle: Theme.of(context).textTheme.bodyMedium!.copyWith(
                      color: palette.textHint,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        ),
      ),
    );
  }
}
