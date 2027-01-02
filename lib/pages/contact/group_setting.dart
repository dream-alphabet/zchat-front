import 'dart:convert';
import 'dart:math';

import 'package:dashed_border/dashed_border.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import 'package:zchat/api/chat.dart';
import 'package:zchat/api/contact.dart';
import 'package:zchat/api/group.dart';
import 'package:zchat/common/animation.dart';
import 'package:zchat/common/constants.dart';
import 'package:zchat/common/icon.dart';
import 'package:zchat/common/toast.dart';
import 'package:zchat/model/chat.dart';
import 'package:zchat/model/contact.dart';
import 'package:zchat/model/enums/chat.dart';
import 'package:zchat/model/enums/contact.dart';
import 'package:zchat/model/group.dart';
import 'package:zchat/pages/contact/contact_select.dart';
import 'package:zchat/stores/contact.dart';
import 'package:zchat/stores/session.dart';
import 'package:zchat/stores/user.dart';
import 'package:zchat/widgets/contact_avatar.dart';
import 'package:zchat/widgets/dialog.dart';
import 'package:zchat/widgets/ink_click.dart';
import 'package:zchat/widgets/modal.dart';
import 'package:zchat/widgets/page_header.dart';
import 'package:zchat/widgets/wechat_switch.dart';
import 'package:zchat/theme/app_theme.dart';

// 群聊设置
class GroupSettingPage extends StatefulWidget {
  const GroupSettingPage({super.key});

  @override
  State<GroupSettingPage> createState() => _GroupSettingPageState();
}

class _GroupSettingPageState extends State<GroupSettingPage> {
  // 会话store
  final _sessionStore = Get.find<ChatSessionStore>();

  // 联系人store
  final _userContactController = Get.find<UserContactController>();

  // 用户store
  final _userController = Get.find<UserController>();

  // 成员列表
  List<UserContactRes> _memberList = [];

  // 成员列表区域显示几行
  int get _memberRows => ((min(_memberList.length, 24) + 1) / 5).ceil();


  // 群聊id
  String _groupId = '';

  // 群聊信息
  Group? _group;

  // 当前用户是否是群主
  bool get isGroupOwner =>
      _userController.userInfo.value?.userId == _group?.groupOwnerId;

  @override
  void initState() {
    super.initState();
    // 接收群聊id参数
    Future.microtask(() {
      if (ModalRoute.of(context) != null) {
        final params =
            ModalRoute.of(context)!.settings.arguments as Map<String, dynamic>;
        _groupId = params['groupId'];
        _getGroupSettings();
      }
    });
  }

  // 获取群聊设置信息
  void _getGroupSettings() async {
    try {
      final res = await getGroupSettingsApi(_groupId);
      if (!mounted) return;
      setState(() {
        _memberList = res.members;
        _group = res.group;
      });
    } catch (_) {
      // request.dart 已弹提示
    }
  }

  // 发送群聊卡片
  Future<bool> _sendGroupCard(
    UserContactRes receiver,
    PersonCardData groupInfo,
  ) async {
    try {
      // 发送消息
      final msg = await sendMessageApi(
        SendMsgReq(
          contactId: receiver.contactId,
          contactType: UserContactTypeEnum.user,
          messageType: MessageTypeEnum.personCard.type,
          messageContent: MessageTypeEnum.personCard.messageContent,
          data: jsonEncode(groupInfo.toJson()),
        ),
      );
      // 更新会话的lastMessage和lastReceiveTime
      _sessionStore.updateLastMessage(
        msg.sessionId,
        MessageTypeEnum.personCard.messageContent,
        msg.sendTime,
      );
      return true;
    } catch (_) {
      // request.dart 已弹提示
      return false;
    }
  }

  // 邀请好友加入群聊(发送群聊卡片)
  void _inviteFriend() {
    // 跳转到联系人选择页面选择群成员
    Navigator.push(
      context,
      RouteUtils.slideUp(
        (context) => ContactSelectPage(
          onSelect: (receiver) async {
            final groupInfo = PersonCardData(
              contactId: _groupId,
              contactType: UserContactTypeEnum.group,
              contactName: _group?.groupName ?? '',
            );
            final result = await showSendConfirmModal(
              context,
              receiver,
              groupInfo,
              type: '群聊',
            );
            // 用户是否点击发送按钮
            final confirm = result != null && result;
            // 用户点击了确认发送
            if (confirm) {
              final sent = await _sendGroupCard(receiver, groupInfo);
              // 发送结果用轻提示，不用弹窗打断
              if (sent) {
                ToastUtils.showGlobalToast(msg: '已发送');
              }
              // 发送成功才关闭选人页；失败留在原地，用户可重试
              return sent;
            }
            return false;
          },
        ),
      ),
    );
  }

