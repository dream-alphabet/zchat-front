import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import 'package:zchat/common/constants.dart';
import 'package:zchat/model/contact.dart';
import 'package:zchat/model/enums/contact.dart';
import 'package:zchat/stores/contact.dart';
import 'package:zchat/stores/session.dart';
import 'package:zchat/widgets/chat_blank.dart';
import 'package:zchat/widgets/contact_avatar.dart';
import 'package:zchat/widgets/ink_click.dart';
import 'package:zchat/widgets/page_header.dart';
import 'package:zchat/theme/app_theme.dart';

// 群聊
class GroupChatPage extends StatefulWidget {
  const GroupChatPage({super.key});

  @override
  State<GroupChatPage> createState() => _GroupChatPageState();
}

class _GroupChatPageState extends State<GroupChatPage> {
  // 联系人store
  final _userContactController = Get.find<UserContactController>();
  // 会话store
  final _sessionStore = Get.find<ChatSessionStore>();

  // 列表项
  Widget _buildListItem(UserContactRes group, bool showBorder) {
    final palette = AppPalette.of(context);
    return InkClick(
      backgroundColor: palette.surface,
      onTap: () {
        // 优先使用已存在的会话id，无会话时传空串(发送消息后自动创建会话)
        final session = _sessionStore.sessionList.firstWhereOrNull(
          (s) => s.contactId == group.contactId,
        );
        Navigator.pushNamed(
          context,
          RoutePath.chatMessage,
          arguments: {
            'contactId': group.contactId,
            'contactType': UserContactTypeEnum.group,
            'sessionId': session?.sessionId ?? '',
          },
        );
      },
      child: Padding(
        padding: EdgeInsets.only(left: 16.w),
        child: Row(
          spacing: 12.w,
          children: [
            ContactAvatar(contactId: group.contactId, size: 44),
            Expanded(
              child: Container(
                height: 60.h,
                alignment: Alignment.centerLeft,
                decoration: BoxDecoration(
                  border: Border(
                    bottom: showBorder
                        ? BorderSide(
                            color: palette.divider,
                            width: 0.5,
                          )
                        : BorderSide.none,
                  ),
                ),
                child: Text(
                  group.contactName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                    color: palette.textPrimary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
          ],
        ),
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
          child: Obx(() {
        final groups = _userContactController.groupList;
        return ListView.builder(
          itemCount: 1 + (groups.isEmpty ? 1 : groups.length),
          itemBuilder: (context, index) {
            if (index == 0) {
              return const PageHeader(
                title: '群聊',
                showLeftBackIcon: true,
                showRightIcon: false,
              );
            }
            if (groups.isEmpty) {
              if (_userContactController.groupLoading.value) {
                return Padding(
                  padding: EdgeInsets.symmetric(vertical: 40.h),
                  child: const Center(child: CircularProgressIndicator()),
                );
              }
              if (_userContactController.groupLoadFailed.value) {
                return Padding(
                  padding: EdgeInsets.symmetric(vertical: 30.h),
                  child: ChatBlank(
                    msg: '网络不可用，无法加载群聊\n请检查网络后重试',
                    actionText: '重试',
                    onAction: () {
                      _userContactController.getGroupList().catchError((_) {});
                    },
                  ),
                );
              }
              return Padding(
                padding: EdgeInsets.symmetric(vertical: 30.h),
                child: ChatBlank(
                  msg: '还没有加入群聊',
                  actionText: '创建群聊',
                  onAction: () {
                    Navigator.pushNamed(context, RoutePath.createGroup);
                  },
                ),
              );
            }
            final groupIndex = index - 1;
            return _buildListItem(
              groups[groupIndex],
              groupIndex < groups.length - 1,
            );
          },
        );
      }),
        ),
      ),
    );
  }
}
