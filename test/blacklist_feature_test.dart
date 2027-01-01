import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:zchat/api/request.dart';
import 'package:zchat/common/constants.dart';
import 'package:zchat/common/event_bus.dart';
import 'package:zchat/common/websocket.dart';
import 'package:zchat/model/chat.dart';
import 'package:zchat/model/contact.dart';
import 'package:zchat/model/enums/contact.dart';
import 'package:zchat/pages/contact/contact_info.dart';
import 'package:zchat/pages/contact/blacklist.dart';
import 'package:zchat/pages/contact/friend_setting.dart';
import 'package:zchat/routes/index.dart'
    show globalScaffoldMessengerKey, routeObserver;
import 'package:zchat/stores/contact.dart';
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

Map<String, dynamic> _contactJson({required int status, String? remark}) => {
  'userId': 'U1',
  'contactId': 'U2',
  'contactType': 0,
  'status': status,
  'remark': remark,
  'groupNickname': null,
  'disturb': 0,
  'permission': 0,
  'createTime': 1,
  'updateTime': 1,
  'originName': '小明',
};

Widget _app(Widget home, {Map<String, WidgetBuilder>? routes}) {
  return ScreenUtilInit(
    designSize: const Size(360, 640),
    builder: (context, _) => MaterialApp(
      theme: buildLightTheme(),
      scaffoldMessengerKey: globalScaffoldMessengerKey,
      navigatorObservers: [routeObserver],
      routes: routes ?? const {},
      home: home,
    ),
  );
}

class _Host extends StatelessWidget {
  const _Host();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.pushNamed(
            context,
            RoutePath.friendSetting,
            arguments: {'contactId': 'U2'},
          ),
          child: const Text('打开设置'),
        ),
      ),
    );
  }
}

