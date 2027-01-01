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

// 聊天设置（只有设置项，没有联系人资料）
class ChatInfoPage extends StatefulWidget {
  const ChatInfoPage({super.key});

  @override
  State<ChatInfoPage> createState() => _ChatInfoPageState();
}

class _ChatInfoPageState extends State<ChatInfoPage> {
  // 联系人id
  String _contactId = '';
  // 消息免打扰
  bool _disturb = false;
  bool _isIniting = false;
  bool _isSavingDisturb = false;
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

  // 初始化免打扰状态（优先联系人store，缺失再从接口取）
  Future<void> _initDisturb() async {
    if (_isIniting) return;
    _isIniting = true;
    final contact = _userContactController.getUserContact(_contactId);
    if (contact != null) {
      _isIniting = false;
      _disturb = contact.disturb == DisturbStatusEnum.open;
      if (mounted) setState(() {});
      return;
    }
    try {
      final contactInfo = await getContactInfoApi(_contactId);
      if (!mounted) return;
      if (contactInfo?.disturb != null) {
        setState(() {
          _disturb = contactInfo!.disturb == DisturbStatusEnum.open;
        });
      }
    } catch (_) {
      // request.dart 已弹提示
    } finally {
      _isIniting = false;
    }
  }

  // 切换消息免打扰（请求成功后再更新界面和本地 store）
  void _toggleDisturb(bool value) async {
    if (_isSavingDisturb) return;
    setState(() => _isSavingDisturb = true);
    final disturb = value ? DisturbStatusEnum.open : DisturbStatusEnum.close;
    try {
      await updateContactSettingApi(
        UpdateContactSettingReq(contactId: _contactId, disturb: disturb),
      );
      if (!mounted) return;
      setState(() => _disturb = value);
      _userContactController.updateContact(_contactId, disturb: disturb);
      // 同步会话列表的免打扰状态(用于红点角标)
      _sessionStore.updateDisturb(_contactId, disturb);
    } catch (_) {
      // request.dart 已弹提示
    } finally {
      if (mounted) setState(() => _isSavingDisturb = false);
    }
  }

  // 构建cell行
  Widget _buildRow(Widget child, {GestureTapCallback? onTap}) {
    final palette = AppPalette.of(context);
    return InkClick(
      onTap: onTap,
      backgroundColor: palette.surface,
      child: Container(
        width: double.infinity,
        margin: EdgeInsets.symmetric(horizontal: 16.w),
        constraints: BoxConstraints(minHeight: AppSizes.listRowMinHeight.h),
        alignment: Alignment.centerLeft,
        child: child,
      ),
    );
  }

  // 构建需要跳转页面的行
  Widget _buildNavigateRow(String text, String routePath) {
    return _buildRow(
      Row(
        mainAxisAlignment: .spaceBetween,
        children: [
          Text(
            text,
            style: Theme.of(context).textTheme.bodyMedium!.copyWith(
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
                title: '聊天设置',
                showLeftBackIcon: true,
                showRightIcon: false,
                showBorder: true,
              ),
              SizedBox(height: 8.h),
              // 与群聊设置同层展示，不再藏进“朋友设置”
              _buildRow(
                onTap: () => _toggleDisturb(!_disturb),
                Row(
                  mainAxisAlignment: .spaceBetween,
                  children: [
                    Text(
                      '消息免打扰',
                      style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                        color: palette.textPrimary,
                      ),
                    ),
                    WeChatSwitch(
                      value: _disturb,
                      onChanged: _toggleDisturb,
                      label: '消息免打扰',
                      busy: _isSavingDisturb,
                    ),
                  ],
                ),
              ),
              SizedBox(height: 8.h),
              _buildNavigateRow('查找聊天记录', RoutePath.chatHistory),
              SizedBox(height: 8.h),
              _buildNavigateRow('朋友设置', RoutePath.friendSetting),
            ],
          ),
        ),
      ),
    );
  }
}
