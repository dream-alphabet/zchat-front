import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import 'package:zchat/api/contact.dart';
import 'package:zchat/common/constants.dart';
import 'package:zchat/common/event_bus.dart';
import 'package:zchat/common/toast.dart';
import 'package:zchat/model/contact.dart';
import 'package:zchat/model/enums/contact.dart';
import 'package:zchat/model/enums/group.dart';
import 'package:zchat/stores/user.dart';
import 'package:zchat/widgets/contact_avatar.dart';
import 'package:zchat/widgets/dialog.dart';
import 'package:zchat/widgets/ink_click.dart';
import 'package:zchat/theme/app_theme.dart';

// 联系人信息(用户/群聊)
class ContactInfoPage extends StatefulWidget {
  const ContactInfoPage({super.key});

  @override
  State<ContactInfoPage> createState() => _ContactInfoPageState();
}

class _ContactInfoPageState extends State<ContactInfoPage> {
  // 联系人id(用户/群聊)
  String _contactId = '';
  // 联系人信息
  ContactInfoRes? _contactInfo;
  // 用户信息store
  final _userController = Get.find<UserController>();
  StreamSubscription<ServerMsgEvent>? _statusSubscription;

  @override
  void initState() {
    super.initState();
    _statusSubscription = eventBus.on<ServerMsgEvent>().listen((event) {
      if (event.type != ServerMsgType.contactStatusUpdate) return;
      final data = event.msg;
      if (data is Map && data['contactId'] == _contactId) {
        if (mounted) {
          unawaited(_getContactInfo());
        }
      }
    });
    // 接收联系人id参数
    Future.microtask(() {
      if (ModalRoute.of(context) != null) {
        final params =
            ModalRoute.of(context)!.settings.arguments as Map<String, dynamic>;
        _contactId = params['contactId'];
        _getContactInfo();
      }
    });
  }

  @override
  void dispose() {
    _statusSubscription?.cancel();
    super.dispose();
  }

  // 获取联系人信息
  Future<void> _getContactInfo() async {
    try {
      final contactInfo = await getContactInfoApi(_contactId);
      if (!mounted) return;
      // 结果为空
      if (contactInfo == null) {
        ToastUtils.showGlobalToast(msg: '用户/群聊不存在');
        Navigator.pop(context);
        return;
      }
      // 群聊状态为已解散
      if (contactInfo.contactType == UserContactTypeEnum.group &&
          contactInfo.groupStatus == GroupStatusEnum.dissolve) {
        await showPromptDialog(context, '群聊已解散');
        if (!mounted) return;
        Navigator.pop(context);
        return;
      }
      // 搜索邮箱时后端会返回真实 userId，后续加好友/朋友圈等操作都用真实 id
      if (contactInfo.contactId.isNotEmpty) {
        _contactId = contactInfo.contactId;
      }
      _contactInfo = contactInfo;
      // 非好友/非群成员不在头像更新推送范围内，进入资料页时主动刷新一次头像
      unawaited(AvatarGlobal.refresh(_contactId));
      setState(() {});
    } catch (_) {
      // request.dart 已弹提示
    }
  }

