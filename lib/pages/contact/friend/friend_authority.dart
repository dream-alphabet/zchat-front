import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import 'package:zchat/api/contact.dart';
import 'package:zchat/common/toast.dart';
import 'package:zchat/model/contact.dart';
import 'package:zchat/model/enums/contact.dart';
import 'package:zchat/stores/contact.dart';
import 'package:zchat/widgets/page_header.dart';
import 'package:zchat/theme/app_theme.dart';

// 好友权限
class FriendAuthorityPage extends StatefulWidget {
  const FriendAuthorityPage({super.key});

  @override
  State<FriendAuthorityPage> createState() => _FriendAuthorityPageState();
}

class _FriendAuthorityPageState extends State<FriendAuthorityPage> {
  // 联系人id
  String _contactId = '';
  // 当前权限
  int _permission = ContactPermissionEnum.allowMoments;
  // 联系人store
  final _userContactController = Get.find<UserContactController>();

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (ModalRoute.of(context) != null) {
        // 接收路由参数
        final params =
            ModalRoute.of(context)!.settings.arguments as Map<String, dynamic>;
        _contactId = params['contactId'];
        _initPermission();
      }
    });
  }

  // 初始化权限
  Future<void> _initPermission() async {
    // 优先从联系人store获取
    final contact = _userContactController.getUserContact(_contactId);
    if (contact != null) {
      _permission = contact.permission;
      setState(() {});
      return;
    }
    // 联系人store没有，从接口获取
    try {
      final contactInfo = await getContactInfoApi(_contactId);
      if (!mounted) return;
      if (contactInfo?.permission != null) {
        _permission = contactInfo!.permission!;
        setState(() {});
      }
    } catch (_) {
      // request.dart 已弹提示
    }
  }

  // 更新权限
  bool _isSaving = false;

  void _updatePermission(int permission) async {
    if (_isSaving) return;
    _isSaving = true;
    try {
      await updateContactSettingApi(
        UpdateContactSettingReq(contactId: _contactId, permission: permission),
      );
      if (!mounted) return;
      setState(() => _permission = permission);
      // 更新本地store
      _userContactController.updateContact(_contactId, permission: permission);
      ToastUtils.showGlobalToast(msg: '设置成功');
    } catch (_) {
      // request.dart 已弹提示
    } finally {
      _isSaving = false;
    }
  }

  // 权限选项行
  Widget _buildOptionRow(
    String title,
    String desc,
    int permission,
    bool showBorder,
  ) {
    final selected = _permission == permission;
    final palette = AppPalette.of(context);
    return Material(
      color: palette.surface,
      child: InkWell(
        onTap: () => _updatePermission(permission),
        child: Container(
          width: double.infinity,
          padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 14.h),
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
              Expanded(
                child: Column(
                  crossAxisAlignment: .start,
                  spacing: 4.h,
                  children: [
                    Text(
                      title,
                      style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                        color: palette.textPrimary,
                      ),
                    ),
                    Text(
                      desc,
                      style: Theme.of(context).textTheme.labelMedium!.copyWith(
                        color: palette.textSecondary,
                      ),
                    ),
                  ],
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
                title: '朋友权限',
                showLeftBackIcon: true,
                showRightIcon: false,
                showBorder: true,
              ),
              Container(
                width: double.infinity,
                color: palette.surface,
                padding: EdgeInsets.only(bottom: 4.h),
                child: Column(
                  children: [
                    _buildOptionRow(
                      '允许看朋友圈',
                      '对方可以查看你的朋友圈动态',
                      ContactPermissionEnum.allowMoments,
                      true,
                    ),
                    _buildOptionRow(
                      '仅聊天',
                      '对方只能查看你的聊天记录，不能查看你的朋友圈等',
                      ContactPermissionEnum.onlyChat,
                      false,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