  // 跳转到全部群成员页面，点击成员跳转到联系人信息页面
  Future<void> _showAllGroupMembers() async {
    final contact =
        await Navigator.pushNamed(
              context,
              RoutePath.contactSelect,
              arguments: {'contactList': _memberList, 'groupId': _groupId},
            )
            as UserContactRes?;
    // 没有选择
    if (contact == null) {
      return;
    }
    // 前往联系人信息页面（群成员记录里 userId 才是成员 id，contactId 是群 id）
    Navigator.pushNamed(
      context,
      RoutePath.contactInfo,
      arguments: {'contactId': contact.userId},
    );
  }

  // 构建设置行（左侧标题，右侧内容+箭头）
  Widget _buildSettingRow(String title, {Widget? trailing}) {
    final palette = AppPalette.of(context);
    return Row(
      mainAxisAlignment: .spaceBetween,
      spacing: 10.w,
      children: [
        Text(
          title,
          style: Theme.of(context).textTheme.bodyMedium!.copyWith(
            color: palette.textPrimary,
          ),
        ),
        Row(
          mainAxisSize: .min,
          spacing: 5.w,
          children: [
            ?trailing,
            Icon(MyIcon.arrowRight, size: 16.sp, color: palette.arrowRight),
          ],
        ),
      ],
    );
  }