  // 构建顶部操作区域
  Widget _buildTop() {
    final palette = AppPalette.of(context);
    return Container(
      width: double.infinity,
      color: palette.surface,
      padding: EdgeInsetsDirectional.symmetric(
        horizontal: 15.w,
        vertical: 20.w,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Semantics(
            button: true,
            label: '返回',
            child: InkResponse(
              onTap: () {
                Navigator.pop(context);
              },
              radius: 22.w,
              child: SizedBox(
                width: 48.w,
                height: 48.w,
                child: Center(
                  child: Icon(
                    Icons.arrow_back_ios_new_rounded,
                    size: 20.sp,
                    color: palette.textPrimary,
                  ),
                ),
              ),
            ),
          ),
          // 跳转到聊天信息页面(只有好友有)
          if (_contactInfo?.contactType == UserContactTypeEnum.user &&
              UserContactStatusEnum.isFriendLike(_contactInfo?.contactStatus))
            Semantics(
              button: true,
              label: '更多操作',
              child: InkResponse(
                onTap: () {
                  Navigator.pushNamed(
                    context,
                    RoutePath.chatInfo,
                    arguments: {'contactId': _contactId},
                  );
                },
                radius: 22.w,
                child: SizedBox(
                  width: 48.w,
                  height: 48.w,
                  child: Center(
                    child: Icon(
                      Icons.more_horiz_rounded,
                      size: 24.w,
                      color: palette.textPrimary,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  // 构建中间信息
  Widget _buildCenter() {
    final palette = AppPalette.of(context);
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(16.w, 4.h, 16.w, 20.h),
      color: palette.surface,
      child: Row(
        spacing: 14.w,
        children: [
          ContactAvatar(contactId: _contactId, size: 64),
          Expanded(
            child: Text(
              _contactInfo?.contactName ?? '',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.headlineSmall!.copyWith(
                color: palette.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // 性别显示文案
  String get _genderText {
    // 机器人没有性别概念
    if (_contactId == GlobalConstants.robotContactId) {
      return '未知';
    }
    final gender = _contactInfo?.gender;
    if (gender == null) {
      return '未设置';
    }
    return gender == 1 ? '男' : '女';
  }

  // 签名显示文案
  String get _personDescText {
    final desc = _contactInfo?.personDesc;
    if (desc == null || desc.isEmpty) {
      return '未填写';
    }
    return desc;
  }

  // 好友信息行(标题+值)
  Widget _buildInfoRow(String title, String value, {GestureTapCallback? onTap}) {
    final palette = AppPalette.of(context);
    return InkClick(
      onTap: onTap,
      backgroundColor: palette.surface,
      child: Container(
        width: double.infinity,
        padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 14.h),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: palette.divider,
              width: 0.5,
            ),
          ),
        ),
        child: Row(
          children: [
            Text(
              title,
              style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                color: palette.textPrimary,
              ),
            ),
            SizedBox(width: 12.w),
            Expanded(
              child: Text(
                value,
                textAlign: TextAlign.right,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall!.copyWith(
                  color: palette.textHint,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // 好友信息卡(性别/个性签名, 仅好友显示)
  Widget _buildUserInfoCard() {
    final palette = AppPalette.of(context);
    return Container(
      width: double.infinity,
      color: palette.surface,
      child: Column(
        children: [
          _buildInfoRow('性别', _genderText),
          // 签名过长省略，点击查看完整文本
          _buildInfoRow('个性签名', _personDescText, onTap: _showPersonDescDialog),
        ],
      ),
    );
  }

  // 查看完整个性签名
  void _showPersonDescDialog() {
    final desc = _personDescText;
    if (desc == '未填写') {
      return;
    }
    showContentDialog(context, title: '个性签名', content: desc);
  }

  // 底部操作按钮
  Widget _buildBottomBtn(String name, GestureTapCallback onTap) {
    final palette = AppPalette.of(context);
    return Semantics(
      button: true,
      label: name,
      excludeSemantics: true,
      onTap: onTap,
      child: InkClick(
        onTap: onTap,
        backgroundColor: palette.surface,
        child: Container(
          width: double.infinity,
          height: 52.h,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(color: palette.divider, width: 0.5),
            ),
          ),
          child: Text(
            name,
            style: Theme.of(context).textTheme.bodyLarge!.copyWith(
              color: palette.link,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }

  // 是否显示朋友圈入口(自己或好友)
  bool _showMomentsEntry() {
    final contactInfo = _contactInfo;
    if (contactInfo == null) return false;
    // 自己
    if (_contactId == _userController.userInfo.value?.userId) return true;
    // 群聊没有朋友圈
    if (contactInfo.contactType != UserContactTypeEnum.user) return false;
    // 好友
    if (contactInfo.contactStatus != UserContactStatusEnum.friend) return false;
    // 对方设置了我仅聊天，隐藏朋友圈入口
    if (contactInfo.canViewMoments == false) return false;
    return true;
  }

  // 构建朋友圈入口
  Widget _buildMomentsEntry() {
    return InkClick(
      onTap: () {
        Navigator.pushNamed(
          context,
          RoutePath.momentsUser,
          arguments: {
            'userId': _contactId,
            'nickname': _contactInfo?.contactName ?? '',
          },
        );
      },
      backgroundColor: AppPalette.of(context).surface,
      child: Container(
        width: double.infinity,
        padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 14.h),
        child: Row(
          spacing: 10.w,
          children: [
            Icon(
              Icons.photo_library_outlined,
              size: 22.w,
              color: AppPalette.of(context).textPrimary,
            ),
            Text(
              '朋友圈',
              style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                color: AppPalette.of(context).textPrimary,
              ),
            ),
            const Spacer(),
            Icon(
              Icons.chevron_right,
              size: 20.w,
              color: AppPalette.of(context).arrowRight,
            ),
          ],
        ),
      ),
    );
  }

  // 底部提示
  Widget _buildWarn(String info) {
    final palette = AppPalette.of(context);
    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 14.h),
      alignment: Alignment.center,
      color: palette.surface,
      child: Text(
        info,
        style: Theme.of(context).textTheme.bodyMedium!.copyWith(
          color: palette.textSecondary,
        ),
      ),
    );
  }

  // 是否可以添加到通讯录
  bool _canAdd() {
    // 已经是好友不能添加
    return !UserContactStatusEnum.isFriendLike(_contactInfo?.contactStatus);
  }

  // 构建底部操作区域
  Widget _buildBottom() {
    return Column(
      children: [
        if (_canAdd())
          _buildBottomBtn('添加到通讯录', () async {
            final joinType = await Navigator.pushNamed(
              context,
              RoutePath.addContact,
              arguments: {
                'contactId': _contactId,
                'contactType': _contactInfo?.contactType,
              },
            );
            // 如果联系人添加类型是直接添加，重新获取联系人信息
            if (joinType == JoinTypeEnum.directAdd) {
              _getContactInfo();
            }
          }),
        if (UserContactStatusEnum.isFriendLike(_contactInfo?.contactStatus))
          _buildBottomBtn('发消息', () {
            Navigator.pushNamed(
              context,
              RoutePath.chatMessage,
              arguments: {
                'contactId': _contactInfo?.contactId,
                'contactType': _contactInfo?.contactType,
                'sessionId': _contactInfo?.sessionId,
              },
            );
          }),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return Scaffold(
      backgroundColor: palette.sectionBg,
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: palette.overlay.copyWith(
          systemNavigationBarColor: Colors.transparent,
        ),
        child: SafeArea(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildTop(),
                _buildCenter(),
                SizedBox(height: 8.h),
                if (_contactInfo?.contactType == UserContactTypeEnum.user &&
                    UserContactStatusEnum.isFriendLike(_contactInfo?.contactStatus))
                  _buildUserInfoCard(),
                if (_showMomentsEntry()) _buildMomentsEntry(),
                SizedBox(height: 12.h),
                _contactId != _userController.userInfo.value?.userId
                    ? _buildBottom()
                    : _buildWarn('不能和自己添加好友'),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
