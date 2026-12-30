import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:zchat/common/event_bus.dart';
import 'package:zchat/common/request_seq.dart';
import 'package:zchat/common/websocket.dart';
import 'package:zchat/model/chat.dart';
import 'package:zchat/model/contact.dart';
import 'package:zchat/model/moments.dart';
import 'package:zchat/stores/contact.dart';
import 'package:zchat/stores/session.dart';
import 'package:zchat/widgets/moments_background.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('刷新后旧的加载更多响应被 RequestSeq 丢弃', () {
    final seq = RequestSeq();
    final loadMoreSeq = seq.current;
    final refreshSeq = seq.next();
    expect(seq.isCurrent(loadMoreSeq), isFalse);
    expect(seq.isCurrent(refreshSeq), isTrue);
    seq.invalidate();
    expect(seq.isCurrent(refreshSeq), isFalse);
  });

  test('WebSocket 重连退避 3s 起步翻倍封顶 30s', () {
    expect(reconnectDelayMs(0), 3000);
    expect(reconnectDelayMs(1), 3000);
    expect(reconnectDelayMs(2), 6000);
    expect(reconnectDelayMs(3), 12000);
    expect(reconnectDelayMs(4), 24000);
    expect(reconnectDelayMs(5), 30000);
    expect(reconnectDelayMs(100), 30000);
  });

  test('消息列表合并按 messageId 去重并保持倒序', () {
    ChatMessageRes msg(int id, String content) => ChatMessageRes(
      messageId: id,
      sessionId: 's1',
      messageType: 0,
      messageContent: content,
      sendUserId: 'u1',
      sendUserNickname: 'n1',
      sendTime: id,
      contactId: 'c1',
      contactName: 'c1',
      contactType: 0,
      fileId: null,
      fileName: null,
      fileType: null,
      fileSize: null,
      status: 1,
      data: null,
    );
    final merged = mergeMessagesById(
      [msg(3, 'local'), msg(1, 'old')],
      [msg(2, 'http'), msg(3, 'http'), msg(4, 'new')],
    );
    expect(merged.map((m) => m.messageId).toList(), [4, 3, 2, 1]);
    expect(merged.firstWhere((m) => m.messageId == 3).messageContent, 'local');
  });

  test('保存文件名只取最后一段并兜底空值', () {
    expect(safeDownloadFileName('../../etc/passwd'), 'passwd');
    expect(safeDownloadFileName(r'C:\tmp\a.txt'), 'a.txt');
    expect(safeDownloadFileName('/'), 'file');
  });

  test('会话列表刷新后清理不存在会话的未读', () {
    expect(
      staleUnreadSessionIds(['s1', 's2', 's3'], ['s2', 's4']),
      ['s1', 's3'],
    );
    expect(staleUnreadSessionIds(['s1'], ['s1']), isEmpty);
  });

  test('通话重连决策覆盖手动挂断、重连中与重试上限', () {
    expect(decideCallRetry(isManualHangup: true, isRetrying: false, retryCount: 0),
        CallRetryAction.ignore);
    expect(decideCallRetry(isManualHangup: false, isRetrying: true, retryCount: 0),
        CallRetryAction.ignore);
    expect(decideCallRetry(isManualHangup: false, isRetrying: false, retryCount: 0),
        CallRetryAction.retry);
    expect(decideCallRetry(isManualHangup: false, isRetrying: false, retryCount: 2),
        CallRetryAction.endCall);
  });

  test('被叫接听后只应答已收到的 offer，不主动发 offer', () {
    expect(
      decideAcceptAction(
        isCaller: true,
        hasPendingOffer: true,
        hasPeerConnection: true,
      ),
      CallAcceptAction.waitForOffer,
    );
    expect(
      decideAcceptAction(
        isCaller: false,
        hasPendingOffer: false,
        hasPeerConnection: true,
      ),
      CallAcceptAction.waitForOffer,
    );
    expect(
      decideAcceptAction(
        isCaller: false,
        hasPendingOffer: true,
        hasPeerConnection: true,
      ),
      CallAcceptAction.sendAnswer,
    );
    expect(
      decideAcceptAction(
        isCaller: false,
        hasPendingOffer: true,
        hasPeerConnection: false,
      ),
      CallAcceptAction.waitForOffer,
    );
    expect(
      shouldAnswerOfferOnArrival(
        isCaller: false,
        isAgreeing: true,
        hasPeerConnection: true,
      ),
      isTrue,
    );
    expect(
      shouldAnswerOfferOnArrival(
        isCaller: false,
        isAgreeing: false,
        hasPeerConnection: true,
      ),
      isFalse,
    );
    expect(
      shouldAnswerOfferOnArrival(
        isCaller: true,
        isAgreeing: true,
        hasPeerConnection: true,
      ),
      isFalse,
    );
  });

  test('删除父评论时收集所有后代评论 id', () {
    MomentsCommentItem comment(int id, int? parentId) => MomentsCommentItem(
      id: id,
      postId: 1,
      userId: 'U1',
      nickname: 'n',
      parentId: parentId,
      content: 'c',
      createTime: '',
    );
    final comments = [
      comment(1, null),
      comment(2, 1),
      comment(3, 2),
      comment(4, null),
    ];
    expect(collectCommentSubtreeIds(comments, 1), {1, 2, 3});
    expect(collectCommentSubtreeIds(comments, 4), {4});
  });

  test('profileUpdate 推送通知事件总线并刷新头像缓存', () async {
    ServerMsgEvent? fired;
    final sub = eventBus.on<ServerMsgEvent>().listen((event) {
      if (event.type == ServerMsgType.profileUpdate) fired = event;
    });
    final bgVersion = MomentsBackgroundVersion.getNotifier('U9').value;

    handleServerMsg(jsonEncode({
      'type': ServerMsgType.profileUpdate,
      'msg': {'userId': 'U9'},
    }));
    await Future<void>.delayed(Duration.zero);

    expect(fired?.msg, 'U9');
    expect(MomentsBackgroundVersion.getNotifier('U9').value, bgVersion + 1);
    await sub.cancel();
  });

  test('朋友圈背景版本号按用户全局保持，重新进入页面不回到 0', () {
    final notifier = MomentsBackgroundVersion.getNotifier('U10');
    final before = notifier.value;
    MomentsBackgroundVersion.refresh('U10');
    expect(MomentsBackgroundVersion.getNotifier('U10').value, before + 1);
  });

  test('清空群昵称时本地 store 写入 null', () {
    Get.testMode = true;
    final contactStore = Get.put(UserContactController());
    contactStore.addContact(
      1,
      UserContactRes(
        userId: 'U1',
        contactId: 'G1',
        contactType: 1,
        status: 1,
        createTime: 1,
        updateTime: 1,
        originName: '群',
        groupNickname: '昵称',
      ),
    );

    contactStore.updateContact('G1', groupNickname: '  ');

    expect(
      contactStore.findUserContact('G1', 1)?.groupNickname,
      isNull,
    );
    Get.reset();
  });

  test('deleteContact 推送清理联系人/会话并通知事件总线', () async {
    Get.testMode = true;
    final contactStore = Get.put(UserContactController());
    final sessionStore = Get.put(ChatSessionStore());
    contactStore.addContact(
      0,
      UserContactRes(
        userId: 'U1',
        contactId: 'U2',
        contactType: 0,
        status: 1,
        createTime: 1,
        updateTime: 1,
        originName: '张三',
      ),
    );
    sessionStore.addSession(ChatSessionRes(
      sessionId: 's1',
      contactId: 'U2',
      contactType: 0,
      originName: '张三',
      lastMessage: '',
      lastReceiveTime: 1,
    ));
    ServerMsgEvent? fired;
    final sub = eventBus.on<ServerMsgEvent>().listen((event) {
      if (event.type == ServerMsgType.deleteContact) fired = event;
    });

    handleServerMsg(jsonEncode({
      'type': ServerMsgType.deleteContact,
      'msg': {'contactId': 'U2', 'contactType': 0},
    }));
    await Future<void>.delayed(Duration.zero);

    expect(contactStore.findUserContact('U2', 0), isNull);
    expect(sessionStore.sessionList, isEmpty);
    expect(fired?.type, ServerMsgType.deleteContact);
    await sub.cancel();
    Get.reset();
  });

  test('新增联系人与会话按 id 幂等，重复推送不会产生两条记录', () {
    Get.testMode = true;
    final contactStore = Get.put(UserContactController());
    final sessionStore = Get.put(ChatSessionStore());

    UserContactRes contact(String name) => UserContactRes(
      userId: 'U1',
      contactId: 'U2',
      contactType: 0,
      status: 1,
      createTime: 1,
      updateTime: 1,
      originName: name,
    );
    contactStore.addContact(0, contact('旧名'));
    contactStore.addContact(0, contact('新名'));
    expect(contactStore.userList, hasLength(1));
    expect(contactStore.userList.single.originName, '新名');

    ChatSessionRes session(String lastMessage) => ChatSessionRes(
      sessionId: 's1',
      contactId: 'U2',
      contactType: 0,
      originName: '新名',
      lastMessage: lastMessage,
      lastReceiveTime: 1,
    );
    sessionStore.addSession(session('a'));
    sessionStore.addSession(session('b'));
    expect(sessionStore.sessionList, hasLength(1));
    expect(sessionStore.sessionList.single.lastMessage, 'b');
    Get.reset();
  });

  test('WebSocket 重连间隔指数退避并封顶 30s', () {
    expect(reconnectDelayMs(1), 3000);
    expect(reconnectDelayMs(2), 6000);
    expect(reconnectDelayMs(3), 12000);
    expect(reconnectDelayMs(4), 24000);
    expect(reconnectDelayMs(5), 30000);
    expect(reconnectDelayMs(50), 30000);
    expect(reconnectDelayMs(0), 3000);
  });

  test('WebSocket 心跳回执与坏包不会打断消息监听', () {
    expect(() => handleServerMsg('heartbeat'), returnsNormally);
    expect(() => handleServerMsg('{not-json'), returnsNormally);
  });
}
