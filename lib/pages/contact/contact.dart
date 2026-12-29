import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import 'package:zchat/common/icon.dart';
import 'package:zchat/common/constants.dart';
import 'package:zchat/stores/contact.dart';
import 'package:zchat/stores/message.dart';
import 'package:zchat/stores/user.dart';
import 'package:zchat/widgets/chat_blank.dart';
import 'package:zchat/widgets/contact_avatar.dart';
import 'package:zchat/widgets/ink_click.dart';
import 'package:zchat/widgets/page_header.dart';
import 'package:zchat/widgets/badge.dart';

// 联系人
class ContactPage extends StatefulWidget {
  const ContactPage({super.key});

  @override
  State<ContactPage> createState() => _ContactPageState();
}

class _ContactPageState extends State<ContactPage> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  // 联系人store
  final _userContactController = Get.find<UserContactController>();
  // 消息store
  final _messageStore = Get.find<MessageController>();
  // 用户store
  final _userController = Get.find<UserController>();

  // 功能列表数据
  final _functionList = [
    ListItemData(
      leftIcon: MyIcon.newFriend,
      rightName: '新的朋友',
      path: RoutePath.newFriend,
    ),
    ListItemData(
      leftIcon: MyIcon.groupChat,
      rightName: '群聊',
      path: RoutePath.groupChat,
    ),
  ];

  // 功能列表图标
  Widget _buildFunctionIcon(ListItemData data) {
    return data.path == RoutePath.newFriend
        ? Obx(
            () => UnreadCountBadge(
              count:
                  _messageStore.otherUnreadCount[UnreadType.contactApply] ?? 0,
              child: Container(
                width: 40.w,
                height: 40.w,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8.w),
                  color: const Color.fromRGBO(20, 134, 237, 1),
                ),
                child: Icon(data.leftIcon, color: Colors.white, size: 26.w),
              ),
            ),
          )
        : Container(
            width: 40.w,
            height: 40.w,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8.w),
              color: const Color.fromRGBO(20, 134, 237, 1),
            ),
            child: Icon(data.leftIcon, color: Colors.white, size: 26.w),
          );
  }

  // 列表项
  Widget _buildListItem(ListItemData data, bool showBorder) {
    return InkClick(
      backgroundColor: Colors.white,
      onTap: () {
        Navigator.pushNamed(
          context,
          data.path,
          arguments: {'contactId': data.userId},
        );
      },
      child: Container(
        padding: EdgeInsets.only(left: 15.w),
        child: Row(
          spacing: 15.w,
          children: [
            // 如果是功能列表项显示图标，联系人就显示头像
            data.isFunction
                ? _buildFunctionIcon(data)
                : ContactAvatar(contactId: data.userId ?? '-1'),
            Expanded(
              child: Container(
                padding: EdgeInsets.symmetric(vertical: 8.w),
                decoration: BoxDecoration(
                  border: Border(
                    bottom: showBorder
                        ? BorderSide(
                            color: const Color.fromRGBO(232, 232, 232, 1),
                            width: 1.w,
                          )
                        : BorderSide.none,
                  ),
                ),
                child: Container(
                  height: 40.w,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    data.rightName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: Colors.black, fontSize: 15.w),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // 构建功能列表
  Widget _buildFunctionList() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: List.generate(
        _functionList.length,
        (index) => _buildListItem(
          _functionList[index],
          index < _functionList.length - 1,
        ),
      ),
    );
  }

  // 联系人行（按 index 懒构建）
  Widget _buildContactItem(int index) {
    final contact = _userContactController.userList[index];
    return _buildListItem(
      ListItemData(
        userId: contact.contactId,
        isFunction: false,
        rightName: contact.contactName,
        path: RoutePath.contactInfo,
      ),
      index < _userContactController.userList.length - 1,
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Scaffold(
      backgroundColor: const Color.fromRGBO(237, 237, 237, 1),
      body: Obx(() {
        final contacts = _userContactController.userList;
        // 0: 头部 1: 功能列表 2: "联系人"标题 3+: 联系人（空时第 3 项为空态）
        final itemCount = contacts.isEmpty ? 4 : 3 + contacts.length;
        return ListView.builder(
          itemCount: itemCount,
          itemBuilder: (context, index) {
            if (index == 0) {
              return PageHeader(
                title: '通讯录',
                showLeftAvatar: true,
                userId: _userController.userInfo.value?.userId,
              );
            }
            if (index == 1) return _buildFunctionList();
            if (index == 2) {
              return Padding(
                padding: EdgeInsetsGeometry.symmetric(
                  horizontal: 15.w,
                  vertical: 10.w,
                ),
                child: Text(
                  '联系人',
                  style: TextStyle(
                    color: const Color.fromRGBO(97, 97, 97, 1),
                    fontSize: 14.sp,
                  ),
                ),
              );
            }
            if (contacts.isEmpty) {
              return ChatBlank(msg: '快去寻找好友吧!');
            }
            return _buildContactItem(index - 3);
          },
        );
      }),
    );
  }
}

// 列表项数据
class ListItemData {
  final String rightName;
  final IconData? leftIcon;
  final String? userId;
  final String path;
  final bool isFunction;

  ListItemData({
    this.leftIcon,
    this.userId,
    required this.rightName,
    required this.path,
    this.isFunction = true,
  });
}