class _ContactInfoHost extends StatelessWidget {
  const _ContactInfoHost();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.pushNamed(
            context,
            RoutePath.contactInfo,
            arguments: {'contactId': 'U2'},
          ),
          child: const Text('打开资料'),
        ),
      ),
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('好友、拉黑、被拉黑都保留好友关系', () {
    expect(UserContactStatusEnum.isFriendLike(1), isTrue);
    expect(UserContactStatusEnum.isFriendLike(4), isTrue);
    expect(UserContactStatusEnum.isFriendLike(5), isTrue);
    expect(UserContactStatusEnum.isFriendLike(2), isFalse);
    expect(UserContactStatusEnum.isFriendLike(3), isFalse);
    expect(UserContactStatusEnum.isFriendLike(null), isFalse);
  });

  test('被拉黑中断通话提示已拉黑，普通挂断保持原提示', () {
    expect(callEndToastMessage({'messageId': 1, 'reason': 'blocked'}), '已拉黑');
    expect(callEndToastMessage({'messageId': 1, 'abnormal': true}), '对方已挂断');
    expect(callEndToastMessage(null), '对方已挂断');
  });

  test('联系人状态推送更新本地联系人并通知聊天页', () async {
    Get.testMode = true;
    final store = Get.put(UserContactController());
    store.userList.value = [
      UserContactRes.fromJson(_contactJson(status: 1)),
    ];
    ServerMsgEvent? fired;
    final sub = eventBus.on<ServerMsgEvent>().listen((event) {
      if (event.type == ServerMsgType.contactStatusUpdate) fired = event;
    });
    addTearDown(() async {
      await sub.cancel();
      Get.reset();
    });

    handleServerMsg(
      jsonEncode({
        'type': ServerMsgType.contactStatusUpdate,
        'msg': {'contactId': 'U2', 'status': 4},
      }),
    );
    await Future<void>.delayed(Duration.zero);

    expect(store.userList.first.status, 4);
    expect(fired?.msg, {'contactId': 'U2', 'status': 4});
  });

  testWidgets('黑名单可查看并解除拉黑', (tester) async {
    Get.testMode = true;
    Get.put(UserContactController());
    final adapter = _StubAdapter();
    final originalAdapter = request.dio.httpClientAdapter;
    request.dio.httpClientAdapter = adapter;
    addTearDown(() {
      request.dio.httpClientAdapter = originalAdapter;
      Get.reset();
    });
    var unblockCalls = 0;
    adapter.handler = (options) {
      if (options.path == Api.getBlacklist) {
        return Future.value(
          _ok([_contactJson(status: 4, remark: '小黑')]),
        );
      }
      if (options.path == Api.unblockContact) {
        unblockCalls++;
        return Future.value(_ok('success'));
      }
      return Future.value(_ok(null));
    };

    await tester.pumpWidget(_app(const BlacklistPage()));
    await tester.pumpAndSettle();

    expect(find.text('小黑'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, '解除'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: find.byType(AlertDialog), matching: find.text('解除')),
    );
    await tester.pumpAndSettle();

    expect(unblockCalls, 1);
    expect(find.text('黑名单为空'), findsOneWidget);
  });

  testWidgets('联系人资料页响应远端拉黑状态推送', (tester) async {
    Get.testMode = true;
    Get.put(UserController());
    final adapter = _StubAdapter();
    final originalAdapter = request.dio.httpClientAdapter;
    request.dio.httpClientAdapter = adapter;
    addTearDown(() {
      request.dio.httpClientAdapter = originalAdapter;
      Get.reset();
    });
    var contactStatus = 1;
    var canViewMoments = true;
    var infoCalls = 0;
    adapter.handler = (options) {
      if (options.path == Api.getContactInfo) {
        infoCalls++;
        return Future.value(
          _ok({
            'contactId': 'U2',
            'contactName': '小明',
            'contactStatus': contactStatus,
            'contactType': 0,
            'memberCount': null,
            'groupStatus': null,
            'sessionId': 's1',
            'disturb': 0,
            'permission': 0,
            'canViewMoments': canViewMoments,
            'gender': null,
            'personDesc': null,
          }),
        );
      }
      return Future.value(_ok(null));
    };

    await tester.pumpWidget(
      _app(
        const _ContactInfoHost(),
        routes: {RoutePath.contactInfo: (_) => const ContactInfoPage()},
      ),
    );
    await tester.tap(find.text('打开资料'));
    await tester.pumpAndSettle();
    expect(find.text('朋友圈'), findsOneWidget);

    contactStatus = 4;
    canViewMoments = false;
    handleServerMsg(
      jsonEncode({
        'type': ServerMsgType.contactStatusUpdate,
        'msg': {'contactId': 'U2', 'status': 4},
      }),
    );
    await tester.pumpAndSettle();
    expect(find.text('朋友圈'), findsNothing);

    contactStatus = 1;
    canViewMoments = true;
    handleServerMsg(
      jsonEncode({
        'type': ServerMsgType.contactStatusUpdate,
        'msg': {'contactId': 'U2', 'status': 1},
      }),
    );
    await tester.pumpAndSettle();
    expect(find.text('朋友圈'), findsOneWidget);
    expect(infoCalls, 3);
  });

  testWidgets('朋友设置可拉黑并解除拉黑', (tester) async {
    Get.testMode = true;
    final contactStore = Get.put(UserContactController());
    contactStore.userList.value = [
      UserContactRes.fromJson(_contactJson(status: 1)),
    ];
    final adapter = _StubAdapter();
    final originalAdapter = request.dio.httpClientAdapter;
    request.dio.httpClientAdapter = adapter;
    addTearDown(() {
      request.dio.httpClientAdapter = originalAdapter;
      Get.reset();
    });
    var blockCalls = 0;
    var unblockCalls = 0;
    adapter.handler = (options) {
      if (options.path == Api.getContactInfo) {
        return Future.value(
          _ok({
            'contactId': 'U2',
            'contactName': '小明',
            'contactStatus': contactStore.userList.first.status,
            'contactType': 0,
            'memberCount': null,
            'groupStatus': null,
            'sessionId': 's1',
            'disturb': 0,
            'permission': 0,
            'canViewMoments': true,
            'gender': null,
            'personDesc': null,
          }),
        );
      }
      if (options.path == Api.blockContact) {
        blockCalls++;
        return Future.value(_ok('success'));
      }
      if (options.path == Api.unblockContact) {
        unblockCalls++;
        return Future.value(_ok('success'));
      }
      return Future.value(_ok(null));
    };

    await tester.pumpWidget(
      _app(
        const _Host(),
        routes: {RoutePath.friendSetting: (_) => const FriendSettingPage()},
      ),
    );
    await tester.tap(find.text('打开设置'));
    await tester.pumpAndSettle();
    expect(find.text('加入黑名单'), findsOneWidget);

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: find.byType(AlertDialog), matching: find.text('拉黑')),
    );
    await tester.pumpAndSettle();

    expect(blockCalls, 1);
    expect(contactStore.userList.first.status, UserContactStatusEnum.blocked);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(unblockCalls, 1);
    expect(contactStore.userList.first.status, UserContactStatusEnum.friend);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);

    handleServerMsg(
      jsonEncode({
        'type': ServerMsgType.contactStatusUpdate,
        'msg': {'contactId': 'U2', 'status': 5},
      }),
    );
    await tester.pumpAndSettle();
    expect(contactStore.userList.first.status, UserContactStatusEnum.beBlocked);
    expect(find.text('对方已将你拉黑'), findsOneWidget);
  });
}
