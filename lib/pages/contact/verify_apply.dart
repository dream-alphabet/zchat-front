import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:zchat/api/contact.dart';
import 'package:zchat/common/toast.dart';
import 'package:zchat/model/contact.dart';
import 'package:zchat/model/enums/contact.dart';
import 'package:zchat/widgets/page_header.dart';
import 'package:zchat/widgets/wechat_switch.dart';
import 'package:zchat/theme/app_theme.dart';

// 验证联系人申请
class VerifyApplyPage extends StatefulWidget {
  const VerifyApplyPage({super.key});

  @override
  State<VerifyApplyPage> createState() => _VerifyApplyPageState();
}

class _VerifyApplyPageState extends State<VerifyApplyPage> {
  int _applyId = -1;
  // 申请类型(0:好友 1:群聊)
  int _contactType = UserContactTypeEnum.user;
  // 备注输入框控制器
  final _handleRemarkController = TextEditingController();
  // 是否仅聊天(仅好友申请有效)
  bool _onlyChat = false;

  // 是否好友申请
  bool get _isUserApply => _contactType == UserContactTypeEnum.user;

  @override
  void initState() {
    super.initState();
    // 接收联系人申请id参数
    Future.microtask(() {
      if (!mounted) return;
      final route = ModalRoute.of(context);
      if (route != null) {
        final params = route.settings.arguments as Map<String, dynamic>;
        setState(() {
          _applyId = params['applyId'];
          _contactType = params['contactType'] ?? UserContactTypeEnum.user;
        });
      }
    });
  }

  bool _isSubmitting = false;

  // 同意申请
  void agreeApply() async {
    if (_isSubmitting) return;
    _isSubmitting = true;
    try {
      // 备注
      final handleRemark = _handleRemarkController.text.trim();
      // 发送请求
      await handleApplyApi(
        HandleApplyReq(
          applyId: _applyId,
          status: ContactApplyStatusEnum.agree,
          handleRemark: _isUserApply && handleRemark.isNotEmpty ? handleRemark : null,
          handlePermission: _isUserApply
              ? (_onlyChat
                    ? ContactPermissionEnum.onlyChat
                    : ContactPermissionEnum.allowMoments)
              : null,
        ),
      );
      ToastUtils.showGlobalToast(msg: '已同意');
      if (!mounted) return;
      Navigator.pop(context, ContactApplyStatusEnum.agree);
    } catch (_) {
      // request.dart 已弹提示
    } finally {
      _isSubmitting = false;
    }
  }

  // 拒绝申请
  void rejectApply() async {
    if (_isSubmitting) return;
    _isSubmitting = true;
    try {
      // 发送请求
      await handleApplyApi(
        HandleApplyReq(
          applyId: _applyId,
          status: ContactApplyStatusEnum.reject,
          handleRemark: null,
          handlePermission: null,
        ),
      );
      ToastUtils.showGlobalToast(msg: '已拒绝');
      if (!mounted) return;
      Navigator.pop(context, ContactApplyStatusEnum.reject);
    } catch (_) {
      // request.dart 已弹提示
    } finally {
      _isSubmitting = false;
    }
  }

  // 备注输入框(仅好友申请)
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
            controller: _handleRemarkController,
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
      margin: EdgeInsets.symmetric(horizontal: 16.w),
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

  // 操作按钮
  Widget _buildBtn() {
    final palette = AppPalette.of(context);
    return Column(
      spacing: 10.h,
      children: [
        PrimaryButton(
          text: '同意',
          width: 160.w,
          height: 44,
          onPressed: agreeApply,
        ),
        Semantics(
          button: true,
          label: '拒绝',
          child: Material(
            color: palette.surface,
            borderRadius: BorderRadius.circular(AppRadius.pill.w),
            child: InkWell(
              borderRadius: BorderRadius.circular(AppRadius.pill.w),
              onTap: rejectApply,
              child: SizedBox(
                width: 160.w,
                height: 44.h,
                child: Center(
                  child: Text(
                    '拒绝',
                    style: TextStyle(
                      fontSize: 15.sp,
                      fontWeight: FontWeight.w500,
                      color: AppColors.danger,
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
              spacing: 12.h,
              children: [
                PageHeader(
                  title: '验证好友申请',
                  showBorder: true,
                  showRightIcon: false,
                  showLeftBackIcon: true,
                ),
                if (_isUserApply) ...[
                  _buildRemark(),
                  _buildPermission(),
                ],
                SizedBox(height: 16.h),
                _buildBtn(),
                SizedBox(height: 24.h),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
