import 'package:get/get.dart';
import 'package:zchat/api/chat.dart';
import 'package:zchat/model/chat.dart';
import 'package:zchat/stores/message.dart';
import 'package:zchat/stores/token.dart';

// 聊天会话store
class ChatSessionStore extends GetxController {
  // 会话列表
  final sessionList = (<ChatSessionRes>[]).obs;
  // 是否正在加载会话列表（首屏同步完成前不显示"请开始聊天吧"空态）
  final loading = true.obs;
  // 最近一次加载是否失败（失败且列表为空时显示重试态，而不是"还没有聊天"）
  final loadFailed = false.obs;

  // 更新contactName
  void updateContactName(
    String contactName, {
    String? sessionId,
    String? contactId,
  }) {
    final index = sessionList.indexWhere(
      (s) => s.sessionId == sessionId || s.contactId == contactId,
    );
    if (index != -1) {
      sessionList[index] = sessionList[index].copyWith(originName: contactName);
    }
  }

  // 更新备注
  void updateRemark(String remark, {String? sessionId, String? contactId}) {
    final index = sessionList.indexWhere(
      (s) => s.sessionId == sessionId || s.contactId == contactId,
    );
    if (index != -1) {
      sessionList[index] = sessionList[index].copyWith(remark: remark);
    }
  }

  // 更新会话免打扰状态
  void updateDisturb(String contactId, int disturb) {
    final index = sessionList.indexWhere((s) => s.contactId == contactId);
    if (index != -1) {
      sessionList[index] = sessionList[index].copyWith(disturb: disturb);
    }
  }

  // 更新会话置顶状态
  void updateTop(String contactId, int isTop) {
    final index = sessionList.indexWhere((s) => s.contactId == contactId);
    if (index != -1) {
      sessionList[index] = sessionList[index].copyWith(isTop: isTop);
    }
    _sort();
  }

  // 更新会话的lastMessage和lastReceiveTime
  void updateLastMessage(
    String sessionId,
    String lastMessage,
    int lastReceiveTime,
  ) {
    final index = sessionList.indexWhere((s) => s.sessionId == sessionId);
    if (index != -1) {
      sessionList[index] = sessionList[index].copyWith(
        lastMessage: lastMessage,
        lastReceiveTime: lastReceiveTime,
      );
    }
    _sort();
  }

  // 撤回成功后仅当被撤回的是最新一条才更新会话预览，时间沿用原消息发送时间
  void updateLastMessageOnRecall(
    Iterable<ChatMessageRes> messages,
    ChatMessageRes message,
  ) {
    if (isLatestMessage(message, messages)) {
      updateLastMessage(message.sessionId, '已撤回一条消息', message.sendTime);
    }
  }

  // 置顶会话排最前，置顶/未置顶内部都按最后消息时间倒序(参考微信)
  void _sort() {
    sessionList.sort((a, b) {
      if (a.isTop != b.isTop) return b.isTop - a.isTop;
      return (b.lastReceiveTime ?? 0) - (a.lastReceiveTime ?? 0);
    });
  }

  // 获取会话列表
  Future<void> getSessionList({String? expectedToken}) async {
    final token = expectedToken ?? tokenManager.getToken();
    loading.value = true;
    loadFailed.value = false;
    try {
      final list = await getChatSessionListApi();
      if (tokenManager.getToken() != token) {
        return;
      }
      sessionList.value = list;
      if (Get.isRegistered<MessageController>()) {
        Get.find<MessageController>().retainSessionUnreadCounts(
          sessionList.map((session) => session.sessionId),
        );
      }
    } catch (_) {
      if (tokenManager.getToken() != token) {
        return;
      }
      loadFailed.value = true;
      rethrow;
    } finally {
      if (tokenManager.getToken() == token) {
        loading.value = false;
      }
    }
  }

  // 新增会话（按 sessionId 幂等：已存在则替换，避免重复行）
  void addSession(ChatSessionRes session) {
    final index = sessionList.indexWhere((s) => s.sessionId == session.sessionId);
    if (index != -1) {
      sessionList[index] = session;
    } else {
      sessionList.add(session);
    }
    _sort();
  }

  // 删除指定会话（同时清理该会话的未读计数，避免底部 tab 红点残留）
  void delSession(String contactId) {
    final removedSessionIds = sessionList
        .where((session) => session.contactId == contactId)
        .map((session) => session.sessionId)
        .toList();
    sessionList.removeWhere((session) => session.contactId == contactId);
    if (removedSessionIds.isNotEmpty && Get.isRegistered<MessageController>()) {
      final messageStore = Get.find<MessageController>();
      for (final sessionId in removedSessionIds) {
        messageStore.clearSessionUnreadCount(sessionId);
      }
    }
  }

  // 是否存在指定会话
  bool hasSession(String sessionId) {
    return sessionList.firstWhereOrNull(
          (session) => session.sessionId == sessionId,
        ) !=
        null;
  }
}
