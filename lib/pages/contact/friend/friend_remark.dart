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
            _remark = contact.remark ?? '';
            _remarkController.text = _remark;
          });
        }
      }
    });
  }

  // 更新备注
  bool _isSaving = false;

  void _updateRemark() async {
    if (_isSaving) return;
    _isSaving = true;
    try {
      await updateContactSettingApi(
        UpdateContactSettingReq(contactId: _contactId, remark: _remark),
      );
      if (!mounted) return;
      // 修改本地store remark
      _userContactController.updateContact(_contactId, remark: _remark);
      _sessionStore.updateRemark(_remark, contactId: _contactId);
      ToastUtils.showGlobalToastAsync(msg: '更新成功').whenComplete(() {
        if (mounted) Navigator.pop(context);
      });
    } catch (_) {
      // request.dart 已弹提示
    } finally {
      _isSaving = false;
    }
  }

  // 构建顶部按钮
  Widget _buildTopBtns() {
    return Padding(
      padding: EdgeInsetsGeometry.symmetric(horizontal: 15.w, vertical: 10.w),
      child: Row(
        mainAxisAlignment: .spaceBetween,
        children: [
          Semantics(
            button: true,
            label: '取消',
            child: InkWell(
              onTap: () {
                Navigator.pop(context);
              },
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 6.w, vertical: 10.h),
                child: Text(
                  '取消',
                  style: TextStyle(
                    fontSize: 15.sp,
                    color: AppPalette.of(context).textPrimary,
                  ),
                ),
              ),
            ),
          ),
          PrimaryButton(
            text: '完成',
            height: 36,
            fontSize: 15,
            onPressed: _updateRemark,
          ),
        ],
      ),
    );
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
            style: TextStyle(fontSize: 13.sp, color: palette.textSecondary),
          ),
          TextField(
            controller: _remarkController,
            onChanged: (value) {
              setState(() {
                _remark = value;
              });
            },
            style: TextStyle(fontSize: 15.sp, color: palette.textPrimary),
            decoration: InputDecoration(
              filled: true,
              fillColor: palette.inputBg,
              hintText: '添加备注',
              hintStyle: TextStyle(
                color: palette.textHint,
                fontSize: 15.sp,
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
    return Scaffold(
      backgroundColor: palette.surface,
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: palette.overlay,
        child: SafeArea(
          child: Column(
            children: [
              _buildTopBtns(),
              SizedBox(height: 24.h),
              Text(
                '设置备注',
                style: TextStyle(
                  fontSize: 20.sp,
                  fontWeight: .w600,
                  color: palette.textPrimary,
                ),
              ),
              SizedBox(height: 24.h),
              _buildInput(),
            ],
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
