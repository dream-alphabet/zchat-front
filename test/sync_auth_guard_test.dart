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
}