  // 构建设置列表行（点击效果 + 水平边距 + 可选底部分隔线）
  Widget _buildListItem({
    required VoidCallback onTap,
    required Widget child,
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
          border: showBorder
              ? Border(
                  bottom: BorderSide(color: palette.divider, width: 0.5),
                )
              : null,
        ),
        child: child,
      ),
    );
  }

  // 解散/退出群聊
  bool _isOperatingGroup = false;

  void _dissolveOrExitGroup() async {
    if (_isOperatingGroup) return;
    // 弹出确认框
    final confirm = await showPromptDialog(
      context,
      showCancel: true,
      '是否${isGroupOwner ? '解散' : '退出'}该群聊',
      confirmText: isGroupOwner ? '解散' : '退出',
      destructive: true,
    );
    // 取消操作
    if (confirm == null || !confirm) {
      return;
    }
    _isOperatingGroup = true;
    try {
      if (isGroupOwner) {
        await dissolveGroupApi(_groupId);
        if (!mounted) return;
        ToastUtils.showGlobalToast(msg: '群聊已解散');
        // 删除联系人列表和会话列表中的群聊
        _sessionStore.delSession(_groupId);
        _userContactController.delGroup(_groupId);
        // 返回上一页并告知群聊已解散
        Navigator.pop(context, UserContactStatusEnum.delete);
      } else {
        await delContactApi(_groupId, UserContactTypeEnum.group);
        if (!mounted) return;
        ToastUtils.showGlobalToast(msg: '退出成功');
        // 删除联系人和会话
        _userContactController.delGroup(_groupId);
        _sessionStore.delSession(_groupId);
        Navigator.pop(context, UserContactStatusEnum.delete);
      }
    } catch (_) {
      // request.dart 已弹提示
    } finally {
      _isOperatingGroup = false;
    }
  }

  // 构建一行成员
  Widget _buildRow(int index) {
    // 开始索引
    final startIndex = index * 5;
    return Padding(
      padding: EdgeInsetsGeometry.only(bottom: 10.w),
      child: Row(
        mainAxisAlignment: .spaceAround,
        crossAxisAlignment: .start,
        children: List.generate(5, (index) {
          final memberIndex = startIndex + index;
          // 成员超过 24 人时只展示前 24 人，并保留 + 号邀请入口
          final visibleCount = min(_memberList.length, 24);
          // 索引越界，使用SizedBox占位
          if (memberIndex > visibleCount) {
            return SizedBox(width: 45.w);
          }
          // 末尾追加的+号
          if (memberIndex == visibleCount) {
            final palette = AppPalette.of(context);
            return Semantics(
              button: true,
              label: '邀请成员',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _inviteFriend,
                child: Container(
                  width: 45.w,
                  height: 45.w,
                  decoration: BoxDecoration(
                    color: Colors.transparent,
                    border: DashedBorder(
                      color: palette.arrowRight, // 边框颜色
                      width: 1.w, // 边框宽度
                      dashLength: 8.w, // 虚线线段长度
                      dashGap: 4.w, // 虚线间隔
                      borderRadius: BorderRadius.circular(AppRadius.md.r), // 圆角
                    ),
                  ),
                  alignment: .center,
                  child: Icon(
                    Icons.add,
                    size: 25.w,
                    color: palette.arrowRight,
                  ),
                ),
              ),
            );
          }
          return GestureDetector(
            onTap: () {
              // 前往联系人信息页面
              Navigator.pushNamed(
                context,
                RoutePath.contactInfo,
                arguments: {'contactId': _memberList[memberIndex].userId},
              );
            },
            child: SizedBox(
              height: 60.w + 14.sp,
              width: 60.w,
              child: Column(
                mainAxisAlignment: .spaceBetween,
                children: [
                  ContactAvatar(
                    contactId: _memberList[memberIndex].userId,
                    shape: .rectangle,
                    size: 45,
                  ),
                  Text(
                    _memberList[memberIndex].contactName,
                    style: Theme.of(context).textTheme.bodySmall!.copyWith(
                      color: AppPalette.of(context).textPrimary,
                      overflow: .ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          );
        }),
      ),
    );
  }

  // 构建群聊成员列表区域
  Widget _buildGroupMemberList() {
    final palette = AppPalette.of(context);
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(15.w),
      color: palette.surface,
      child: Column(
        children: [
          Column(
            children: List.generate(_memberRows, (index) => _buildRow(index)),
          ),
          if (_memberList.length > 24)
            GestureDetector(
              onTap: _showAllGroupMembers,
              child: Row(
                mainAxisSize: .min,
                spacing: 5.w,
                children: [
                  Text(
                    '更多群成员',
                    style: Theme.of(context).textTheme.bodySmall!.copyWith(
                      color: palette.link,
                    ),
                  ),
                  Icon(
                    MyIcon.arrowRight,
                    size: 16.sp,
                    color: AppColors.primary,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  // 群聊名称
  Widget _buildGroupName() {
    final palette = AppPalette.of(context);
    return _buildSettingRow(
      '群聊名称',
      trailing: Text(
        _group?.groupName ?? '',
        style: TextStyle(color: palette.textHint, overflow: .ellipsis),
      ),
    );
  }

  // 群二维码
  Widget _buildGroupQrCode() {
    final palette = AppPalette.of(context);
    return _buildSettingRow(
      '群二维码',
      trailing: Icon(MyIcon.qrCode, size: 20.sp, color: palette.textHint),
    );
  }

  // 群公告
  Widget _buildGroupNotice() => _buildSettingRow('群公告');

  // 群备注
  Widget _buildRemark() => _buildSettingRow('群备注');

  // 我在群里的昵称
  Widget _buildGroupNickname() => _buildSettingRow('我在群里的昵称');

  // 群文件
  Widget _buildGroupFile() => _buildSettingRow('群文件');

  // 构建功能区域
  Widget _buildFunction() {
    // 功能项列表（页面组件 + 对应路由）
    final functionList = <(Widget, String)>[
      (_buildGroupName(), RoutePath.groupName),
      (_buildGroupQrCode(), RoutePath.groupQrcode),
      (_buildGroupNotice(), RoutePath.groupNotice),
      (_buildRemark(), RoutePath.groupRemark),
      (_buildGroupNickname(), RoutePath.groupNickname),
      (_buildGroupFile(), RoutePath.groupFile),
    ];
    return Container(
      width: double.infinity,
      color: AppPalette.of(context).surface,
      child: Column(
        children: List.generate(functionList.length, (index) {
          final (item, path) = functionList[index];
          return _buildListItem(
            onTap: () async {
              // 群信息未返回时入口仍在渲染，避免带着 null 进入二维码页
              if (path == RoutePath.groupQrcode && _group == null) {
                showPromptDialog(
                  context,
                  '群信息尚未加载完成，请稍后重试',
                  confirmText: '知道了',
                );
                return;
              }
              // 群聊名称只有群主可以修改
              if (path == RoutePath.groupName && !isGroupOwner) {
                showPromptDialog(context, '只有群主才可以修改', confirmText: '知道了');
                return;
              }
              await Navigator.pushNamed(
                context,
                path,
                arguments: {'group': _group, 'groupId': _groupId},
              );
              if (!mounted) return;
              // 子页修改成功后重新拉取，刷新群名称/群公告并避免再次预填旧值
              if (path == RoutePath.groupName || path == RoutePath.groupNotice) {
                _getGroupSettings();
              }
            },
            showBorder: index < functionList.length - 1,
            child: item,
          );
        }),
      ),
    );
  }

  // 切换消息免打扰
  bool _isSavingDisturb = false;

  void _toggleDisturb(bool value) async {
    if (_isSavingDisturb) return;
    setState(() => _isSavingDisturb = true);
    final disturb = value ? DisturbStatusEnum.open : DisturbStatusEnum.close;
    try {
      await updateContactSettingApi(
        UpdateContactSettingReq(contactId: _groupId, disturb: disturb),
      );
      if (!mounted) return;
      // 更新本地store
      _userContactController.updateContact(_groupId, disturb: disturb);
      // 同步会话列表的免打扰状态(用于红点角标)
      _sessionStore.updateDisturb(_groupId, disturb);
      setState(() {});
    } catch (_) {
      // request.dart 已弹提示
    } finally {
      if (mounted) setState(() => _isSavingDisturb = false);
    }
  }

  // 消息免打扰
  Widget _buildDisturb() {
    // 当前免打扰状态
    final contact = _userContactController.getUserContact(_groupId);
    final disturb = contact?.disturb == DisturbStatusEnum.open;
    return _buildListItem(
      onTap: () => _toggleDisturb(!disturb),
      child: Row(
        mainAxisAlignment: .spaceBetween,
        children: [
          Text(
            '消息免打扰',
            style: Theme.of(context).textTheme.bodyMedium!.copyWith(
              color: AppPalette.of(context).textPrimary,
            ),
          ),
          WeChatSwitch(
            value: disturb,
            onChanged: _toggleDisturb,
            label: '消息免打扰',
            busy: _isSavingDisturb,
          ),
        ],
      ),
    );
  }

  // 查找聊天记录
  Widget _buildChatHistory() {
    return _buildListItem(
      onTap: () {
        Navigator.pushNamed(
          context,
          RoutePath.chatHistory,
          arguments: {'contactId': _groupId},
        );
      },
      child: _buildSettingRow('查找聊天记录'),
    );
  }

  // 构建退出/解散群聊按钮
  Widget _buildExitGroupBtn() {
    return _buildListItem(
      onTap: _dissolveOrExitGroup,
      child: Center(
        child: Text(
          isGroupOwner ? '解散群聊' : '退出群聊',
          style: Theme.of(context).textTheme.bodyMedium!.copyWith(
            color: AppPalette.of(context).dangerText,
            fontWeight: FontWeight.w500,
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
          child: ListView(
            children: [
              PageHeader(
                showLeftBackIcon: true,
                showBorder: true,
                title: '群聊设置',
                rightIconList: [
                  Semantics(
                    button: true,
                    label: '查找群成员',
                    child: InkResponse(
                      onTap: _showAllGroupMembers,
                      radius: 22.w,
                      child: SizedBox(
                        width: 48.w,
                        height: 48.w,
                        child: Center(
                          child: Icon(
                            MyIcon.search,
                            size: 24.w,
                            color: palette.textPrimary,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
                showRightIcon: true,
              ),
              _buildGroupMemberList(),
              SizedBox(height: 8.h),
              _buildFunction(),
              SizedBox(height: 8.h),
              Container(color: palette.surface, child: _buildDisturb()),
              Container(color: palette.surface, child: _buildChatHistory()),
              SizedBox(height: 8.h),
              Container(color: palette.surface, child: _buildExitGroupBtn()),
              SizedBox(height: 24.h),
            ],
          ),
        ),
      ),
    );
  }
}
