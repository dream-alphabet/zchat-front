import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:zchat/api/request.dart';
import 'package:zchat/common/constants.dart';
import 'package:zchat/pages/discover/moments/moments_timeline.dart';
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

ResponseBody _ok(Object? data) {
  return ResponseBody.fromString(
    jsonEncode({'code': 200, 'msg': 'ok', 'data': data}),
    200,
    headers: {
      Headers.contentTypeHeader: ['application/json; charset=utf-8'],
    },
  );
}

Map<String, dynamic> _postJson(int postId) => {
  'postId': postId,
  'userId': 'u2',
  'nickname': 'friend',
  'content': 'hello',
  'visibleType': 0,
  'createTime': '2026-01-01T00:00:00',
  'liked': false,
  'mediaList': [],
  'likeList': [],
  'commentList': [],
  'likeCount': 0,
  'commentCount': 0,
};

void _mockPathProvider() {
  const pathChannel = MethodChannel('plugins.flutter.io/path_provider');
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
        pathChannel,
        (call) async =>
            Directory.systemTemp.createTempSync('zchat_moments_test_').path,
      );
  const recordChannel = MethodChannel('com.llfbandit.record/messages');
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(recordChannel, (call) async => null);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('加载更多失败后刷新成功会清除失败提示', (tester) async {
    Get.testMode = true;
    _mockPathProvider();
    await tester.runAsync(() async {
      await GetStorage.init();
      await GetStorage().erase();
    });
    final adapter = _StubAdapter();
    final originalAdapter = request.dio.httpClientAdapter;
    request.dio.httpClientAdapter = adapter;
    var pageOneCalls = 0;
    adapter.handler = (options) {
      if (options.path == Api.getMomentsTimeline) {
        final page = options.queryParameters['page'] as int? ?? 1;
        if (page == 1) {
          pageOneCalls++;
          return Future.value(
            _ok({
              // 故意让 pages 表示还有更多，验证前端优先使用 hasMore
              'pages': 5,
              'hasMore': pageOneCalls == 1,
              'total': 4,
              'list': [for (var i = 1; i <= 4; i++) _postJson(i)],
            }),
          );
        }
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
      return Future.value(_ok(null));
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
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(360, 640),
        builder: (context, _) => MaterialApp(
          theme: buildLightTheme(),
          home: const MomentsTimelinePage(
            userId: 'u1',
            nickname: 'tester',
            isMain: true,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('hello'), findsWidgets);

    final listView = tester.widget<ListView>(find.byType(ListView));
    listView.controller!.jumpTo(listView.controller!.position.maxScrollExtent);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final refresh = tester.state<RefreshIndicatorState>(
      find.byType(RefreshIndicator),
    );
    unawaited(refresh.show());
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    final refreshedList = tester.widget<ListView>(find.byType(ListView));
    refreshedList.controller!.jumpTo(
      refreshedList.controller!.position.maxScrollExtent,
    );
    await tester.pump();
    expect(find.text('没有更多了'), findsOneWidget);
    expect(find.text('加载失败，点击重试', skipOffstage: false), findsNothing);
  });
}
