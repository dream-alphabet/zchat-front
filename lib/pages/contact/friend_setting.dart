import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import 'package:zchat/api/contact.dart';
import 'package:zchat/common/constants.dart';
import 'package:zchat/common/event_bus.dart';
import 'package:zchat/common/icon.dart';
import 'package:zchat/common/toast.dart';
import 'package:zchat/model/enums/contact.dart';
import 'package:zchat/stores/contact.dart';
import 'package:zchat/widgets/ink_click.dart';
import 'package:zchat/widgets/page_header.dart';
import 'package:zchat/widgets/dialog.dart';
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
  // 联系人状态：1好友 4已拉黑 5被对方拉黑
  int _status = -1;
  bool _isLoadingStatus = true;
  bool _isSavingBlock = false;
  final _contactStore = Get.find<UserContactController>();
  StreamSubscription<ServerMsgEvent>? _statusSubscription;

  @override
  void initState() {
    super.initState();
    _statusSubscription = eventBus.on<ServerMsgEvent>().listen((event) {
      if (event.type != ServerMsgType.contactStatusUpdate) return;
      final data = event.msg;
      if (data is Map && data['contactId'] == _contactId) {
        final status = data['status'];
        if (status is int && mounted) {
          setState(() {
            _status = status;
            _isLoadingStatus = false;
          });
        }
      }
    });
    Future.microtask(() {
      if (ModalRoute.of(context) != null) {
        // 接收路由参数
        final params =
            ModalRoute.of(context)!.settings.arguments as Map<String, dynamic>;
        _contactId = params['contactId'];
        _loadStatus();
      }
    });
  }

  @override
  void dispose() {
    _statusSubscription?.cancel();
    super.dispose();
  }

  Future<void> _loadStatus() async {
    try {
      final info = await getContactInfoApi(_contactId);
      if (!mounted) return;
      setState(() {
        _status = info?.contactStatus ?? -1;
        _isLoadingStatus = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _isLoadingStatus = false);
      }
    }
  }

  Future<void> _toggleBlock(bool value) async {
    if (_isSavingBlock) return;
    if (value) {
      final ok = await showPromptDialog(
        context,
        '拉黑后，对方无法给你发消息，双方朋友圈互相不可见，且无法发起音视频通话。好友关系和聊天记录会保留。',
        showCancel: true,
        confirmText: '拉黑',
        destructive: true,
      );
      if (ok != true || !mounted) return;
    }
    setState(() => _isSavingBlock = true);
    try {
      if (value) {
        await blockContactApi(_contactId);
      } else {
        await unblockContactApi(_contactId);
      }
      if (!mounted) return;
      final nextStatus =
          value ? UserContactStatusEnum.blocked : UserContactStatusEnum.friend;
      setState(() {
        _status = nextStatus;
        _isSavingBlock = false;
      });
      _contactStore.updateStatus(_contactId, nextStatus);
      ToastUtils.showGlobalToast(msg: value ? '已加入黑名单' : '已解除黑名单');
    } catch (_) {
      if (mounted) {
        setState(() => _isSavingBlock = false);
      }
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
        constraints: BoxConstraints(minHeight: AppSizes.listRowMinHeight.h),
        alignment: Alignment.centerLeft,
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

  Widget _buildBlockRow() {
    final palette = AppPalette.of(context);
    final blockedByOther = _status == UserContactStatusEnum.beBlocked;
    return _buildRow(
      Row(
        mainAxisAlignment: .spaceBetween,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: .start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '加入黑名单',
                  style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                    color: palette.textPrimary,
                  ),
                ),
                if (blockedByOther)
                  Padding(
                    padding: EdgeInsets.only(top: 2.h),
                    child: Text(
                      '对方已将你拉黑',
                      style: Theme.of(context).textTheme.bodySmall!.copyWith(
                        color: palette.textHint,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          WeChatSwitch(
            value: _status == UserContactStatusEnum.blocked,
            onChanged: _toggleBlock,
            label: '加入黑名单',
            busy:
                _isSavingBlock ||
                _isLoadingStatus ||
                blockedByOther ||
                _status < 0,
          ),
        ],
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
                title: '朋友设置',
                showLeftBackIcon: true,
                showRightIcon: false,
                showBorder: true,
              ),
              _buildNavigateRow('备注', RoutePath.friendRemark, showBorder: true),
              _buildNavigateRow('朋友权限', RoutePath.friendAuthority, showBorder: true),
              _buildBlockRow(),
            ],
          ),
        ),
      ),
    );
  }
}
