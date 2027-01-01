import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:zchat/api/request.dart';
import 'package:zchat/common/constants.dart';
import 'package:zchat/common/websocket.dart';
import 'package:zchat/model/chat.dart';
import 'package:zchat/model/contact.dart';
import 'package:zchat/stores/contact.dart';
import 'package:zchat/stores/session.dart';
import 'package:zchat/stores/token.dart';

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
    store.sessionList.add(ChatSessionRes(
      sessionId: 'kept',
      contactId: 'U2',
      contactType: 0,
      originName: 'n',
      lastMessage: '',
      lastReceiveTime: 1,
    ));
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
    store.sessionList.add(ChatSessionRes(
      sessionId: 'kept',
      contactId: 'U2',
      contactType: 0,
      originName: 'n',
      lastMessage: '',
      lastReceiveTime: 1,
    ));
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
    store.sessionList.add(ChatSessionRes(
      sessionId: 's1',
      contactId: 'U2',
      contactType: 0,
      originName: 'n',
      lastMessage: 'old',
      lastReceiveTime: 100,
    ));
    final future = store.getSessionList();
    while (!requested) {
      await Future<void>.delayed(Duration.zero);
    }
    store.updateLastMessage('s1', 'fresh', 200);
    store.addSession(ChatSessionRes(
      sessionId: 's3',
      contactId: 'U3',
      contactType: 0,
      originName: 'n3',
      lastMessage: 'new session',
      lastReceiveTime: 150,
    ));
    response.complete(_ok([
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
    ]));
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
    response.complete(_ok([
      {
        'sessionId': 's1',
        'contactId': 'U2',
        'contactType': 0,
        'originName': 'n',
        'lastMessage': 'server-old',
        'lastReceiveTime': 200,
      },
    ]));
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
    store.userList.add(UserContactRes(
      userId: 'U1',
      contactId: 'U2',
      contactType: 0,
      status: 1,
      createTime: 1,
      updateTime: 1,
      originName: 'old',
    ));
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
    response.complete(_ok([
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
    ]));
    await future;

    expect(store.userList.map((c) => c.contactId), ['U2', 'U3']);
    final u2 = store.userList.first;
    expect(u2.remark, 'local');
    expect(u2.originName, 'old');
    request.dio.httpClientAdapter = originalAdapter;
    await tokenManager.removeToken();
    Get.reset();
  });
}
