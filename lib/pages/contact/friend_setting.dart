import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import 'package:zchat/api/contact.dart';
import 'package:zchat/common/constants.dart';
import 'package:zchat/common/icon.dart';
import 'package:zchat/model/contact.dart';
import 'package:zchat/model/enums/contact.dart';
import 'package:zchat/stores/contact.dart';
import 'package:zchat/stores/session.dart';
import 'package:zchat/widgets/ink_click.dart';
import 'package:zchat/widgets/page_header.dart';
import 'package:zchat/widgets/wechat_switch.dart';
import 'package:zchat/theme/app_theme.dart';

// 好友设置
class FriendSettingPage extends StatefulWidget {
  const FriendSettingPage({super.key});

  @override
  State<FriendSettingPage> createState() => _FriendSettingPageState();
}

class _FriendSettingPageState extends State<FriendSettingPage> {
  // 联系人id
  String _contactId = '';
  // 是否免打扰
  bool _disturb = false;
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
        _initDisturb();
      }
    });
  }

  bool _isIniting = false;

  // 初始化免打扰状态
  Future<void> _initDisturb() async {
    if (_isIniting) return;
    _isIniting = true;
    // 优先从联系人store获取
    final contact = _userContactController.getUserContact(_contactId);
    if (contact != null) {
      _disturb = contact.disturb == DisturbStatusEnum.open;
      setState(() {});
      return;
    }
    // 联系人store没有，从接口获取
    try {
      final contactInfo = await getContactInfoApi(_contactId);
      if (!mounted) return;
      if (contactInfo?.disturb != null) {
        _disturb = contactInfo!.disturb == DisturbStatusEnum.open;
        setState(() {});
      }
    } catch (_) {
      // request.dart 已弹提示
    } finally {
      _isIniting = false;
    }
  }

  // 切换消息免打扰（请求成功后再更新界面和本地 store）
  bool _isSaving = false;

  void _toggleDisturb(bool value) async {
    if (_isSaving) return;
    _isSaving = true;
    try {
      await updateContactSettingApi(
        UpdateContactSettingReq(
          contactId: _contactId,
          disturb: value ? DisturbStatusEnum.open : DisturbStatusEnum.close,
        ),
      );
      if (!mounted) return;
      setState(() => _disturb = value);
      // 更新本地store
      _userContactController.updateContact(
        _contactId,
        disturb: value ? DisturbStatusEnum.open : DisturbStatusEnum.close,
      );
      // 同步会话列表的免打扰状态(用于红点角标)
      _sessionStore.updateDisturb(
        _contactId,
        value ? DisturbStatusEnum.open : DisturbStatusEnum.close,
      );
    } catch (_) {
      // request.dart 已弹提示
    } finally {
      _isSaving = false;
    }
  }

  // 构建cell行
  Widget _buildRow(
    Widget child, {
    GestureTapCallback? onTap,
    bool showBorder = false,
  }) {
    final palette = AppPalette.of(context);
    return InkClick(
      onTap: onTap,
      backgroundColor: palette.surface,
      child: Container(
        width: double.infinity,
        margin: EdgeInsets.symmetric(horizontal: 16.w),
        padding: EdgeInsets.symmetric(vertical: 14.h),
        decoration: BoxDecoration(
          border: Border(
            bottom: showBorder
                ? BorderSide(
                    width: 0.5,
                    color: palette.divider,
                  )
                : .none,
          ),
        ),
        child: child,
      ),
    );
  }

  // 构建需要跳转页面的行
  Widget _buildNavigateRow(
    String text,
    String routePath, {
    bool showBorder = false,
  }) {
    return _buildRow(
      showBorder: showBorder,
      Row(
        mainAxisAlignment: .spaceBetween,
        children: [
          Text(
            text,
            style: TextStyle(
              fontSize: 15.sp,
              color: AppPalette.of(context).textPrimary,
            ),
          ),
          Icon(
            MyIcon.arrowRight,
            size: 16.sp,
            color: AppPalette.of(context).arrowRight,
          ),
        ],
      ),
      onTap: () {
        Navigator.pushNamed(
          context,
          routePath,
          arguments: {'contactId': _contactId},
        );
      },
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
                title: '朋友设置',
                showLeftBackIcon: true,
                showRightIcon: false,
                showBorder: true,
              ),
              _buildNavigateRow('备注', RoutePath.friendRemark, showBorder: true),
              _buildRow(
                showBorder: true,
                Row(
                  mainAxisAlignment: .spaceBetween,
                  children: [
                    Text(
                      '消息免打扰',
                      style: TextStyle(
                        fontSize: 15.sp,
                        color: palette.textPrimary,
                      ),
                    ),
                    WeChatSwitch(value: _disturb, onChanged: _toggleDisturb),
                  ],
                ),
              ),
              _buildNavigateRow('朋友权限', RoutePath.friendAuthority),
            ],
          ),
        ),
      ),
    );
  }
}
