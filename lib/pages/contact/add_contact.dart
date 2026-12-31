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
            style: TextStyle(fontSize: 13.sp, color: palette.textSecondary),
          ),
          TextField(
            controller: _applyInfoController,
            textInputAction: TextInputAction.done,
            style: TextStyle(color: palette.textPrimary, fontSize: 15.sp),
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
              hintStyle: TextStyle(
                color: palette.textHint,
                fontSize: 15.sp,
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
            style: TextStyle(fontSize: 13.sp, color: palette.textSecondary),
          ),
          TextField(
            controller: _applyRemarkController,
            textInputAction: TextInputAction.done,
            style: TextStyle(color: palette.textPrimary, fontSize: 15.sp),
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
              hintStyle: TextStyle(
                color: palette.textHint,
                fontSize: 15.sp,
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
            height: 44.h,
            child: Row(
              mainAxisAlignment: .spaceBetween,
              children: [
                Text(
                  '仅聊天',
                  style: TextStyle(fontSize: 15.sp, color: palette.textPrimary),
                ),
                WeChatSwitch(
                  value: _onlyChat,
                  onChanged: (value) {
                    setState(() => _onlyChat = value);
                  },
                ),
              ],
            ),
          ),
          Text(
            '仅聊天时，对方只能查看你的聊天记录，不能查看你的朋友圈等',
            style: TextStyle(
              fontSize: 12.sp,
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
      height: 44,
      onPressed: _send,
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
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PageHeader(
                  title: '申请添加朋友',
                  showLeftBackIcon: true,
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
    );
  }
}
