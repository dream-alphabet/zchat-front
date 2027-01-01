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
import 'package:zchat/model/user.dart';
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

ResponseBody _fail() {
  return ResponseBody.fromString(
    jsonEncode({'code': 500, 'msg': 'server error', 'data': null}),
    500,
    headers: {
      Headers.contentTypeHeader: ['application/json; charset=utf-8'],
    },
  );
}

void _putMomentsCardStores() {
  Get.testMode = true;
  final userController = Get.put(UserController());
  userController.userInfo.value = UserInfo(
    userId: 'U1',
    email: 'me@test.local',
    nickname: 'me',
    joinType: 1,
    gender: null,
    personDesc: null,
    createTime: 1,
    lastLoginTime: null,
    lastOffTime: null,
  );
  Get.put(UserContactController());
}

Map<String, dynamic> _commentJson(int id) => {
  'id': id,
  'postId': 1,
  'userId': 'U2',
  'nickname': 'Alice',
  'content': 'c$id',
  'createTime': '2026-12-31 17:00:00',
};

Widget _momentsCard(MomentsPostItem post) {
  return ScreenUtilInit(
    designSize: const Size(360, 640),
    builder: (context, child) => MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(child: MomentsPostCard(post: post)),
      ),
    ),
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
    var publishCalls = 0;
    adapter.handler = (options) {
      if (options.path == Api.publishMoments) {
        publishCalls++;
        return publishResponse.future;
      }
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
    // 发布中按钮已切换为忙碌态，请求只发出一次
    expect(find.text('发表'), findsNothing);
    expect(publishCalls, 1);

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

    commentResponse.complete(
      _ok({
        'id': 9,
        'postId': 1,
        'userId': 'U1',
        'nickname': 'me',
        'content': 'new comment',
        'createTime': '2026-12-31 17:00:00',
      }),
    );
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
          (call) async =>
              Directory.systemTemp.createTempSync('zchat_test_').path,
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
        return Future.value(
          _ok({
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
          }),
        );
      }
      if (options.path == '/chat/send') {
        return Future.value(
          ResponseBody.fromString(
            jsonEncode({'code': 500, 'msg': 'send failed', 'data': null}),
            500,
            headers: {
              Headers.contentTypeHeader: ['application/json; charset=utf-8'],
            },
          ),
        );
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
        settingsResponse.complete(
          _ok({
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
          }),
        );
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

    expect(find.bySemanticsLabel('Alice 回复 新备注: 你好，点击回复'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('删除评论重拉期间禁用加载更多，旧分页响应不会覆盖列表', (tester) async {
    Get.testMode = true;
    final userController = Get.put(UserController());
    userController.userInfo.value = UserInfo(
      userId: 'U1',
      email: 'me@test.local',
      nickname: 'me',
      joinType: 1,
      gender: null,
      personDesc: null,
      createTime: 1,
      lastLoginTime: null,
      lastOffTime: null,
    );
    Get.put(UserContactController());
    final adapter = _StubAdapter();
    final original = request.dio.httpClientAdapter;
    request.dio.httpClientAdapter = adapter;
    final reloadResponses = <Completer<ResponseBody>>[];
    var commentsCalls = 0;
    Map<String, dynamic> commentJson(int id) => {
      'id': id,
      'postId': 1,
      'userId': 'U2',
      'nickname': 'Alice',
      'content': 'c$id',
      'createTime': '2026-12-31 17:00:00',
    };
    adapter.handler = (options) {
      if (options.path.endsWith('/delete')) {
        return Future.value(_ok(1));
      }
      if (options.path.endsWith('/comments')) {
        commentsCalls++;
        final completer = Completer<ResponseBody>();
        reloadResponses.add(completer);
        return completer.future;
      }
      return Future.value(_ok());
    };
    addTearDown(() {
      request.dio.httpClientAdapter = original;
      for (final completer in reloadResponses) {
        if (!completer.isCompleted) {
          completer.complete(_ok({'pages': 1, 'total': 0, 'list': []}));
        }
      }
      Get.reset();
    });

    final comments = [
      for (var i = 1; i <= 50; i++)
        MomentsCommentItem(
          id: i,
          postId: 1,
          userId: 'U2',
          nickname: 'Alice',
          content: 'c$i',
          createTime: '2026-12-31 17:00:00',
        ),
    ];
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
      commentList: comments,
      commentCount: 52,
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
    await tester.tap(find.text('展开全部52条评论'));
    await tester.pump();
    final commentFinder = find.bySemanticsLabel(RegExp('c50'));
    await tester.ensureVisible(commentFinder);
    await tester.pump();
    await tester.longPress(commentFinder);
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    // 删除触发的重拉在途，此时“查看更多评论”必须禁用
    expect(commentsCalls, 1);
    expect(find.text('加载中...'), findsOneWidget);
    await tester.ensureVisible(find.text('加载中...'));
    await tester.pump();
    await tester.tap(find.text('加载中...'));
    await tester.pump();
    expect(commentsCalls, 1);

    // 重拉仍在途时再删 c49，评论数从 51 降到 50，本地 48 条少于总数，仍要重拉
    final secondCommentFinder = find.bySemanticsLabel(RegExp('c49'));
    await tester.ensureVisible(secondCommentFinder);
    await tester.pump();
    await tester.longPress(secondCommentFinder);
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(commentsCalls, 2);
    expect(post.commentCount, 50);
    expect(post.commentList.length, 48);
    expect(find.text('加载中...'), findsOneWidget);

    // 旧的第一次重拉响应里仍包含 c49，不能把已删除评论刷回来，也不能清掉新重拉的 loading
    reloadResponses[0].complete(
      _ok({
        'pages': 2,
        'total': 51,
        'list': [for (var i = 1; i <= 49; i++) commentJson(i), commentJson(51)],
      }),
    );
    await tester.pumpAndSettle();
    expect(commentsCalls, 2);
    expect(post.commentList.any((c) => c.id == 49 || c.id == 50), isFalse);
    expect(post.commentList.length, 48);
    expect(post.commentCount, 50);
    expect(find.text('加载中...'), findsOneWidget);

    // 第二次重拉补齐原来在下一页的旧评论
    reloadResponses[1].complete(
      _ok({
        'pages': 1,
        'total': 50,
        'list': [
          for (var i = 1; i <= 48; i++) commentJson(i),
          commentJson(51),
          commentJson(52),
        ],
      }),
    );
    await tester.pumpAndSettle();
    expect(commentsCalls, 2);
    expect(post.commentList.length, 50);
    expect(post.commentList.any((c) => c.id == 49 || c.id == 50), isFalse);
    expect(post.commentList.any((c) => c.id == 51 || c.id == 52), isTrue);
    expect(post.commentCount, 50);
    expect(find.text('加载中...'), findsNothing);
    expect(find.text('查看更多评论'), findsNothing);
    semantics.dispose();
  });

  testWidgets('删除评论后总数降到 50 仍重拉补齐未加载评论', (tester) async {
    Get.testMode = true;
    final userController = Get.put(UserController());
    userController.userInfo.value = UserInfo(
      userId: 'U1',
      email: 'me@test.local',
      nickname: 'me',
      joinType: 1,
      gender: null,
      personDesc: null,
      createTime: 1,
      lastLoginTime: null,
      lastOffTime: null,
    );
    Get.put(UserContactController());
    final adapter = _StubAdapter();
    final original = request.dio.httpClientAdapter;
    request.dio.httpClientAdapter = adapter;
    final reloadResponse = Completer<ResponseBody>();
    var commentsCalls = 0;
    Map<String, dynamic> commentJson(int id) => {
      'id': id,
      'postId': 1,
      'userId': 'U2',
      'nickname': 'Alice',
      'content': 'c$id',
      'createTime': '2026-12-31 17:00:00',
    };
    adapter.handler = (options) {
      if (options.path.endsWith('/delete')) {
        return Future.value(_ok(1));
      }
      if (options.path.endsWith('/comments')) {
        commentsCalls++;
        return reloadResponse.future;
      }
      return Future.value(_ok());
    };
    addTearDown(() {
      request.dio.httpClientAdapter = original;
      if (!reloadResponse.isCompleted) {
        reloadResponse.complete(_ok({'pages': 1, 'total': 0, 'list': []}));
      }
      Get.reset();
    });

    final comments = [
      for (var i = 1; i <= 50; i++)
        MomentsCommentItem(
          id: i,
          postId: 1,
          userId: 'U2',
          nickname: 'Alice',
          content: 'c$i',
          createTime: '2026-12-31 17:00:00',
        ),
    ];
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
      commentList: comments,
      commentCount: 51,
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
    await tester.tap(find.text('展开全部51条评论'));
    await tester.pump();
    final commentFinder = find.bySemanticsLabel(RegExp('c50'));
    await tester.ensureVisible(commentFinder);
    await tester.pump();
    await tester.longPress(commentFinder);
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    // 51 -> 50 后本地只有 49 条，必须重拉第一页把漏掉的旧评论补回来
    expect(commentsCalls, 1);
    expect(post.commentCount, 50);
    expect(post.commentList.length, 49);
    expect(find.text('加载中...'), findsOneWidget);
    reloadResponse.complete(
      _ok({
        'pages': 1,
        'total': 50,
        'list': [for (var i = 1; i <= 49; i++) commentJson(i), commentJson(51)],
      }),
    );
    await tester.pumpAndSettle();
    expect(post.commentList.length, 50);
    expect(post.commentList.any((c) => c.id == 50), isFalse);
    expect(post.commentList.any((c) => c.id == 51), isTrue);
    expect(post.commentCount, 50);
    expect(find.text('加载中...'), findsNothing);
    expect(find.text('查看更多评论'), findsNothing);
    semantics.dispose();
  });

  testWidgets('重拉在途时新增评论不会被旧重拉响应覆盖', (tester) async {
    _putMomentsCardStores();
    final adapter = _StubAdapter();
    final original = request.dio.httpClientAdapter;
    request.dio.httpClientAdapter = adapter;
    final reloadResponse = Completer<ResponseBody>();
    var commentsCalls = 0;
    adapter.handler = (options) {
      if (options.path.endsWith('/delete')) {
        return Future.value(_ok(1));
      }
      if (options.path.endsWith('/comments')) {
        commentsCalls++;
        return reloadResponse.future;
      }
      if (options.path.endsWith('/comment')) {
        return Future.value(_ok(_commentJson(52)));
      }
      return Future.value(_ok());
    };
    addTearDown(() {
      request.dio.httpClientAdapter = original;
      if (!reloadResponse.isCompleted) {
        reloadResponse.complete(_ok({'pages': 1, 'total': 0, 'list': []}));
      }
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
      commentList: [
        for (var i = 1; i <= 50; i++)
          MomentsCommentItem.fromJson(_commentJson(i)),
      ],
      commentCount: 51,
    );
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(_momentsCard(post));
    await tester.pump();
    await tester.tap(find.text('展开全部51条评论'));
    await tester.pump();
    final commentFinder = find.bySemanticsLabel(RegExp('c50'));
    await tester.ensureVisible(commentFinder);
    await tester.pump();
    await tester.longPress(commentFinder);
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(commentsCalls, 1);
    expect(post.commentCount, 50);
    expect(post.commentList.length, 49);

    await tester.ensureVisible(find.text('赞 · 评论'));
    await tester.pump();
    await tester.tap(find.text('赞 · 评论'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('评论').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '新评论');
    await tester.tap(find.text('发送'));
    await tester.pumpAndSettle();
    expect(post.commentCount, 51);
    expect(post.commentList.any((c) => c.id == 52), isTrue);

    // 旧重拉响应不包含新评论 52，不能覆盖本地已追加的评论和计数
    reloadResponse.complete(
      _ok({
        'pages': 1,
        'total': 50,
        'list': [
          for (var i = 1; i <= 49; i++) _commentJson(i),
          _commentJson(51),
        ],
      }),
    );
    await tester.pumpAndSettle();
    expect(post.commentList.any((c) => c.id == 52), isTrue);
    expect(post.commentList.length, 50);
    expect(post.commentCount, 51);
    expect(find.text('加载中...'), findsNothing);
    semantics.dispose();
  });

  testWidgets('删除后重拉失败，查看更多评论从第一页重试补齐', (tester) async {
    _putMomentsCardStores();
    final adapter = _StubAdapter();
    final original = request.dio.httpClientAdapter;
    request.dio.httpClientAdapter = adapter;
    var commentsCalls = 0;
    final requestedPages = <String?>[];
    adapter.handler = (options) {
      if (options.path.endsWith('/delete')) {
        return Future.value(_ok(1));
      }
      if (options.path.endsWith('/comments')) {
        commentsCalls++;
        requestedPages.add(options.queryParameters['page']?.toString());
        if (commentsCalls == 1) {
          return Future.value(_fail());
        }
        return Future.value(
          _ok({
            'pages': 1,
            'total': 50,
            'list': [
              for (var i = 1; i <= 49; i++) _commentJson(i),
              _commentJson(51),
            ],
          }),
        );
      }
      return Future.value(_ok());
    };
    addTearDown(() {
      request.dio.httpClientAdapter = original;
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
      commentList: [
        for (var i = 1; i <= 50; i++)
          MomentsCommentItem.fromJson(_commentJson(i)),
      ],
      commentCount: 51,
    );
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(_momentsCard(post));
    await tester.pump();
    await tester.tap(find.text('展开全部51条评论'));
    await tester.pump();
    final commentFinder = find.bySemanticsLabel(RegExp('c50'));
    await tester.ensureVisible(commentFinder);
    await tester.pump();
    await tester.longPress(commentFinder);
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除'));
    await tester.pump();
    await tester.pumpAndSettle();

    expect(commentsCalls, 1);
    expect(post.commentCount, 50);
    expect(post.commentList.length, 49);
    expect(find.text('加载中...'), findsNothing);
    expect(find.text('查看更多评论'), findsOneWidget);

    await tester.ensureVisible(find.text('查看更多评论'));
    await tester.tap(find.text('查看更多评论'));
    await tester.pumpAndSettle();
    expect(commentsCalls, 2);
    expect(requestedPages, ['1', '1']);
    expect(post.commentList.length, 50);
    expect(post.commentList.any((c) => c.id == 51), isTrue);
    expect(post.commentCount, 50);
    expect(find.text('查看更多评论'), findsNothing);
    semantics.dispose();
  });

  testWidgets('评论重拉返回 total=0 时评论总数清零', (tester) async {
    _putMomentsCardStores();
    final adapter = _StubAdapter();
    final original = request.dio.httpClientAdapter;
    request.dio.httpClientAdapter = adapter;
    final reloadResponse = Completer<ResponseBody>();
    adapter.handler = (options) {
      if (options.path.endsWith('/delete')) {
        return Future.value(_ok(1));
      }
      if (options.path.endsWith('/comments')) {
        return reloadResponse.future;
      }
      return Future.value(_ok());
    };
    addTearDown(() {
      request.dio.httpClientAdapter = original;
      if (!reloadResponse.isCompleted) {
        reloadResponse.complete(_ok({'pages': 0, 'total': 0, 'list': []}));
      }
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
      commentList: [
        for (var i = 1; i <= 50; i++)
          MomentsCommentItem.fromJson(_commentJson(i)),
      ],
      commentCount: 51,
    );
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(_momentsCard(post));
    await tester.pump();
    await tester.tap(find.text('展开全部51条评论'));
    await tester.pump();
    final commentFinder = find.bySemanticsLabel(RegExp('c50'));
    await tester.ensureVisible(commentFinder);
    await tester.pump();
    await tester.longPress(commentFinder);
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    reloadResponse.complete(_ok({'pages': 0, 'total': 0, 'list': []}));
    await tester.pumpAndSettle();
    expect(post.commentList, isEmpty);
    expect(post.commentCount, 0);
    expect(find.textContaining('展开全部'), findsNothing);
    semantics.dispose();
  });
}
