import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import 'package:zchat/api/user.dart';
import 'package:zchat/common/toast.dart';
import 'package:zchat/model/user.dart';
import 'package:zchat/stores/user.dart';
import 'package:zchat/widgets/page_header.dart';
import 'package:zchat/theme/app_theme.dart';

// 性别选择
class GenderPage extends StatefulWidget {
  const GenderPage({super.key});

  @override
  State<GenderPage> createState() => _GenderPageState();
}

class _GenderPageState extends State<GenderPage> {
  // 用户store
  final _userController = Get.find<UserController>();

  bool _isSaving = false;

  // 更新性别
  Future<void> _updateGender(int gender) async {
    if (_isSaving) return;
    _isSaving = true;
    try {
      final user = await updateUserInfoApi(UpdateUserInfoReq(gender: gender));
      _userController.userInfo.value = user;
      ToastUtils.showGlobalToast(msg: '设置成功');
      if (!mounted) return;
      Navigator.pop(context);
    } catch (_) {
      // request.dart 已弹提示
    } finally {
      _isSaving = false;
    }
  }

  // 性别选项行
  Widget _buildOptionRow(String title, int gender, bool showBorder) {
    final selected = _userController.userInfo.value?.gender == gender;
    final palette = AppPalette.of(context);
    return Material(
      color: palette.surface,
      child: InkWell(
        onTap: () => _updateGender(gender),
        child: Container(
          width: double.infinity,
          padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 15.h),
          decoration: BoxDecoration(
            border: showBorder
                ? Border(
                    bottom: BorderSide(
                      color: palette.divider,
                      width: 0.5,
                    ),
                  )
                : null,
          ),
          child: Row(
            mainAxisAlignment: .spaceBetween,
            children: [
              Text(
                title,
                style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                  color: palette.textPrimary,
                ),
              ),
              Icon(
                selected ? Icons.check_circle : Icons.circle_outlined,
                color: selected ? AppColors.primary : palette.arrowRight,
                size: 22.w,
              ),
            ],
          ),
        ),
      ),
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
          child: Column(
            children: [
              PageHeader(
                title: '性别',
                showLeftBackIcon: true,
                showRightIcon: false,
                showBorder: true,
              ),
              Container(
                width: double.infinity,
                color: palette.surface,
                child: Obx(
                  () => Column(
                    children: [
                      _buildOptionRow('男', 1, true),
                      _buildOptionRow('女', 0, false),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
