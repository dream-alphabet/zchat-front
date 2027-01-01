import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import 'package:zchat/api/contact.dart';
import 'package:zchat/common/toast.dart';
import 'package:zchat/model/contact.dart';
import 'package:zchat/model/enums/contact.dart';
import 'package:zchat/stores/user.dart';
import 'package:zchat/widgets/page_header.dart';
import 'package:zchat/widgets/unsaved_changes_guard.dart';
import 'package:zchat/widgets/wechat_switch.dart';
import 'package:zchat/theme/app_theme.dart';

// 添加到通讯录
class AddContactPage extends StatefulWidget {
  const AddContactPage({super.key});

  @override
  State<AddContactPage> createState() => _AddContactPageState();
}

class _AddContactPageState extends State<AddContactPage> {
  // 用户信息store
  final _userController = Get.find<UserController>();
  // 打招呼内容输入框控制器
  final _applyInfoController = TextEditingController();
  // 备注输入框控制器
  final _applyRemarkController = TextEditingController();
  // 联系人id
  String _contactId = '';
  // 联系人类型(0:好友 1:群聊)
  int _contactType = UserContactTypeEnum.user;
  // 是否仅聊天(仅好友申请有效)
  bool _onlyChat = false;
  String _initialApplyInfo = '';
  static const String _initialRemark = '';
  static const bool _initialOnlyChat = false;

  bool get _hasUnsavedChanges =>
      _applyInfoController.text != _initialApplyInfo ||
      _applyRemarkController.text != _initialRemark ||
      _onlyChat != _initialOnlyChat;

  // 是否好友申请(群聊申请没有备注和权限一说)
  bool get _isUserApply => _contactType == UserContactTypeEnum.user;

  @override
  void initState() {
    super.initState();
    // 接收联系人id参数
    Future.microtask(() {
      if (!mounted) return;
      final route = ModalRoute.of(context);
      if (route != null) {
        final params = route.settings.arguments as Map<String, dynamic>;
        setState(() {
          _contactId = params['contactId'];
          _contactType = params['contactType'] ?? UserContactTypeEnum.user;
        });
      }
    });
    // 设置默认文本
    _applyInfoController.text = '我是${_userController.userInfo.value?.nickname ?? ''}';
    _initialApplyInfo = _applyInfoController.text;
  }

  bool _isSubmitting = false;

  // 发送添加朋友申请
  void _send() async {
    if (_isSubmitting) return;
    // 打招呼内容
    final applyInfo = _applyInfoController.text;
    if (applyInfo.isEmpty) {
      ToastUtils.showGlobalToast(msg: '打招呼内容不能为空');
      return;
    }
    _isSubmitting = true;
    try {
      // 备注
      final applyRemark = _applyRemarkController.text.trim();
      // 请求接口，返回联系人加入类型
      int joinType = await sendContactApplyApi(
        SendApplyReq(
          contactId: _contactId,
          applyInfo: applyInfo,
          applyRemark: _isUserApply && applyRemark.isNotEmpty ? applyRemark : null,
          applyPermission: _isUserApply
              ? (_onlyChat
                    ? ContactPermissionEnum.onlyChat
                    : ContactPermissionEnum.allowMoments)
              : null,
        ),
      );
      if (joinType == JoinTypeEnum.directAdd) {
        ToastUtils.showGlobalToast(msg: '添加成功');
      } else {
        ToastUtils.showGlobalToast(msg: '发送成功');
      }
      if (!mounted) return;
      Navigator.pop(context, joinType);
    } catch (_) {
      // request.dart 已弹提示
    } finally {
      _isSubmitting = false;
    }
  }

  // 打招呼内容
  Widget _buildApplyInfo() {
    final palette = AppPalette.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(16.w, 12.h, 16.w, 8.h),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8.h,
        children: [
          Text(
            '打招呼内容',
            style: Theme.of(context).textTheme.bodySmall!.copyWith(
              color: palette.textSecondary,
            ),
          ),
          TextField(
            controller: _applyInfoController,
            textInputAction: TextInputAction.done,
            style: Theme.of(context).textTheme.bodyMedium!.copyWith(
              color: palette.textPrimary,
            ),
            maxLength: 50,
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
              hintText: '打个招呼吧…',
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

  // 备注(仅好友申请)
  Widget _buildRemark() {
    final palette = AppPalette.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(16.w, 8.h, 16.w, 8.h),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8.h,
        children: [
          Text(
            '备注',
            style: Theme.of(context).textTheme.bodySmall!.copyWith(
              color: palette.textSecondary,
            ),
          ),
          TextField(
            controller: _applyRemarkController,
            textInputAction: TextInputAction.done,
            style: Theme.of(context).textTheme.bodyMedium!.copyWith(
              color: palette.textPrimary,
            ),
            maxLength: 20,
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
              hintText: '给朋友设置备注',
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

  // 仅聊天开关(仅好友申请)
  Widget _buildPermission() {
    final palette = AppPalette.of(context);
    return Container(
      width: double.infinity,
      margin: EdgeInsets.fromLTRB(16.w, 12.h, 16.w, 0),
      padding: EdgeInsets.fromLTRB(14.w, 4.h, 4.w, 12.h),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg.r),
        border: Border.all(color: palette.divider, width: 0.5),
      ),
      child: Column(
        children: [
          SizedBox(
            height: 48.h,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => _onlyChat = !_onlyChat),
              child: Row(
                mainAxisAlignment: .spaceBetween,
                children: [
                  Text(
                    '仅聊天',
                    style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                      color: palette.textPrimary,
                    ),
                  ),
                  WeChatSwitch(
                    value: _onlyChat,
                    label: '仅聊天',
                    onChanged: (value) {
                      setState(() => _onlyChat = value);
                    },
                  ),
                ],
              ),
            ),
          ),
          Text(
            '仅聊天时，对方只能查看你的聊天记录，不能查看你的朋友圈等',
            style: Theme.of(context).textTheme.labelMedium!.copyWith(
              color: palette.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  // 发送按钮
  Widget _buildSendBtn() {
    return PrimaryButton(
      text: '发送',
      width: 160.w,
      height: 48,
      onPressed: _send,
    );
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
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PageHeader(
                  title: '申请添加朋友',
                  showLeftBackIcon: true,
                  onBack: () => confirmDiscardAndPop(
                    context,
                    isDirty: () => _hasUnsavedChanges,
                  ),
                  showRightIcon: false,
                  showBorder: true,
                ),
                _buildApplyInfo(),
                if (_isUserApply) ...[
                  _buildRemark(),
                  _buildPermission(),
                ],
                SizedBox(height: 40.h),
                Center(child: _buildSendBtn()),
                SizedBox(height: 24.h),
              ],
            ),
          ),
        ),
      ),
      ),
    );
  }
}
