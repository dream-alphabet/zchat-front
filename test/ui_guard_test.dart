import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:zchat/api/request.dart';
import 'package:zchat/common/constants.dart';
import 'package:zchat/common/toast.dart';
import 'package:zchat/model/moments.dart';
import 'package:zchat/model/contact.dart';
import 'package:zchat/pages/contact/contact_select.dart';
import 'package:zchat/pages/contact/group_setting.dart';
import 'package:zchat/pages/discover/moments/publish.dart';
import 'package:zchat/routes/index.dart';
import 'package:zchat/stores/contact.dart';
import 'package:zchat/stores/session.dart';
import 'package:zchat/stores/user.dart';
import 'package:zchat/widgets/moments_post_card.dart';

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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('发布中按返回只提示不退出', (tester) async {
    Get.testMode = true;
    Get.put(UserContactController());
    final adapter = _StubAdapter();
    final original = request.dio.httpClientAdapter;
    request.dio.httpClientAdapter = adapter;
    final homeKey = GlobalKey();
    final publishResponse = Completer<ResponseBody>();
    adapter.handler = (options) {
      if (options.path == Api.publishMoments) return publishResponse.future;
      return Future.value(_ok());
    };
    addTearDown(() {
      request.dio.httpClientAdapter = original;
      if (!publishResponse.isCompleted) publishResponse.complete(_ok());
      Get.reset();
    });

    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(360, 640),
        builder: (context, child) => MaterialApp(
          navigatorKey: globalNavigatorKey,
          home: Scaffold(
            key: homeKey,
            body: Builder(
              builder: (ctx) => TextButton(
                onPressed: () => Navigator.push(
                  ctx,
                  MaterialPageRoute(builder: (_) => const MomentsPublishPage()),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    ToastUtils.init(homeKey.currentContext!);
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, 'guard test');
    await tester.pump();
    await tester.tap(find.text('发表'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byType(MomentsPublishPage), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.text('放弃这条动态？'), findsNothing);
    expect(find.byType(MomentsPublishPage), findsOneWidget);

    publishResponse.complete(_ok());
    await tester.pumpAndSettle();
    expect(find.byType(MomentsPublishPage), findsNothing);
    // 等两次 Toast 及其隐藏定时器跑完，避免测试结束时残留 Timer
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('评论弹层关闭后请求成功仍回写卡片', (tester) async {
    Get.testMode = true;
    Get.put(UserController());
    Get.put(UserContactController());
    final adapter = _StubAdapter();
    final original = request.dio.httpClientAdapter;
    request.dio.httpClientAdapter = adapter;
    final commentResponse = Completer<ResponseBody>();
    adapter.handler = (options) {
      if (options.path.endsWith('/comment')) return commentResponse.future;
      return Future.value(_ok());
    };
    addTearDown(() {
      request.dio.httpClientAdapter = original;
      if (!commentResponse.isCompleted) commentResponse.complete(_ok());
      Get.reset();
    });

    final post = MomentsPostItem(
      postId: 1,
      userId: 'U1',
      nickname: 'me',
      content: 'hello',
      visibleType: 0,
      createTime: '2026-12-31 16:00:00',
      liked: false,
      mediaList: [],
      likeList: [],
      commentList: [],
      commentCount: 0,
    );
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(360, 640),
        builder: (context, child) => MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: MomentsPostCard(post: post)),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('赞 · 评论'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('评论'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'new comment');
    await tester.tap(find.text('发送'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    // 请求未完成时关闭 bottom sheet
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);

    commentResponse.complete(_ok({
      'id': 9,
      'postId': 1,
      'userId': 'U1',
      'nickname': 'me',
      'content': 'new comment',
      'createTime': '2026-12-31 17:00:00',
    }));
    await tester.pumpAndSettle();
    expect(post.commentCount, 1);
    expect(post.commentList.single.content, 'new comment');
  });

  testWidgets('群名片发送失败后保留联系人选择页', (tester) async {
    Get.testMode = true;
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    const pathChannel = MethodChannel('plugins.flutter.io/path_provider');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      pathChannel,
      (call) async => Directory.systemTemp.createTempSync('zchat_test_').path,
    );
    Get.put(ChatSessionStore());
    final contactStore = Get.put(UserContactController());
    Get.put(UserController());
    contactStore.addContact(
      0,
      UserContactRes(
        userId: 'U2',
        contactId: 'U2',
        contactType: 0,
        status: 1,
        createTime: 1,
        updateTime: 1,
        originName: 'Alice',
      ),
    );
    final adapter = _StubAdapter();
    final original = request.dio.httpClientAdapter;
    request.dio.httpClientAdapter = adapter;
    final homeKey = GlobalKey();
    adapter.handler = (options) {
      if (options.path.contains('/group/settings/')) {
        return Future.value(_ok({
          'members': [],
          'group': {
            'groupId': 'G1',
            'groupName': 'testgroup',
            'groupOwnerId': 'U1',
            'groupNotice': '',
            'joinType': 1,
            'status': 0,
            'createTime': 1,
          },
        }));
      }
      if (options.path == '/chat/send') {
        return Future.value(ResponseBody.fromString(
          jsonEncode({'code': 500, 'msg': 'send failed', 'data': null}),
          500,
          headers: {
            Headers.contentTypeHeader: ['application/json; charset=utf-8'],
          },
        ));
      }
      return Future.value(_ok());
    };
    addTearDown(() {
      request.dio.httpClientAdapter = original;
      Get.reset();
    });

    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(360, 640),
        builder: (context, child) => MaterialApp(
          navigatorKey: globalNavigatorKey,
          home: Scaffold(
            key: homeKey,
            body: Builder(
              builder: (ctx) => TextButton(
                onPressed: () => Navigator.push(
                  ctx,
                  MaterialPageRoute(
                    settings: const RouteSettings(arguments: {'groupId': 'G1'}),
                    builder: (_) => const GroupSettingPage(),
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    ToastUtils.init(homeKey.currentContext!);
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.add).first);
    await tester.pumpAndSettle();
    expect(find.byType(ContactSelectPage), findsOneWidget);
    await tester.tap(find.text('Alice'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('发送'));
    await tester.pumpAndSettle();
    expect(find.byType(ContactSelectPage), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('群信息未加载完成时点击群二维码不会进入空二维码页', (tester) async {
    Get.testMode = true;
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    Get.put(ChatSessionStore());
    Get.put(UserContactController());
    Get.put(UserController());
    final adapter = _StubAdapter();
    final original = request.dio.httpClientAdapter;
    request.dio.httpClientAdapter = adapter;
    final settingsResponse = Completer<ResponseBody>();
    adapter.handler = (options) {
      if (options.path.contains('/group/settings/')) {
        return settingsResponse.future;
      }
      return Future.value(_ok());
    };
    final homeKey = GlobalKey();
    addTearDown(() {
      request.dio.httpClientAdapter = original;
      if (!settingsResponse.isCompleted) {
        settingsResponse.complete(_ok({
          'members': [],
          'group': {
            'groupId': 'G1',
            'groupName': 'testgroup',
            'groupOwnerId': 'U1',
            'groupNotice': '',
            'joinType': 1,
            'status': 0,
            'createTime': 1,
          },
        }));
      }
      Get.reset();
    });
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(360, 640),
        builder: (context, child) => MaterialApp(
          navigatorKey: globalNavigatorKey,
          home: Scaffold(
            key: homeKey,
            body: Builder(
              builder: (ctx) => TextButton(
                onPressed: () => Navigator.push(
                  ctx,
                  MaterialPageRoute(
                    settings: const RouteSettings(arguments: {'groupId': 'G1'}),
                    builder: (_) => const GroupSettingPage(),
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    ToastUtils.init(homeKey.currentContext!);
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('群二维码'));
    await tester.pumpAndSettle();
    expect(find.text('群信息尚未加载完成，请稍后重试'), findsOneWidget);
    expect(find.text('群二维码'), findsOneWidget);
    await tester.tap(find.text('知道了'));
    await tester.pumpAndSettle();
  });

  testWidgets('评论读屏的回复对象与界面当前联系人名一致', (tester) async {
    Get.testMode = true;
    Get.put(UserController());
    final contactStore = Get.put(UserContactController());
    contactStore.addContact(
      0,
      UserContactRes(
        userId: 'U2',
        contactId: 'U2',
        contactType: 0,
        status: 1,
        createTime: 1,
        updateTime: 1,
        originName: 'Alice',
      ),
    );
    contactStore.addContact(
      0,
      UserContactRes(
        userId: 'U3',
        contactId: 'U3',
        contactType: 0,
        status: 1,
        remark: '新备注',
        createTime: 1,
        updateTime: 1,
        originName: '旧昵称',
      ),
    );
    final post = MomentsPostItem(
      postId: 1,
      userId: 'U1',
      nickname: 'me',
      content: 'hello',
      visibleType: 0,
      createTime: '2026-12-31 16:00:00',
      liked: false,
      mediaList: [],
      likeList: [],
      commentList: [
        MomentsCommentItem(
          id: 1,
          postId: 1,
          userId: 'U2',
          nickname: 'Alice',
          parentId: null,
          replyToUserId: 'U3',
          replyToNickname: '旧昵称',
          content: '你好',
          createTime: '2026-12-31 17:00:00',
        ),
      ],
      commentCount: 1,
    );
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(360, 640),
        builder: (context, child) => MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: MomentsPostCard(post: post)),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(
      find.bySemanticsLabel('Alice 回复 新备注: 你好，点击回复'),
      findsOneWidget,
    );
    semantics.dispose();
  });

}
