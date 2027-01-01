import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:zchat/api/request.dart';
import 'package:zchat/common/constants.dart';
import 'package:zchat/common/event_bus.dart';
import 'package:zchat/common/websocket.dart';
import 'package:zchat/pages/contact/new_friend.dart';
import 'package:zchat/routes/index.dart'
    show globalScaffoldMessengerKey, routeObserver;
import 'package:zchat/stores/contact.dart';
import 'package:zchat/stores/message.dart';
import 'package:zchat/stores/session.dart';
import 'package:zchat/stores/user.dart';
import 'package:zchat/theme/app_theme.dart';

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

ResponseBody _ok([Object? data]) {
  return ResponseBody.fromString(
    jsonEncode({'code': 200, 'msg': 'ok', 'data': data}),
    200,
    headers: {
      Headers.contentTypeHeader: ['application/json; charset=utf-8'],
    },
  );
}

Map<String, dynamic> _applyJson(int id, String name) => {
  'applyId': id,
  'applyUserId': 'U$id',
  'receiveUserId': 'U1',
  'contactType': 0,
  'contactId': 'U$id',
  'contactName': name,
  'groupName': null,
  'status': 0,
  'applyInfo': '申请添加好友',
  'applyRemark': null,
  'applyPermission': null,
  'handleRemark': null,
  'handlePermission': null,
  'applyTime': 1000 + id,
  'handleTime': null,
};

void _mockPathProvider() {
  const pathChannel = MethodChannel('plugins.flutter.io/path_provider');
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
        pathChannel,
        (call) async => Directory.systemTemp.createTempSync('zchat_test_').path,
      );
}

Widget _app() => ScreenUtilInit(
  designSize: const Size(360, 640),
  builder: (context, _) => MaterialApp(
    theme: buildLightTheme(),
    scaffoldMessengerKey: globalScaffoldMessengerKey,
    navigatorObservers: [routeObserver],
    home: const NewFriendPage(),
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('新朋友页加载失败保留未读，重连成功后刷新列表并清未读', (tester) async {
    Get.testMode = true;
    _mockPathProvider();
    await tester.runAsync(() async {
      await GetStorage.init();
      await GetStorage().erase();
    });
    final adapter = _StubAdapter();
    final originalAdapter = request.dio.httpClientAdapter;
    request.dio.httpClientAdapter = adapter;
    var calls = 0;
    adapter.handler = (options) {
      if (options.path == Api.getContactApplyList) {
        calls++;
        if (calls == 1) {
          return Future.value(
            ResponseBody.fromString(
              jsonEncode({'code': 500, 'msg': 'server error'}),
              500,
              headers: {
                Headers.contentTypeHeader: ['application/json; charset=utf-8'],
              },
            ),
          );
        }
        return Future.value(
          _ok({
            'pages': 1,
            'total': 1,
            'list': [_applyJson(2, '新朋友')],
          }),
        );
      }
      return Future.value(_ok());
    };
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      request.dio.httpClientAdapter = originalAdapter;
      Get.reset();
    });
    Get.put(UserController());
    Get.put(UserContactController());
    Get.put(ChatSessionStore());
    final messageStore = Get.put(MessageController());
    messageStore.setUnreadCount(UnreadType.contactApply, 2);

    await tester.pumpWidget(_app());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('申请列表加载失败'), findsOneWidget);
    expect(find.text('重试'), findsOneWidget);
    expect(messageStore.otherUnreadCount[UnreadType.contactApply], 2);

    eventBus.fire(
      ServerMsgEvent<dynamic>(type: ServerMsgType.reconnected, msg: null),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('新朋友'), findsOneWidget);
    expect(messageStore.otherUnreadCount[UnreadType.contactApply], 0);
    expect(calls, 2);
  });

  testWidgets('旧的第一页响应不会覆盖重连后的新列表', (tester) async {
    Get.testMode = true;
    _mockPathProvider();
    await tester.runAsync(() async {
      await GetStorage.init();
      await GetStorage().erase();
    });
    final adapter = _StubAdapter();
    final originalAdapter = request.dio.httpClientAdapter;
    request.dio.httpClientAdapter = adapter;
    final first = Completer<ResponseBody>();
    final second = Completer<ResponseBody>();
    var calls = 0;
    adapter.handler = (options) {
      if (options.path == Api.getContactApplyList) {
        calls++;
        return calls == 1 ? first.future : second.future;
      }
      return Future.value(_ok());
    };
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      request.dio.httpClientAdapter = originalAdapter;
      Get.reset();
    });
    Get.put(UserController());
    Get.put(UserContactController());
    Get.put(ChatSessionStore());
    final messageStore = Get.put(MessageController());
    messageStore.setUnreadCount(UnreadType.contactApply, 2);

    await tester.pumpWidget(_app());
    await tester.pump();
    eventBus.fire(
      ServerMsgEvent<dynamic>(type: ServerMsgType.reconnected, msg: null),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(calls, 2);

    second.complete(
      _ok({
        'pages': 1,
        'total': 1,
        'list': [_applyJson(2, '新申请')],
      }),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('新申请'), findsOneWidget);
    expect(messageStore.otherUnreadCount[UnreadType.contactApply], 0);

    first.complete(
      _ok({
        'pages': 1,
        'total': 1,
        'list': [_applyJson(1, '旧申请')],
      }),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('新申请'), findsOneWidget);
    expect(find.text('旧申请'), findsNothing);
  });

  testWidgets('新朋友页被上层页面覆盖后新申请计未读，返回后清除', (tester) async {
    Get.testMode = true;
    _mockPathProvider();
    await tester.runAsync(() async {
      await GetStorage.init();
      await GetStorage().erase();
    });
    final adapter = _StubAdapter();
    final originalAdapter = request.dio.httpClientAdapter;
    request.dio.httpClientAdapter = adapter;
    adapter.handler = (options) {
      if (options.path == Api.getContactApplyList) {
        return Future.value(
          _ok({
            'pages': 1,
            'total': 1,
            'list': [_applyJson(1, '旧申请')],
          }),
        );
      }
      return Future.value(_ok());
    };
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      request.dio.httpClientAdapter = originalAdapter;
      removeActiveSession();
      Get.reset();
    });
    Get.put(UserController());
    Get.put(UserContactController());
    Get.put(ChatSessionStore());
    final messageStore = Get.put(MessageController());

    await tester.pumpWidget(_app());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('旧申请'), findsOneWidget);

    final navigator = Navigator.of(tester.element(find.byType(NewFriendPage)));
    unawaited(
      navigator.push(
        MaterialPageRoute(builder: (_) => const Scaffold(body: Text('验证申请页'))),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('验证申请页'), findsOneWidget);

    handleServerMsg(
      jsonEncode({
        'type': ServerMsgType.contactApply,
        'msg': _applyJson(2, '覆盖期间新申请'),
      }),
    );
    await tester.pump();
    expect(messageStore.otherUnreadCount[UnreadType.contactApply], 1);

    navigator.pop();
    await tester.pumpAndSettle();
    expect(find.text('覆盖期间新申请'), findsOneWidget);
    expect(messageStore.otherUnreadCount[UnreadType.contactApply], 0);
  });
}
