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
  // 每次本地会话变更记录版本，避免在途整表响应覆盖新消息/新会话
  final Map<String, int> _sessionVersions = {};
  int _listRequestSeq = 0;
  // 会话列表尚未加载时先到的消息预览，等列表响应后合并
  final Map<String, _PendingLastMessage> _pendingLastMessages = {};

  void _touchSession(String sessionId) {
    _sessionVersions[sessionId] = (_sessionVersions[sessionId] ?? 0) + 1;
  }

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
      _touchSession(sessionList[index].sessionId);
    }
  }

  // 更新备注
  void updateRemark(String remark, {String? sessionId, String? contactId}) {
    final index = sessionList.indexWhere(
      (s) => s.sessionId == sessionId || s.contactId == contactId,
    );
    if (index != -1) {
      sessionList[index] = sessionList[index].copyWith(remark: remark);
      _touchSession(sessionList[index].sessionId);
    }
  }

  // 更新会话免打扰状态
  void updateDisturb(String contactId, int disturb) {
    final index = sessionList.indexWhere((s) => s.contactId == contactId);
    if (index != -1) {
      sessionList[index] = sessionList[index].copyWith(disturb: disturb);
      _touchSession(sessionList[index].sessionId);
    }
  }

  // 更新会话置顶状态
  void updateTop(String contactId, int isTop) {
    final index = sessionList.indexWhere((s) => s.contactId == contactId);
    if (index != -1) {
      sessionList[index] = sessionList[index].copyWith(isTop: isTop);
      _touchSession(sessionList[index].sessionId);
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
      final existing = sessionList[index];
      final existingTime = existing.lastReceiveTime;
      // 乱序到达的旧消息不能把会话预览和排序时间改回过去；同一时间的撤回等更新仍允许
      if (existingTime != null && lastReceiveTime < existingTime) {
        return;
      }
      sessionList[index] = existing.copyWith(
        lastMessage: lastMessage,
        lastReceiveTime: lastReceiveTime,
      );
      _touchSession(sessionId);
    } else {
      final pending = _pendingLastMessages[sessionId];
      if (pending != null && lastReceiveTime < pending.lastReceiveTime) {
        return;
      }
      _pendingLastMessages[sessionId] = _PendingLastMessage(
        lastMessage,
        lastReceiveTime,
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
    final requestSeq = ++_listRequestSeq;
    final versionsBefore = Map<String, int>.of(_sessionVersions);
    final token = expectedToken ?? tokenManager.getToken();
    loading.value = true;
    loadFailed.value = false;
    try {
      final list = await getChatSessionListApi();
      if (tokenManager.getToken() != token || requestSeq != _listRequestSeq) {
        return;
      }
      final currentById = {
        for (final session in sessionList) session.sessionId: session,
      };
      final merged = <ChatSessionRes>[];
      final seen = <String>{};
      for (final server in list) {
        seen.add(server.sessionId);
        final changed =
            (_sessionVersions[server.sessionId] ?? 0) !=
            (versionsBefore[server.sessionId] ?? 0);
        ChatSessionRes chosen = server;
        if (changed) {
          final local = currentById[server.sessionId];
          if (local == null) continue;
          chosen = local;
        } else {
          chosen = server;
        }
        final pending = _pendingLastMessages.remove(server.sessionId);
        if (pending != null &&
            pending.lastReceiveTime >= (chosen.lastReceiveTime ?? 0)) {
          chosen = chosen.copyWith(
            lastMessage: pending.lastMessage,
            lastReceiveTime: pending.lastReceiveTime,
          );
        }
        merged.add(chosen);
      }
      for (final local in sessionList) {
        if (seen.contains(local.sessionId)) continue;
        final changed =
            (_sessionVersions[local.sessionId] ?? 0) !=
            (versionsBefore[local.sessionId] ?? 0);
        if (changed) {
          var next = local;
          final pending = _pendingLastMessages.remove(local.sessionId);
          if (pending != null &&
              pending.lastReceiveTime >= (next.lastReceiveTime ?? 0)) {
            next = next.copyWith(
              lastMessage: pending.lastMessage,
              lastReceiveTime: pending.lastReceiveTime,
            );
          }
          merged.add(next);
        }
      }
      sessionList.value = merged;
      _sort();
      if (Get.isRegistered<MessageController>()) {
        Get.find<MessageController>().retainSessionUnreadCounts(
          sessionList.map((session) => session.sessionId),
        );
      }
    } catch (_) {
      if (tokenManager.getToken() != token || requestSeq != _listRequestSeq) {
        return;
      }
      loadFailed.value = true;
      rethrow;
    } finally {
      if (tokenManager.getToken() == token && requestSeq == _listRequestSeq) {
        loading.value = false;
      }
    }
  }

  // 新增会话（按 sessionId 幂等：已存在则替换，避免重复行）
  void addSession(ChatSessionRes session) {
    var next = session;
    final pending = _pendingLastMessages.remove(session.sessionId);
    if (pending != null &&
        pending.lastReceiveTime >= (next.lastReceiveTime ?? 0)) {
      next = next.copyWith(
        lastMessage: pending.lastMessage,
        lastReceiveTime: pending.lastReceiveTime,
      );
    }
    final index = sessionList.indexWhere(
      (s) => s.sessionId == session.sessionId,
    );
    if (index != -1) {
      sessionList[index] = next;
    } else {
      sessionList.add(next);
    }
    _touchSession(next.sessionId);
    _sort();
  }

  // 删除指定会话（同时清理该会话的未读计数，避免底部 tab 红点残留）
  void delSession(String contactId) {
    final removedSessionIds = sessionList
        .where((session) => session.contactId == contactId)
        .map((session) => session.sessionId)
        .toList();
    sessionList.removeWhere((session) => session.contactId == contactId);
    for (final sessionId in removedSessionIds) {
      _touchSession(sessionId);
    }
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

class _PendingLastMessage {
  const _PendingLastMessage(this.lastMessage, this.lastReceiveTime);

  final String lastMessage;
  final int lastReceiveTime;
}
