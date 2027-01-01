import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:zchat/common/event_bus.dart';
import 'package:zchat/common/websocket.dart';
import 'package:zchat/model/chat.dart';
import 'package:zchat/model/moments.dart';
import 'package:zchat/stores/contact.dart';
import 'package:zchat/stores/message.dart';
import 'package:zchat/stores/session.dart';
import 'package:zchat/stores/user.dart';

ChatMessageRes message({
  int messageType = 0,
  String? sendUserId = 'U1',
  String sessionId = 's1',
}) {
  return ChatMessageRes(
    messageId: 1,
    sessionId: sessionId,
    messageType: messageType,
    messageContent: 'hi',
    sendUserId: sendUserId,
    sendUserNickname: 'u1',
    sendTime: 1,
    contactId: 'U2',
    contactName: '',
    contactType: 0,
    fileId: null,
    fileName: null,
    fileType: null,
    fileSize: null,
    status: 1,
    data: null,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('聊天页只接收当前会话消息', () {
    expect(isMessageInSession(message(sessionId: 's1'), 's1'), isTrue);
    expect(isMessageInSession(message(sessionId: 's2'), 's1'), isFalse);
  });

  test('GetStorage 就绪后 MessageController 恢复持久化未读数', () async {
    Get.testMode = true;
    const pathChannel = MethodChannel('plugins.flutter.io/path_provider');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          pathChannel,
          (call) async =>
              Directory.systemTemp.createTempSync('zchat_test_').path,
        );
    await GetStorage.init();
    final storage = GetStorage();
    await storage.write('unreadCount', {'s1': 3});
    await storage.write('otherUnreadCount', {'contactApply': 2});
    Get.put(ChatSessionStore());
    final controller = Get.put(MessageController());

    expect(controller.unreadCount['s1'], 3);
    expect(controller.otherUnreadCount['contactApply'], 2);
    await storage.remove('unreadCount');
    await storage.remove('otherUnreadCount');
    Get.reset();
  });

  test('通话页只接收当前对端发来的 RTC 信令', () {
    // 4 是 RTC_SIGNAL 类型
    expect(
      isRtcSignalFromPeer(message(messageType: 4, sendUserId: 'U2'), 'U2'),
      isTrue,
    );
    expect(
      isRtcSignalFromPeer(message(messageType: 4, sendUserId: 'U3'), 'U2'),
      isFalse,
    );
    expect(
      isRtcSignalFromPeer(message(messageType: 0, sendUserId: 'U2'), 'U2'),
      isFalse,
    );
  });

  test('游标未读同步累加计数并推进会话和申请游标', () async {
    Get.testMode = true;
    const pathChannel = MethodChannel('plugins.flutter.io/path_provider');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          pathChannel,
          (call) async =>
              Directory.systemTemp.createTempSync('zchat_test_').path,
        );
    await GetStorage.init();
    final storage = GetStorage();
    await storage.remove('unreadCount');
    await storage.remove('otherUnreadCount');
    await storage.remove('seenMessageIds');
    await storage.remove('lastContactApplyId');
    Get.put(ChatSessionStore());
    final messageStore = Get.put(MessageController());
    messageStore.setSessionUnreadCount('s1', 2);

    messageStore.applyUnreadSync([
      {'sessionId': 's1', 'unreadCount': 2, 'lastMessageId': 123},
      {
        'sessionId': UnreadType.contactApply,
        'unreadCount': 1,
        'lastMessageId': 77,
      },
    ]);

    expect(messageStore.unreadCount['s1'], 4);
    expect(messageStore.otherUnreadCount[UnreadType.contactApply], 1);
    expect(messageStore.seenMessageIds['s1'], 123);
    expect(messageStore.lastContactApplyId, 77);
    await storage.remove('unreadCount');
    await storage.remove('otherUnreadCount');
    await storage.remove('seenMessageIds');
    await storage.remove('lastContactApplyId');
    Get.reset();
  });

  test('已读后的旧未读同步响应不会重新加回未读', () async {
    Get.testMode = true;
    const pathChannel = MethodChannel('plugins.flutter.io/path_provider');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          pathChannel,
          (call) async =>
              Directory.systemTemp.createTempSync('zchat_test_').path,
        );
    await GetStorage.init();
    final storage = GetStorage();
    await storage.remove('unreadCount');
    await storage.remove('otherUnreadCount');
    await storage.remove('seenMessageIds');
    await storage.remove('lastContactApplyId');
    Get.put(ChatSessionStore());
    final messageStore = Get.put(MessageController());
    messageStore.setSessionUnreadCount('s1', 2);
    final requestEpochs = messageStore.sessionReadEpochs;
    messageStore.clearSessionUnreadCount('s1');

    messageStore.applyUnreadSync([
      {'sessionId': 's1', 'unreadCount': 2, 'lastMessageId': 123},
    ], requestEpochs);

    expect(messageStore.unreadCount['s1'], 0);
    await storage.remove('unreadCount');
    await storage.remove('seenMessageIds');
    Get.reset();
  });

  test('会话列表刷新清理失效游标，游标最多保留1000个会话', () async {
    Get.testMode = true;
    const pathChannel = MethodChannel('plugins.flutter.io/path_provider');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          pathChannel,
          (call) async =>
              Directory.systemTemp.createTempSync('zchat_test_').path,
        );
    await GetStorage.init();
    final storage = GetStorage();
    await storage.remove('seenMessageIds');
    Get.put(ChatSessionStore());
    final messageStore = Get.put(MessageController());
    messageStore.noteSessionMessage('stale', 1);
    messageStore.noteSessionMessage('keep', 2);

    messageStore.retainSessionUnreadCounts(['keep']);
    expect(messageStore.seenMessageIds.containsKey('stale'), isFalse);
    for (var i = 0; i < 1100; i++) {
      messageStore.noteSessionMessage('s$i', i + 1);
    }
    expect(messageStore.seenMessageIds.length, 1000);
    await storage.remove('seenMessageIds');
    Get.reset();
  });

  test('删除会话和登出会让在途未读同步响应失效', () async {
    Get.testMode = true;
    const pathChannel = MethodChannel('plugins.flutter.io/path_provider');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          pathChannel,
          (call) async =>
              Directory.systemTemp.createTempSync('zchat_test_').path,
        );
    await GetStorage.init();
    final storage = GetStorage();
    await storage.remove('unreadCount');
    await storage.remove('otherUnreadCount');
    await storage.remove('seenMessageIds');
    await storage.remove('lastContactApplyId');
    Get.put(ChatSessionStore());
    final messageStore = Get.put(MessageController());
    messageStore.setSessionUnreadCount('s1', 2);
    final requestEpochs = messageStore.sessionReadEpochs;
    messageStore.retainSessionUnreadCounts([]);

    messageStore.applyUnreadSync([
      {'sessionId': 's1', 'unreadCount': 2, 'lastMessageId': 5},
    ], requestEpochs);
    expect(messageStore.unreadCount['s1'], isNull);

    final generation = messageStore.authGeneration;
    messageStore.resetForLogout();
    expect(messageStore.authGeneration, generation + 1);
    await storage.remove('unreadCount');
    await storage.remove('otherUnreadCount');
    await storage.remove('seenMessageIds');
    await storage.remove('lastContactApplyId');
    Get.reset();
  });

  test('撤回旧消息不更新会话预览', () {
    final older = message();
    final latest = message()..messageId = 2;
    expect(isLatestMessage(older, [latest, older]), isFalse);
    expect(isLatestMessage(latest, [latest, older]), isTrue);
    expect(isLatestMessage(older, []), isFalse);
  });

  test('WebSocket 撤回分发用原消息时间更新会话预览', () async {
    Get.testMode = true;
    // MessageController 会用 GetStorage 读取本地未读；测试环境没有 path_provider 平台通道
    const pathChannel = MethodChannel('plugins.flutter.io/path_provider');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          pathChannel,
          (call) async =>
              Directory.systemTemp.createTempSync('zchat_test_').path,
        );
    final sessionStore = Get.put(ChatSessionStore());
    Get.put(UserContactController());
    Get.put(UserController());
    Get.put(MessageController());
    sessionStore.addSession(
      ChatSessionRes(
        sessionId: 's1',
        contactId: 'U2',
        contactType: 0,
        originName: '张三',
        lastMessage: '',
        lastReceiveTime: 100,
      ),
    );
    setActiveSession('s1');
    handleServerMsg(
      jsonEncode({
        'type': ServerMsgType.recallMessage,
        'msg': {
          'messageId': 1,
          'sessionId': 's1',
          'messageType': 0,
          'messageContent': '',
          'sendUserId': 'U2',
          'sendUserNickname': '张三',
          'sendTime': 1700000000000,
          'contactId': 'U2',
          'contactName': '',
          'contactType': 0,
          'status': 2,
        },
      }),
    );
    await Future<void>.delayed(Duration.zero);

    expect(sessionStore.sessionList.single.lastReceiveTime, 1700000000000);
    removeActiveSession();
    Get.reset();
  });

  test('撤回通知不增加会话未读', () async {
    Get.testMode = true;
    const pathChannel = MethodChannel('plugins.flutter.io/path_provider');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          pathChannel,
          (call) async =>
              Directory.systemTemp.createTempSync('zchat_test_').path,
        );
    await GetStorage.init();
    final sessionStore = Get.put(ChatSessionStore());
    Get.put(UserContactController());
    Get.put(UserController());
    final messageStore = Get.put(MessageController());
    sessionStore.addSession(
      ChatSessionRes(
        sessionId: 's1',
        contactId: 'U2',
        contactType: 0,
        originName: '张三',
        lastMessage: '',
        lastReceiveTime: 100,
      ),
    );
    removeActiveSession();

    handleServerMsg(
      jsonEncode({
        'type': ServerMsgType.recallMessage,
        'msg': {
          'messageId': 1,
          'sessionId': 's1',
          'messageType': 0,
          'messageContent': '',
          'sendUserId': 'U2',
          'sendUserNickname': '张三',
          'sendTime': 1700000000000,
          'contactId': 'U2',
          'contactName': '',
          'contactType': 0,
          'status': 2,
        },
      }),
    );
    await Future<void>.delayed(Duration.zero);

    expect(messageStore.unreadCount['s1'] ?? 0, 0);
    Get.reset();
  });

  test('当前会话停在历史位置时新消息仍增加未读，回到底部后恢复不增加', () async {
    Get.testMode = true;
    const pathChannel = MethodChannel('plugins.flutter.io/path_provider');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          pathChannel,
          (call) async =>
              Directory.systemTemp.createTempSync('zchat_test_').path,
        );
    await GetStorage.init();
    final storage = GetStorage();
    await storage.remove('unreadCount');
    await storage.remove('otherUnreadCount');
    await storage.remove('seenMessageIds');
    final sessionStore = Get.put(ChatSessionStore());
    Get.put(UserContactController());
    Get.put(UserController());
    final messageStore = Get.put(MessageController());
    sessionStore.addSession(
      ChatSessionRes(
        sessionId: 's1',
        contactId: 'U2',
        contactType: 0,
        originName: '张三',
        lastMessage: '',
        lastReceiveTime: 100,
      ),
    );
    setActiveSession('s1', atLatest: false);
    handleServerMsg(
      jsonEncode({
        'type': ServerMsgType.chat,
        'msg': {
          'messageId': 5,
          'sessionId': 's1',
          'messageType': 0,
          'messageContent': 'new',
          'sendUserId': 'U2',
          'sendUserNickname': '张三',
          'sendTime': 1700000000000,
          'contactId': 'U2',
          'contactName': '',
          'contactType': 0,
          'status': 1,
        },
      }),
    );
    await Future<void>.delayed(Duration.zero);
    expect(messageStore.unreadCount['s1'], 1);

    setActiveSessionAtLatest(true);
    messageStore.clearSessionUnreadCount('s1');
    handleServerMsg(
      jsonEncode({
        'type': ServerMsgType.chat,
        'msg': {
          'messageId': 6,
          'sessionId': 's1',
          'messageType': 0,
          'messageContent': 'newer',
          'sendUserId': 'U2',
          'sendUserNickname': '张三',
          'sendTime': 1700000000001,
          'contactId': 'U2',
          'contactName': '',
          'contactType': 0,
          'status': 1,
        },
      }),
    );
    await Future<void>.delayed(Duration.zero);
    expect(messageStore.unreadCount['s1'], 0);
    removeActiveSession();
    await storage.remove('unreadCount');
    await storage.remove('otherUnreadCount');
    await storage.remove('seenMessageIds');
    Get.reset();
  });

  test('同一消息重复推送不会重复增加未读', () async {
    Get.testMode = true;
    const pathChannel = MethodChannel('plugins.flutter.io/path_provider');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          pathChannel,
          (call) async =>
              Directory.systemTemp.createTempSync('zchat_test_').path,
        );
    await GetStorage.init();
    final storage = GetStorage();
    await storage.remove('unreadCount');
    await storage.remove('otherUnreadCount');
    await storage.remove('seenMessageIds');
    final sessionStore = Get.put(ChatSessionStore());
    Get.put(UserContactController());
    Get.put(UserController());
    final messageStore = Get.put(MessageController());
    sessionStore.addSession(
      ChatSessionRes(
        sessionId: 's1',
        contactId: 'U2',
        contactType: 0,
        originName: '张三',
        lastMessage: '',
        lastReceiveTime: 100,
      ),
    );
    removeActiveSession();
    final payload = jsonEncode({
      'type': ServerMsgType.chat,
      'msg': {
        'messageId': 7,
        'sessionId': 's1',
        'messageType': 0,
        'messageContent': 'once',
        'sendUserId': 'U2',
        'sendUserNickname': '张三',
        'sendTime': 1700000000000,
        'contactId': 'U2',
        'contactName': '',
        'contactType': 0,
        'status': 1,
      },
    });
    handleServerMsg(payload);
    handleServerMsg(payload);
    await Future<void>.delayed(Duration.zero);

    expect(messageStore.unreadCount['s1'], 1);
    expect(messageStore.noteSessionMessage('s1', 7), isFalse);
    removeActiveSession();
    await storage.remove('unreadCount');
    await storage.remove('otherUnreadCount');
    await storage.remove('seenMessageIds');
    Get.reset();
  });

  test('乱序到达的不同消息都增加未读，只有重复 id 被丢弃', () async {
    Get.testMode = true;
    const pathChannel = MethodChannel('plugins.flutter.io/path_provider');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          pathChannel,
          (call) async =>
              Directory.systemTemp.createTempSync('zchat_test_').path,
        );
    await GetStorage.init();
    final storage = GetStorage();
    await storage.remove('unreadCount');
    await storage.remove('otherUnreadCount');
    await storage.remove('seenMessageIds');
    final sessionStore = Get.put(ChatSessionStore());
    Get.put(UserContactController());
    Get.put(UserController());
    final messageStore = Get.put(MessageController());
    sessionStore.addSession(
      ChatSessionRes(
        sessionId: 's1',
        contactId: 'U2',
        contactType: 0,
        originName: '张三',
        lastMessage: '',
        lastReceiveTime: 100,
      ),
    );
    removeActiveSession();
    String payload(int id) => jsonEncode({
      'type': ServerMsgType.chat,
      'msg': {
        'messageId': id,
        'sessionId': 's1',
        'messageType': 0,
        'messageContent': 'm$id',
        'sendUserId': 'U2',
        'sendUserNickname': '张三',
        'sendTime': 1700000000000 + id,
        'contactId': 'U2',
        'contactName': '',
        'contactType': 0,
        'status': 1,
      },
    });
    handleServerMsg(payload(106));
    handleServerMsg(payload(105));
    await Future<void>.delayed(Duration.zero);

    expect(messageStore.unreadCount['s1'], 2);
    expect(messageStore.seenMessageIds['s1'], 106);
    expect(messageStore.consumeLiveSessionMessage('s1', 105), isFalse);
    expect(messageStore.consumeLiveContactApply(10), isTrue);
    expect(messageStore.consumeLiveContactApply(10), isFalse);
    expect(messageStore.consumeLiveContactApply(9), isTrue);
    removeActiveSession();
    await storage.remove('unreadCount');
    await storage.remove('otherUnreadCount');
    await storage.remove('seenMessageIds');
    await storage.remove('lastContactApplyId');
    Get.reset();
  });

  test('乱序到达的旧消息不覆盖会话预览和排序时间', () {
    final store = ChatSessionStore();
    store.addSession(
      ChatSessionRes(
        sessionId: 's1',
        contactId: 'U2',
        contactType: 0,
        originName: '张三',
        lastMessage: '最新消息',
        lastReceiveTime: 200,
      ),
    );
    store.updateLastMessage('s1', '旧消息', 100);
    expect(store.sessionList.single.lastMessage, '最新消息');
    expect(store.sessionList.single.lastReceiveTime, 200);

    // 同时间的更新（例如最新一条消息撤回）仍允许覆盖预览
    store.updateLastMessage('s1', '已撤回一条消息', 200);
    expect(store.sessionList.single.lastMessage, '已撤回一条消息');
    expect(store.sessionList.single.lastReceiveTime, 200);
  });

  test('重试消息请求携带客户端幂等ID', () {
    final req = SendMsgReq(
      contactId: 'U2',
      contactType: 0,
      messageType: 0,
      messageContent: 'hi',
      clientMsgId: 'client-1',
    );
    expect(req.toJson()['clientMsgId'], 'client-1');
    final noId = SendMsgReq(
      contactId: 'U2',
      contactType: 0,
      messageType: 0,
      messageContent: 'hi',
    );
    expect(noId.toJson().containsKey('clientMsgId'), isFalse);
  });

  test('聊天页本地撤回回调沿用原消息时间更新会话预览', () {
    final store = ChatSessionStore();
    store.addSession(
      ChatSessionRes(
        sessionId: 's1',
        contactId: 'U2',
        contactType: 0,
        originName: '张三',
        lastMessage: '',
        lastReceiveTime: 100,
      ),
    );
    final recalled = message()
      ..messageId = 2
      ..sendTime = 1700000000000
      ..status = 2;

    store.updateLastMessageOnRecall([recalled], recalled);

    expect(store.sessionList.single.lastReceiveTime, 1700000000000);
  });

  test('本地占位消息不参与服务端游标与最新判定', () {
    ChatMessageRes pending(int id) => ChatMessageRes.localPending(
      messageId: id,
      sessionId: 's1',
      messageType: 0,
      messageContent: 'pending',
      sendUserId: 'U1',
      sendUserNickname: 'u1',
      contactId: 'U2',
      contactType: 0,
    );
    final newer = message()..messageId = 10;
    final older = message()..messageId = 9;
    final list = [pending(-1), newer, older];
    expect(lastServerMessageId(list), 9);
    expect(isLatestMessage(newer, list), isTrue);
    expect(isLatestMessage(older, list), isFalse);
  });

  test('合并消息时本地占位消息始终排在最新一侧', () {
    ChatMessageRes pending = ChatMessageRes.localPending(
      messageId: -1,
      sessionId: 's1',
      messageType: 0,
      messageContent: 'pending',
      sendUserId: 'U1',
      sendUserNickname: 'u1',
      contactId: 'U2',
      contactType: 0,
    );
    final real = message()..messageId = 10;
    final merged = mergeMessagesById([pending], [real]);
    expect(merged.first.messageId, -1);
    expect(merged.last.messageId, 10);
  });

  test('失败消息草稿按 clientMsgId 幂等增删', () {
    final one = upsertFailedDraft(null, {
      'clientMsgId': 'c1',
      'messageContent': 'hello',
      'messageType': 0,
    });
    final dup = upsertFailedDraft(one, {
      'clientMsgId': 'c1',
      'messageContent': 'hello',
      'messageType': 0,
    });
    expect(decodeFailedDrafts(dup).length, 1);
    final two = upsertFailedDraft(dup, {
      'clientMsgId': 'c2',
      'messageContent': 'world',
      'messageType': 0,
    });
    expect(decodeFailedDrafts(two).length, 2);
    final left = decodeFailedDrafts(removeFailedDraft(two, 'c1'));
    expect(left.single['clientMsgId'], 'c2');
    expect(removeFailedDraft(removeFailedDraft(two, 'c1'), 'c2'), isNull);
    expect(decodeFailedDrafts('not-json'), isEmpty);
  });

  test('sessionId 补齐后优先保留联系人 fallback 草稿', () {
    expect(
      chooseDraftAfterSessionResolved(existing: 'old', fallback: 'new'),
      'new',
    );
    expect(
      chooseDraftAfterSessionResolved(existing: 'old', fallback: null),
      'old',
    );
    expect(
      chooseDraftAfterSessionResolved(existing: null, fallback: ''),
      isNull,
    );
  });

  test('sessionId 为空时按联系人 key 读取 fallback 草稿和失败消息', () async {
    const pathChannel = MethodChannel('plugins.flutter.io/path_provider');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          pathChannel,
          (call) async =>
              Directory.systemTemp.createTempSync('zchat_test_').path,
        );
    await GetStorage.init();
    final storage = GetStorage();
    final key = chatDraftKey(sessionId: '', contactType: 0, contactId: 'U2');
    expect(key, 'chat_draft_contact_0_U2');
    await storage.write(key, 'fallback draft');
    await storage.write(
      '${key}_failed',
      jsonEncode([
        {
          'clientMsgId': 'c1',
          'messageType': 0,
          'messageContent': 'failed fallback',
        },
      ]),
    );
    expect(
      readChatDraft(storage, sessionId: '', contactType: 0, contactId: 'U2'),
      'fallback draft',
    );
    expect(
      decodeFailedDrafts(
        storage.read<String>('${key}_failed'),
      ).single['clientMsgId'],
      'c1',
    );
    await storage.remove(key);
    await storage.remove('${key}_failed');
  });

  test('退出登录清理所有聊天草稿 key', () async {
    const pathChannel = MethodChannel('plugins.flutter.io/path_provider');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          pathChannel,
          (call) async =>
              Directory.systemTemp.createTempSync('zchat_test_').path,
        );
    await GetStorage.init();
    final storage = GetStorage();
    await storage.write('chat_draft_s1', 'secret');
    await storage.write('chat_draft_s1_failed', '[]');
    await storage.write('unrelated_key', 'keep');

    await clearLocalSession();

    expect(storage.read('chat_draft_s1'), isNull);
    expect(storage.read('chat_draft_s1_failed'), isNull);
    expect(storage.read('unrelated_key'), 'keep');
    storage.remove('unrelated_key');
  });

  test('清空备注后会话名回退到原始名称', () {
    ChatSessionRes session({String? remark}) => ChatSessionRes(
      sessionId: 's1',
      contactId: 'U1',
      contactType: 0,
      remark: remark,
      originName: '张三',
      lastMessage: '',
      lastReceiveTime: 1,
    );
    expect(session(remark: '').contactName, '张三');
    expect(session(remark: null).contactName, '张三');
    expect(session(remark: '老张').contactName, '老张');
  });

  test('朋友圈视频封面地址', () {
    final media = MomentsMediaItem(
      mediaType: 2,
      fileId: 7,
      fileName: 'clip.mp4',
      sortOrder: 0,
    );
    expect(media.coverUrl, endsWith('/files/moments/7_cover.jpg'));
  });

  test('fromJson 读取服务端回带的 clientMsgId', () {
    final parsed = ChatMessageRes.fromJson({
      'messageId': 12,
      'sessionId': 's1',
      'messageType': 0,
      'messageContent': 'hi',
      'sendUserId': 'U1',
      'sendUserNickname': 'u1',
      'sendTime': 100,
      'contactId': 'U2',
      'contactName': '',
      'contactType': 0,
      'fileId': null,
      'fileName': null,
      'fileType': null,
      'fileSize': null,
      'status': 1,
      'data': null,
      'clientMsgId': 'c1',
    });
    expect(parsed.clientMsgId, 'c1');
    expect(
      ChatMessageRes.fromJson({
        'messageId': 13,
        'sessionId': 's1',
        'messageType': 0,
        'messageContent': 'hi',
        'sendUserId': 'U1',
        'sendUserNickname': 'u1',
        'sendTime': 100,
        'contactId': 'U2',
        'contactName': '',
        'contactType': 0,
        'fileId': null,
        'fileName': null,
        'fileType': null,
        'fileSize': null,
        'status': 1,
        'data': null,
      }).clientMsgId,
      isNull,
    );
  });

  test('加载更多失败条与加载中转圈互斥', () {
    expect(
      shouldShowLoadFailedFooter(
        loadFailed: false,
        isLoading: false,
        hasMessages: true,
      ),
      isFalse,
    );
    expect(
      shouldShowLoadFailedFooter(
        loadFailed: true,
        isLoading: false,
        hasMessages: true,
      ),
      isTrue,
    );
    expect(
      shouldShowLoadFailedFooter(
        loadFailed: true,
        isLoading: true,
        hasMessages: true,
      ),
      isFalse,
    );
    expect(
      shouldShowLoadFailedFooter(
        loadFailed: true,
        isLoading: false,
        hasMessages: false,
      ),
      isFalse,
    );
  });

  test('历史里已有同 clientMsgId 时去掉失败草稿与失败气泡', () {
    final server = message()
      ..messageId = 10
      ..clientMsgId = 'c1';
    final local =
        ChatMessageRes.localPending(
            messageId: -1,
            sessionId: 's1',
            messageType: 0,
            messageContent: 'hi',
            sendUserId: 'U1',
            sendUserNickname: 'u1',
            contactId: 'U2',
            contactType: 0,
          )
          ..clientMsgId = 'c1'
          ..localFailed = true;
    final list = [local, server];
    list.removeWhere(
      (m) =>
          m.localFailed &&
          m.clientMsgId != null &&
          m.clientMsgId == server.clientMsgId,
    );
    expect(list.map((m) => m.messageId).toList(), [10]);

    final raw = upsertFailedDraft(null, {
      'clientMsgId': 'c1',
      'messageContent': 'hi',
    });
    final raw2 = upsertFailedDraft(raw, {
      'clientMsgId': 'c2',
      'messageContent': 'yo',
    });
    final left = decodeFailedDrafts(removeFailedDrafts(raw2, {'c1'}));
    expect(left.single['clientMsgId'], 'c2');
    expect(removeFailedDrafts(raw, {'c1'}), isNull);
    expect(removeFailedDrafts(raw, {'other'}), raw);
  });

  test('重试成功时若服务端消息已在列表，更新已有行并移除本地占位', () {
    final server = message()
      ..messageId = 10
      ..messageContent = 'old';
    final local = ChatMessageRes.localPending(
      messageId: -1,
      sessionId: 's1',
      messageType: 0,
      messageContent: 'hi',
      sendUserId: 'U1',
      sendUserNickname: 'u1',
      contactId: 'U2',
      contactType: 0,
    )..clientMsgId = 'c1';
    final list = [local, server];
    final response = message()
      ..messageId = 10
      ..messageContent = 'hi'
      ..sendTime = 999;
    reconcileLocalWithServer(list, local, response);
    expect(list.length, 1);
    expect(list.single.messageId, 10);
    expect(list.single.sendTime, 999);
    expect(list.single.isLocalPending, isFalse);
  });

  test('重试成功时列表里没有服务端消息则就地替换本地占位', () {
    final local = ChatMessageRes.localPending(
      messageId: -1,
      sessionId: 's1',
      messageType: 0,
      messageContent: 'hi',
      sendUserId: 'U1',
      sendUserNickname: 'u1',
      contactId: 'U2',
      contactType: 0,
    )..clientMsgId = 'c1';
    final list = [local];
    final response = message()
      ..messageId = 20
      ..sendTime = 888;
    reconcileLocalWithServer(list, local, response);
    expect(list.length, 1);
    expect(identical(list.single, local), isTrue);
    expect(local.messageId, 20);
    expect(local.sendTime, 888);
    expect(local.localFailed, isFalse);
  });
}
