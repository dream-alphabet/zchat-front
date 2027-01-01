import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:zchat/api/request.dart';
import 'package:zchat/model/chat.dart';
import 'package:zchat/stores/contact.dart';
import 'package:zchat/stores/session.dart';
import 'package:zchat/theme/app_theme.dart';
import 'package:zchat/widgets/base64_image.dart';
import 'package:zchat/widgets/wechat_switch.dart';

double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

class _StubAdapter implements HttpClientAdapter {
  late Future<ResponseBody> Function(RequestOptions options) handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    return handler(options);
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
    200,
    headers: {
      Headers.contentTypeHeader: ['application/json; charset=utf-8'],
    },
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('第二轮对比度 token', () {
    test('危险文字与徽标填充达到 AA', () {
      expect(
        _contrast(Colors.white, AppColors.dangerFill),
        greaterThanOrEqualTo(4.5),
      );
      for (final bg in [
        AppColors.surface,
        AppColors.pageBg,
        AppColors.inputBg,
      ]) {
        expect(
          _contrast(AppColors.dangerTextLight, bg),
          greaterThanOrEqualTo(4.5),
        );
      }
      for (final bg in [AppColors.surfaceDark, AppColors.inputBgDark]) {
        expect(
          _contrast(AppColors.dangerTextDark, bg),
          greaterThanOrEqualTo(4.5),
        );
      }
    });

    test('浅色次要文字与箭头达到门槛', () {
      for (final bg in [AppColors.surface, AppColors.pageBg, AppColors.inputBg]) {
        expect(_contrast(AppColors.textHint, bg), greaterThanOrEqualTo(4.5));
        expect(_contrast(AppColors.arrowRight, bg), greaterThanOrEqualTo(3.0));
      }
    });
  });

  test('会话列表预览在草稿存在时显示草稿标记', () {
    expect(chatListPreview('最后一条', '没写完'), '[草稿] 没写完');
    expect(chatListPreview('最后一条', null), '最后一条');
    expect(chatListPreview('最后一条', ''), '最后一条');
    expect(chatListPreview(null, null), '');
  });

  test('列表加载失败置 loadFailed，成功后清除', () async {
    final adapter = _StubAdapter();
    final original = request.dio.httpClientAdapter;
    request.dio.httpClientAdapter = adapter;
    addTearDown(() {
      request.dio.httpClientAdapter = original;
      Get.reset();
    });

    adapter.handler = (_) async => _fail();
    final sessionStore = ChatSessionStore();
    await expectLater(sessionStore.getSessionList(), throwsA(anything));
    expect(sessionStore.loadFailed.value, isTrue);

    adapter.handler = (_) async => _ok(<dynamic>[]);
    await sessionStore.getSessionList();
    expect(sessionStore.loadFailed.value, isFalse);

    final contactStore = UserContactController();
    adapter.handler = (_) async => _fail();
    await expectLater(contactStore.getUserContactList(), throwsA(anything));
    expect(contactStore.userLoadFailed.value, isTrue);
  });

  testWidgets('WeChatSwitch 为 Material Switch，热区至少 48dp 且可点', (tester) async {
    var value = false;
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(360, 640),
        builder: (context, child) => MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => Center(
                child: WeChatSwitch(
                  value: value,
                  label: '消息免打扰',
                  onChanged: (v) => setState(() => value = v),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    final size = tester.getSize(find.byType(Switch));
    expect(size.height, greaterThanOrEqualTo(48));
    expect(size.width, greaterThanOrEqualTo(48));
    expect(value, isFalse);
    await tester.tap(find.byType(WeChatSwitch));
    await tester.pump();
    expect(value, isTrue);
  });

  testWidgets('验证码加载失败保留刷新提示与固定高度', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(360, 640),
        builder: (context, child) => MaterialApp(
          home: Scaffold(
            body: Base64Image(
              base64String: '',
              onRefreshCaptcha: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('点击刷新'), findsOneWidget);
    expect(find.byIcon(Icons.refresh), findsOneWidget);
    final box = tester.getSize(find.byType(GestureDetector));
    expect(box, const Size(100, 48));
  });
}
