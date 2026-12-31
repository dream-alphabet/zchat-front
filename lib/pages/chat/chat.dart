import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import 'package:zchat/api/contact.dart';
import 'package:zchat/common/constants.dart';
import 'package:zchat/common/toast.dart';
import 'package:zchat/common/utils.dart';
import 'package:zchat/model/chat.dart';
import 'package:zchat/model/contact.dart';
import 'package:zchat/model/enums/contact.dart';
import 'package:zchat/stores/message.dart';
import 'package:zchat/stores/session.dart';
import 'package:zchat/widgets/badge.dart';
import 'package:zchat/widgets/chat_blank.dart';
import 'package:zchat/widgets/contact_avatar.dart';
import 'package:zchat/widgets/ink_click.dart';
import 'package:zchat/widgets/page_header.dart';
import 'package:zchat/theme/app_theme.dart';
import 'package:zchat/common/icon.dart';

// 聊天
class ChatPage extends StatefulWidget {
  const ChatPage({super.key});

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> with AutomaticKeepAliveClientMixin {
  // 会话store
  final _chatSessionStore = Get.find<ChatSessionStore>();
  // 消息store
  final _messageStore = Get.find<MessageController>();

  // 会话搜索关键词
  final _searchController = TextEditingController();
  String _keyword = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  // 按会话名/最后消息过滤
  List<ChatSessionRes> _filteredSessions() {
    final keyword = _keyword.trim().toLowerCase();
    if (keyword.isEmpty) return _chatSessionStore.sessionList;
    return _chatSessionStore.sessionList
        .where((s) =>
            s.contactName.toLowerCase().contains(keyword) ||
            (s.lastMessage ?? '').toLowerCase().contains(keyword))
        .toList();
  }

  // 置顶/取消置顶会话
  void _toggleTop(ChatSessionRes session) async {
    final isTop = session.isTop == 1 ? 0 : 1;
    try {
      await updateContactSettingApi(
        UpdateContactSettingReq(contactId: session.contactId, isTop: isTop),
      );
      _chatSessionStore.updateTop(session.contactId, isTop);
      ToastUtils.showGlobalToast(msg: isTop == 1 ? '已置顶' : '已取消置顶');
    } catch (_) {
      // request.dart 已弹提示
    }
  }

  // 长按会话弹出操作菜单
  void _showSessionMenu(ChatSessionRes session) {
    final palette = AppPalette.of(context);
    final label = session.isTop == 1 ? '取消置顶' : '置顶该聊天';
    showModalBottomSheet(
      context: context,
      backgroundColor: palette.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16.r)),
      ),
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(height: 8.h),
            Semantics(
              button: true,
              label: label,
              child: InkWell(
                onTap: () {
                  Navigator.pop(context);
                  _toggleTop(session);
                },
                child: Container(
                  width: double.infinity,
                  height: 56.h,
                  alignment: Alignment.center,
                  child: Text(
                    label,
                    style: TextStyle(fontSize: 16.sp, color: palette.textPrimary),
                  ),
                ),
              ),
            ),
            SizedBox(height: 8.h),
          ],
        ),
      ),
    );
  }

  Widget _buildSessionItem(ChatSessionRes session, AppPalette palette) {
    return InkClick(
      backgroundColor: palette.surface,
      onTap: () {
        Navigator.pushNamed(
          context,
          RoutePath.chatMessage,
          arguments: {
            'contactId': session.contactId,
            'contactType': session.contactType,
            'sessionId': session.sessionId,
          },
        );
      },
      onLongPress: () => _showSessionMenu(session),
      child: Padding(
        padding: EdgeInsets.fromLTRB(16.w, 12.h, 16.w, 12.h),
        child: Row(
          spacing: 12.w,
          children: [
            Obx(
              () => UnreadCountBadge(
                count: _messageStore.unreadCount[session.sessionId] ?? 0,
                disturb: session.disturb == DisturbStatusEnum.open,
                child: ContactAvatar(contactId: session.contactId, size: 48),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                spacing: 4.h,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          session.contactName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: palette.textPrimary,
                            fontSize: 15.sp,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      SizedBox(width: 8.w),
                      Text(
                        formatSessionTime(session.lastReceiveTime),
                        style: TextStyle(
                          color: palette.textSecondary,
                          fontSize: 12.sp,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                  Text(
                    session.lastMessage ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: palette.textSecondary,
                      fontSize: 13.sp,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // 顶部搜索框（胶囊，与内容面同色）
  Widget _buildSearchBar(AppPalette palette) {
    return Padding(
      padding: EdgeInsets.fromLTRB(16.w, 8.h, 16.w, 8.h),
      child: Container(
        height: 40.h,
        decoration: BoxDecoration(
          color: palette.inputBg,
          borderRadius: BorderRadius.circular(20.w),
        ),
        child: TextField(
          controller: _searchController,
          onChanged: (value) {
            setState(() => _keyword = value);
          },
          textInputAction: TextInputAction.search,
          style: TextStyle(color: palette.textPrimary, fontSize: 14.sp),
          decoration: InputDecoration(
            isDense: true,
            border: InputBorder.none,
            filled: false,
            hintText: '搜索',
            hintStyle: TextStyle(color: palette.textHint, fontSize: 14.sp),
            prefixIcon: Icon(MyIcon.search, size: 18.w, color: palette.textHint),
            prefixIconConstraints: BoxConstraints(minWidth: 40.w, minHeight: 40.h),
            suffixIcon: _keyword.isEmpty
                ? null
                : InkWell(
                    onTap: () {
                      _searchController.clear();
                      setState(() => _keyword = '');
                    },
                    child: Icon(Icons.cancel, size: 18.w, color: palette.textHint),
                  ),
            contentPadding: EdgeInsets.symmetric(horizontal: 4.w, vertical: 10.h),
          ),
        ),
      ),
    );
  }

  // 构建会话列表：置顶区置顶在前，其余随后；同一列表保证滚动与复用简单
  Widget _buildSessionList(List<ChatSessionRes> sessions, AppPalette palette) {
    return ListView.builder(
      itemCount: sessions.length,
      itemBuilder: (context, index) {
        final session = sessions[index];
        final showPinnedHeader = index == 0 && session.isTop == 1;
        return Column(
          children: [
            if (showPinnedHeader)
              Container(
                width: double.infinity,
                color: palette.pinnedRow,
                padding: EdgeInsets.fromLTRB(16.w, 10.h, 16.w, 4.h),
                child: Text(
                  '置顶',
                  style: TextStyle(
                    color: palette.textSecondary,
                    fontSize: 12.sp,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            _buildSessionItem(session, palette),
            if (index < sessions.length - 1)
              Divider(
                height: 1,
                thickness: 0.5,
                indent: 76.w,
                color: palette.divider,
              ),
          ],
        );
      },
    );
  }

  // 需要保活
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final palette = AppPalette.of(context);
    return Scaffold(
      backgroundColor: palette.surface,
      body: Column(
        children: [
          PageHeader(
            title: '消息',
            large: true,
            showBorder: false,
          ),
          Obx(
            () => _chatSessionStore.sessionList.isEmpty
                ? const SizedBox.shrink()
                : _buildSearchBar(palette),
          ),
          Expanded(
            child: Obx(() {
              if (_chatSessionStore.sessionList.isEmpty) {
                // 首次同步完成前显示加载态，避免闪一下"没有聊天"
                if (_chatSessionStore.loading.value) {
                  return const Center(child: CircularProgressIndicator());
                }
                return ChatBlank(
                  msg: '还没有聊天\n添加朋友，开始第一条对话吧',
                  actionText: '添加朋友',
                  onAction: () {
                    Navigator.pushNamed(context, RoutePath.addFriend);
                  },
                );
              }
              final sessions = _filteredSessions();
              if (sessions.isEmpty) {
                return Center(
                  child: Text(
                    '没有找到相关聊天',
                    style: TextStyle(
                      fontSize: 14.sp,
                      color: palette.textSecondary,
                    ),
                  ),
                );
              }
              return _buildSessionList(sessions, palette);
            }),
          ),
        ],
      ),
    );
  }
}
