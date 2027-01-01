import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:zchat/api/request.dart';
import 'package:zchat/common/constants.dart';
import 'package:zchat/common/event_bus.dart';
import 'package:zchat/common/websocket.dart';
import 'package:zchat/model/chat.dart';
import 'package:zchat/model/contact.dart';
import 'package:zchat/stores/contact.dart';
import 'package:zchat/stores/message.dart';
import 'package:zchat/stores/session.dart';
import 'package:zchat/stores/token.dart';
import 'package:zchat/stores/user.dart';

class _StubAdapter implements HttpClientAdapter {
  Future<ResponseBody> Function(RequestOptions options)? handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return handler!(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _ok(Object? data) {
  return ResponseBody.fromString(
    jsonEncode({'code': 200, 'msg': 'ok', 'data': data}),
    200,
    headers: {
      Headers.contentTypeHeader: ['application/json; charset=utf-8'],
    },
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('切号后迟到的会话列表响应不会覆盖本地列表', () async {
    final adapter = _StubAdapter();
    final originalAdapter = request.dio.httpClientAdapter;
    request.dio.httpClientAdapter = adapter;
    final response = Completer<ResponseBody>();
    var requested = false;
    adapter.handler = (options) {
      if (options.path == Api.getChatSessionList) {
        requested = true;
        return response.future;
      }
      return Future.value(_ok(null));
    };
    await tokenManager.setToken('old-token');
    final store = Get.put(ChatSessionStore());
    store.sessionList.add(
      ChatSessionRes(
        sessionId: 'kept',
        contactId: 'U2',
        contactType: 0,
        originName: 'n',
        lastMessage: '',
        lastReceiveTime: 1,
      ),
    );
    final future = store.getSessionList(expectedToken: 'old-token');
    while (!requested) {
      await Future<void>.delayed(Duration.zero);
    }
    await tokenManager.setToken('new-token');
    response.complete(_ok([]));
    await future;

    expect(store.sessionList.map((s) => s.sessionId), ['kept']);
    request.dio.httpClientAdapter = originalAdapter;
    await tokenManager.removeToken();
    Get.reset();
  });

  test('页面直接刷新未传 expectedToken 时也同样丢弃切号前的响应', () async {
    final adapter = _StubAdapter();
    final originalAdapter = request.dio.httpClientAdapter;
    request.dio.httpClientAdapter = adapter;
    final response = Completer<ResponseBody>();
    var requested = false;
    adapter.handler = (options) {
      if (options.path == Api.getChatSessionList) {
        requested = true;
        return response.future;
      }
      return Future.value(_ok(null));
    };
    await tokenManager.setToken('old-token');
    final store = Get.put(ChatSessionStore());
    store.sessionList.add(
      ChatSessionRes(
        sessionId: 'kept',
        contactId: 'U2',
        contactType: 0,
        originName: 'n',
        lastMessage: '',
        lastReceiveTime: 1,
      ),
    );
    final future = store.getSessionList();
    while (!requested) {
      await Future<void>.delayed(Duration.zero);
    }
    await tokenManager.setToken('new-token');
    response.complete(_ok([]));
    await future;

    expect(store.sessionList.map((s) => s.sessionId), ['kept']);
    request.dio.httpClientAdapter = originalAdapter;
    await tokenManager.removeToken();
    Get.reset();
  });

  test('切号后 syncAppData 会启动新账号自己的同步', () async {
    final adapter = _StubAdapter();
    final originalAdapter = request.dio.httpClientAdapter;
    request.dio.httpClientAdapter = adapter;
    final first = Completer<ResponseBody>();
    final second = Completer<ResponseBody>();
    var calls = 0;
    adapter.handler = (options) {
      if (options.path == Api.getChatSessionList) {
        calls++;
        return calls == 1 ? first.future : second.future;
      }
      return Future.value(_ok(null));
    };
    await tokenManager.setToken('account-a');
    Get.put(ChatSessionStore());
    final firstFuture = syncAppData();
    while (calls < 1) {
      await Future<void>.delayed(Duration.zero);
    }
    await tokenManager.setToken('account-b');
    final secondFuture = syncAppData();
    while (calls < 2) {
      await Future<void>.delayed(Duration.zero);
    }
    expect(identical(firstFuture, secondFuture), isFalse);
    second.complete(_ok([]));
    first.complete(_ok([]));
    await Future.wait([firstFuture, secondFuture]);

    expect(calls, 2);
    request.dio.httpClientAdapter = originalAdapter;
    await tokenManager.removeToken();
    Get.reset();
  });

  test('会话列表响应返回前本地新消息和新会话不会被旧快照覆盖', () async {
    final adapter = _StubAdapter();
    final originalAdapter = request.dio.httpClientAdapter;
    request.dio.httpClientAdapter = adapter;
    final response = Completer<ResponseBody>();
    var requested = false;
    adapter.handler = (options) {
      if (options.path == Api.getChatSessionList) {
        requested = true;
        return response.future;
      }
      return Future.value(_ok(null));
    };
    await tokenManager.setToken('sync-token');
    final store = Get.put(ChatSessionStore());
    store.sessionList.add(
      ChatSessionRes(
        sessionId: 's1',
        contactId: 'U2',
        contactType: 0,
        originName: 'n',
        lastMessage: 'old',
        lastReceiveTime: 100,
      ),
    );
    final future = store.getSessionList();
    while (!requested) {
      await Future<void>.delayed(Duration.zero);
    }
    store.updateLastMessage('s1', 'fresh', 200);
    store.addSession(
      ChatSessionRes(
        sessionId: 's3',
        contactId: 'U3',
        contactType: 0,
        originName: 'n3',
        lastMessage: 'new session',
        lastReceiveTime: 150,
      ),
    );
    response.complete(
      _ok([
        {
          'sessionId': 's1',
          'contactId': 'U2',
          'contactType': 0,
          'originName': 'n',
          'lastMessage': 'stale',
          'lastReceiveTime': 100,
        },
        {
          'sessionId': 's2',
          'contactId': 'U4',
          'contactType': 0,
          'originName': 'n2',
          'lastMessage': 'server',
          'lastReceiveTime': 120,
        },
      ]),
    );
    await future;

    expect(store.sessionList.map((s) => s.sessionId), ['s1', 's3', 's2']);
    final s1 = store.sessionList.firstWhere((s) => s.sessionId == 's1');
    expect(s1.lastMessage, 'fresh');
    expect(s1.lastReceiveTime, 200);
    expect(store.sessionList.any((s) => s.sessionId == 's3'), isTrue);
    expect(store.sessionList.any((s) => s.sessionId == 's2'), isTrue);
    request.dio.httpClientAdapter = originalAdapter;
    await tokenManager.removeToken();
    Get.reset();
  });

  test('会话列表为空时先到的 WS 消息预览会在列表响应中保留', () async {
    final adapter = _StubAdapter();
    final originalAdapter = request.dio.httpClientAdapter;
    request.dio.httpClientAdapter = adapter;
    final response = Completer<ResponseBody>();
    var requested = false;
    adapter.handler = (options) {
      if (options.path == Api.getChatSessionList) {
        requested = true;
        return response.future;
      }
      return Future.value(_ok(null));
    };
    await tokenManager.setToken('pending-token');
    final store = Get.put(ChatSessionStore());
    final future = store.getSessionList();
    while (!requested) {
      await Future<void>.delayed(Duration.zero);
    }
    store.updateLastMessage('s1', 'ws-new', 300);
    response.complete(
      _ok([
        {
          'sessionId': 's1',
          'contactId': 'U2',
          'contactType': 0,
          'originName': 'n',
          'lastMessage': 'server-old',
          'lastReceiveTime': 200,
        },
      ]),
    );
    await future;

    final s1 = store.sessionList.single;
    expect(s1.lastMessage, 'ws-new');
    expect(s1.lastReceiveTime, 300);
    request.dio.httpClientAdapter = originalAdapter;
    await tokenManager.removeToken();
    Get.reset();
  });

  test('联系人列表响应返回前本地新增联系人不被旧快照覆盖', () async {
    final adapter = _StubAdapter();
    final originalAdapter = request.dio.httpClientAdapter;
    request.dio.httpClientAdapter = adapter;
    final response = Completer<ResponseBody>();
    var requested = false;
    adapter.handler = (options) {
      if (options.path == Api.getContactList) {
        requested = true;
        return response.future;
      }
      return Future.value(_ok(null));
    };
    await tokenManager.setToken('contact-token');
    final store = Get.put(UserContactController());
    store.userList.add(
      UserContactRes(
        userId: 'U1',
        contactId: 'U2',
        contactType: 0,
        status: 1,
        createTime: 1,
        updateTime: 1,
        originName: 'old',
      ),
    );
    final future = store.getUserContactList();
    while (!requested) {
      await Future<void>.delayed(Duration.zero);
    }
    store.updateContact('U2', remark: 'local');
    store.addContact(
      0,
      UserContactRes(
        userId: 'U1',
        contactId: 'U3',
        contactType: 0,
        status: 1,
        createTime: 1,
        updateTime: 1,
        originName: 'new',
      ),
    );
    response.complete(
      _ok([
        {
          'userId': 'U1',
          'contactId': 'U2',
          'contactType': 0,
          'status': 1,
          'remark': null,
          'groupNickname': null,
          'disturb': 0,
          'permission': 0,
          'createTime': 1,
          'updateTime': 1,
          'originName': 'server',
        },
      ]),
    );
    await future;

    expect(store.userList.map((c) => c.contactId), ['U2', 'U3']);
    final u2 = store.userList.first;
    expect(u2.remark, 'local');
    expect(u2.originName, 'old');
    request.dio.httpClientAdapter = originalAdapter;
    await tokenManager.removeToken();
    Get.reset();
  });

  test('未读同步在途时实时消息先缓冲，同步结果与推送不重复计数', () async {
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

    final adapter = _StubAdapter();
    final originalAdapter = request.dio.httpClientAdapter;
    request.dio.httpClientAdapter = adapter;
    final unreadResponse = Completer<ResponseBody>();
    var unreadRequested = false;
    adapter.handler = (options) {
      if (options.path == Api.unreadSync) {
        unreadRequested = true;
        return unreadResponse.future;
      }
      if (options.path == Api.getChatSessionList) {
        return Future.value(_ok([]));
      }
      return Future.value(_ok(null));
    };
    await tokenManager.setToken('t1');
    final sessionStore = Get.put(ChatSessionStore());
    final messageStore = Get.put(MessageController());
    sessionStore.addSession(
      ChatSessionRes(
        sessionId: 's1',
        contactId: 'U2',
        contactType: 0,
        originName: 'n',
        lastMessage: '',
        lastReceiveTime: 100,
      ),
    );
    removeActiveSession();

    final syncFuture = syncAppData();
    while (!unreadRequested) {
      await Future<void>.delayed(Duration.zero);
    }
    Get.put(UserController());
    Get.put(UserContactController());

    String chatMsg(int id) => jsonEncode({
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
    handleServerMsg(chatMsg(102));
    handleServerMsg(chatMsg(101));
    await Future<void>.delayed(Duration.zero);
    // 同步响应还没落地，实时帧不能先改未读/游标
    expect(messageStore.unreadCount['s1'] ?? 0, 0);
    expect(messageStore.seenMessageIds.containsKey('s1'), isFalse);

    unreadResponse.complete(
      _ok([
        {'sessionId': 's1', 'unreadCount': 1, 'lastMessageId': 101},
        {
          'sessionId': UnreadType.contactApply,
          'unreadCount': 1,
          'lastMessageId': 50,
        },
      ]),
    );
    await syncFuture;
    // 101 已由同步统计，回放时不能重复加；乱序到达的 102 不在同步结果里，回放时正常加 1
    expect(messageStore.unreadCount['s1'], 2);
    expect(messageStore.seenMessageIds['s1'], 102);
    expect(messageStore.otherUnreadCount[UnreadType.contactApply], 1);

    // 同步结束、缓冲清空后才到的旧帧，水位已覆盖，不能重复加未读
    handleServerMsg(chatMsg(100));
    handleServerMsg(
      jsonEncode({
        'type': ServerMsgType.contactApply,
        'msg': {
          'applyId': 49,
          'applyUserId': 'U49',
          'receiveUserId': 'U1',
          'contactType': 0,
          'contactId': 'U49',
          'contactName': '旧申请',
          'groupName': null,
          'status': 0,
          'applyInfo': '申请添加好友',
          'applyRemark': null,
          'applyPermission': null,
          'handleRemark': null,
          'handlePermission': null,
          'applyTime': 1049,
          'handleTime': null,
        },
      }),
    );
    await Future<void>.delayed(Duration.zero);
    expect(messageStore.unreadCount['s1'], 2);
    expect(messageStore.otherUnreadCount[UnreadType.contactApply], 1);

    request.dio.httpClientAdapter = originalAdapter;
    await tokenManager.removeToken();
    await storage.remove('unreadCount');
    await storage.remove('otherUnreadCount');
    await storage.remove('seenMessageIds');
    await storage.remove('lastContactApplyId');
    removeActiveSession();
    Get.reset();
  });

  test('切号时旧未读同步不会清掉新账号的缓冲', () async {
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

    final adapter = _StubAdapter();
    final originalAdapter = request.dio.httpClientAdapter;
    request.dio.httpClientAdapter = adapter;
    final unreadA = Completer<ResponseBody>();
    final unreadB = Completer<ResponseBody>();
    var unreadCalls = 0;
    adapter.handler = (options) {
      if (options.path == Api.unreadSync) {
        unreadCalls++;
        return unreadCalls == 1 ? unreadA.future : unreadB.future;
      }
      if (options.path == Api.getChatSessionList) {
        return Future.value(_ok([]));
      }
      return Future.value(_ok(null));
    };
    await tokenManager.setToken('account-a');
    final sessionStore = Get.put(ChatSessionStore());
    final messageStore = Get.put(MessageController());
    sessionStore.addSession(
      ChatSessionRes(
        sessionId: 's1',
        contactId: 'U2',
        contactType: 0,
        originName: 'n',
        lastMessage: '',
        lastReceiveTime: 100,
      ),
    );
    removeActiveSession();

    final syncA = syncAppData();
    while (unreadCalls < 1) {
      await Future<void>.delayed(Duration.zero);
    }
    await tokenManager.setToken('account-b');
    final syncB = syncAppData();
    while (unreadCalls < 2) {
      await Future<void>.delayed(Duration.zero);
    }
    Get.put(UserController());
    Get.put(UserContactController());
    String chatMsg(int id) => jsonEncode({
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
    handleServerMsg(chatMsg(201));
    handleServerMsg(chatMsg(202));
    await Future<void>.delayed(Duration.zero);
    expect(messageStore.unreadCount['s1'] ?? 0, 0);
    expect(messageStore.seenMessageIds.containsKey('s1'), isFalse);

    // 旧账号未读同步结束，不能复位新账号正在使用的缓冲
    unreadA.complete(_ok([]));
    await syncA;
    handleServerMsg(chatMsg(203));
    await Future<void>.delayed(Duration.zero);
    expect(messageStore.unreadCount['s1'] ?? 0, 0);
    expect(messageStore.seenMessageIds.containsKey('s1'), isFalse);

    unreadB.complete(
      _ok([
        {'sessionId': 's1', 'unreadCount': 2, 'lastMessageId': 202},
      ]),
    );
    await syncB;
    // 同步覆盖 201/202，回放时去重；203 超出同步范围，正常计 1
    expect(messageStore.unreadCount['s1'], 3);
    expect(messageStore.seenMessageIds['s1'], 203);

    request.dio.httpClientAdapter = originalAdapter;
    await tokenManager.removeToken();
    await storage.remove('unreadCount');
    await storage.remove('otherUnreadCount');
    await storage.remove('seenMessageIds');
    await storage.remove('lastContactApplyId');
    removeActiveSession();
    Get.reset();
  });

  test('同步期间清未读后，回放只计入清未读之后到达的缓冲消息', () async {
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

    final adapter = _StubAdapter();
    final originalAdapter = request.dio.httpClientAdapter;
    request.dio.httpClientAdapter = adapter;
    final unreadResponse = Completer<ResponseBody>();
    var unreadRequested = false;
    adapter.handler = (options) {
      if (options.path == Api.unreadSync) {
        unreadRequested = true;
        return unreadResponse.future;
      }
      if (options.path == Api.getChatSessionList) {
        return Future.value(_ok([]));
      }
      return Future.value(_ok(null));
    };
    await tokenManager.setToken('t-read-epoch');
    final sessionStore = Get.put(ChatSessionStore());
    final messageStore = Get.put(MessageController());
    sessionStore.addSession(
      ChatSessionRes(
        sessionId: 's1',
        contactId: 'U2',
        contactType: 0,
        originName: 'n',
        lastMessage: '',
        lastReceiveTime: 100,
      ),
    );
    removeActiveSession();

    String chatMsg(int id) => jsonEncode({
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

    final syncFuture = syncAppData();
    while (!unreadRequested) {
      await Future<void>.delayed(Duration.zero);
    }
    Get.put(UserController());
    Get.put(UserContactController());
    // 109 在清未读前到达，110 在清未读后到达，两条都还在同步缓冲里
    handleServerMsg(chatMsg(109));
    await Future<void>.delayed(Duration.zero);
    messageStore.clearSessionUnreadCount('s1');
    handleServerMsg(chatMsg(110));
    await Future<void>.delayed(Duration.zero);

    unreadResponse.complete(
      _ok([
        {'sessionId': 's1', 'unreadCount': 5, 'lastMessageId': 110},
      ]),
    );
    await syncFuture;
    expect(messageStore.unreadCount['s1'], 1);
    expect(messageStore.seenMessageIds['s1'], 110);

    request.dio.httpClientAdapter = originalAdapter;
    await tokenManager.removeToken();
    await storage.remove('unreadCount');
    await storage.remove('otherUnreadCount');
    await storage.remove('seenMessageIds');
    await storage.remove('lastContactApplyId');
    removeActiveSession();
    Get.reset();
  });
}
