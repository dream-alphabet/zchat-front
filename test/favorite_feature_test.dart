import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:zchat/api/request.dart';
import 'package:zchat/common/constants.dart';
import 'package:zchat/model/chat.dart';
import 'package:zchat/model/enums/chat.dart';
import 'package:zchat/pages/chat/widgets/chat_message.dart';
import 'package:zchat/pages/my/favorite.dart';
import 'package:zchat/routes/index.dart'
    show globalScaffoldMessengerKey, routeObserver;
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

Map<String, dynamic> _favoriteJson({
  required int id,
  required int messageId,
  required String content,
  required int invalid,
}) => {
  'id': id,
  'messageId': messageId,
  'messageType': MessageTypeEnum.text.type,
  'messageContent': content,
  'sendUserId': 'U2',
  'sendUserNickname': '小明',
  'sendTime': 1000,
  'contactId': 'U2',
  'contactType': 0,
  'fileId': null,
  'fileName': null,
  'fileType': null,
  'fileSize': null,
  'data': null,
  'createTime': 1700000000000,
  'invalid': invalid,
};

Widget _app(Widget home) => ScreenUtilInit(
  designSize: const Size(360, 640),
  builder: (context, _) => MaterialApp(
    theme: buildLightTheme(),
    scaffoldMessengerKey: globalScaffoldMessengerKey,
    navigatorObservers: [routeObserver],
    home: home,
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('收藏只允许常用类型和聊天记录', () {
    expect(favoriteableMessageTypes.contains(MessageTypeEnum.text.type), isTrue);
    expect(favoriteableMessageTypes.contains(MessageTypeEnum.file.type), isTrue);
    expect(
      favoriteableMessageTypes.contains(MessageTypeEnum.personCard.type),
      isTrue,
    );
    expect(favoriteableMessageTypes.contains(MessageTypeEnum.voice.type), isTrue);
    expect(
      favoriteableMessageTypes.contains(MessageTypeEnum.chatRecord.type),
      isTrue,
    );
    expect(
      favoriteableMessageTypes.contains(MessageTypeEnum.videoCall.type),
      isFalse,
    );
    expect(
      favoriteableMessageTypes.contains(MessageTypeEnum.systemNotice.type),
      isFalse,
    );
    expect(
      favoriteableMessageTypes.contains(MessageTypeEnum.rtcSignal.type),
      isFalse,
    );
  });

  test('收藏快照可还原为聊天消息，失效标记保留', () {
    final favorite = ChatFavoriteRes.fromJson(
      _favoriteJson(id: 1, messageId: 10, content: '收藏文字', invalid: 0),
    );
    final message = favorite.toMessage();
    expect(message.messageContent, '收藏文字');
    expect(message.sendUserId, 'U2');
    expect(message.status, MessageStatusEnum.sent.status);

    final invalid = ChatFavoriteRes.fromJson(
      _favoriteJson(id: 2, messageId: 11, content: '', invalid: 1),
    );
    expect(invalid.invalid, 1);
  });

  testWidgets('收藏列表展示快照、失效提示并可取消收藏', (tester) async {
    Get.testMode = true;
    Get.put(UserController());
    final adapter = _StubAdapter();
    final originalAdapter = request.dio.httpClientAdapter;
    request.dio.httpClientAdapter = adapter;
    addTearDown(() {
      request.dio.httpClientAdapter = originalAdapter;
      Get.reset();
    });
    final favorites = [
      _favoriteJson(id: 1, messageId: 10, content: '收藏文字', invalid: 0),
      _favoriteJson(id: 2, messageId: 11, content: '', invalid: 1),
    ];
    var listCalls = 0;
    String? removedPath;
    adapter.handler = (options) {
      if (options.path == Api.getFavoriteList) {
        listCalls++;
        return Future.value(
          _ok({
            'pages': 1,
            'total': favorites.length,
            'list': favorites,
          }),
        );
      }
      if (options.path.startsWith(Api.removeFavorite)) {
        removedPath = options.path;
        final id = int.tryParse(
          options.path.substring(Api.removeFavorite.length),
        );
        favorites.removeWhere((e) => e['id'] == id);
        return Future.value(_ok('success'));
      }
      return Future.value(_ok(null));
    };

    await tester.pumpWidget(_app(const FavoritePage()));
    await tester.pumpAndSettle();

    expect(find.text('收藏文字'), findsOneWidget);
    expect(find.text('消息已失效'), findsOneWidget);
    expect(find.text('取消收藏'), findsNWidgets(2));

    await tester.tap(find.text('取消收藏').first);
    await tester.pumpAndSettle();

    expect(removedPath, '${Api.removeFavorite}1');
    expect(find.text('收藏文字'), findsNothing);
    expect(find.text('消息已失效'), findsOneWidget);
    expect(find.text('取消收藏'), findsOneWidget);
    expect(listCalls, 2);
  });

  testWidgets('连点取消收藏时旧列表响应不会覆盖新结果', (tester) async {
    Get.testMode = true;
    Get.put(UserController());
    final adapter = _StubAdapter();
    final originalAdapter = request.dio.httpClientAdapter;
    request.dio.httpClientAdapter = adapter;
    addTearDown(() {
      request.dio.httpClientAdapter = originalAdapter;
      Get.reset();
    });
    final favorites = [
      _favoriteJson(id: 1, messageId: 10, content: '收藏A', invalid: 0),
      _favoriteJson(id: 2, messageId: 11, content: '收藏B', invalid: 0),
    ];
    var listCalls = 0;
    final removeCompleters = <int, Completer<void>>{};
    final listResponses = <(List<Map<String, dynamic>>, Completer<void>)>[];
    adapter.handler = (options) {
      if (options.path == Api.getFavoriteList) {
        listCalls++;
        if (listCalls == 1) {
          return Future.value(
            _ok({
              'pages': 1,
              'total': favorites.length,
              'list': List.of(favorites),
            }),
          );
        }
        final snapshot = List<Map<String, dynamic>>.from(favorites);
        final completer = Completer<void>();
        listResponses.add((snapshot, completer));
        return completer.future.then(
          (_) => _ok({
            'pages': snapshot.isEmpty ? 0 : 1,
            'total': snapshot.length,
            'list': snapshot,
          }),
        );
      }
      if (options.path.startsWith(Api.removeFavorite)) {
        final id = int.parse(
          options.path.substring(Api.removeFavorite.length),
        );
        final completer = Completer<void>();
        removeCompleters[id] = completer;
        return completer.future.then((_) {
          favorites.removeWhere((e) => e['id'] == id);
          return _ok('success');
        });
      }
      return Future.value(_ok(null));
    };

    await tester.pumpWidget(_app(const FavoritePage()));
    await tester.pumpAndSettle();
    expect(find.text('收藏A'), findsOneWidget);
    expect(find.text('收藏B'), findsOneWidget);

    // 两个取消请求都未返回时依次点击取消 A、取消 B
    await tester.tap(find.widgetWithText(TextButton, '取消收藏').first);
    await tester.pump();
    await tester.tap(find.widgetWithText(TextButton, '取消收藏').last);
    await tester.pump();
    for (var i = 0; i < 20 && removeCompleters.length < 2; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(removeCompleters.keys, containsAll([1, 2]));

    // A 先完成：此时服务端还剩 B，A 的列表刷新带回 [B]
    removeCompleters[1]!.complete();
    for (var i = 0; i < 20 && listResponses.isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(listResponses, hasLength(1));

    // B 再完成：B 的列表刷新带回 []
    removeCompleters[2]!.complete();
    for (var i = 0; i < 20 && listResponses.length < 2; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(listResponses, hasLength(2));

    // 新请求先返回空列表，旧请求随后返回 [B]，旧响应必须被丢弃
    listResponses[1].$2.complete();
    await tester.pumpAndSettle();
    expect(find.text('暂无收藏'), findsOneWidget);

    listResponses[0].$2.complete();
    await tester.pumpAndSettle();
    expect(find.text('收藏B'), findsNothing);
    expect(find.text('暂无收藏'), findsOneWidget);
  });
}
