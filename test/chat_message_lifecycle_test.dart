import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:zchat/api/request.dart';
import 'package:zchat/common/event_bus.dart';
import 'package:zchat/common/constants.dart';
import 'package:zchat/common/icon.dart';
import 'package:zchat/common/websocket.dart';
import 'package:zchat/model/chat.dart';
import 'package:zchat/model/enums/chat.dart';
import 'package:zchat/pages/chat/message.dart';
import 'package:zchat/routes/index.dart';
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

class _FakeFilePicker extends FilePickerPlatform {
  _FakeFilePicker(this.result);

  final FilePickerResult? result;

  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
    bool cancelUploadOnWindowBlur = true,
    AndroidSAFOptions? androidSafOptions,
  }) async {
    return result;
  }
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

Map<String, dynamic> _contactJson() => {
  'contactId': 'c1',
  'contactName': 'Tester',
  'contactStatus': 1,
  'contactType': 0,
  'memberCount': null,
  'groupStatus': null,
  'sessionId': 's1',
  'disturb': 0,
  'permission': 0,
  'canViewMoments': true,
  'gender': null,
  'personDesc': null,
};

Map<String, dynamic> _messageJson() => {
  'messageId': 1,
  'sessionId': 's1',
  'messageType': MessageTypeEnum.file.type,
  'messageContent': FileTypeEnum.file.messageContent,
  'sendUserId': 'u1',
  'sendUserNickname': 'n1',
  'sendTime': 1,
  'contactId': 'c1',
  'contactName': 'Tester',
  'contactType': 0,
  'fileId': 1,
  'fileName': 'a.txt',
  'fileType': FileTypeEnum.file.type,
  'fileSize': 1,
  'status': MessageStatusEnum.sent.status,
  'data': null,
};

Map<String, dynamic> _textMessageJson(int messageId, String content) => {
  ..._messageJson(),
  'messageId': messageId,
  'messageType': MessageTypeEnum.text.type,
  'messageContent': content,
  'fileId': null,
  'fileName': null,
  'fileType': null,
  'fileSize': null,
};

void _mockPathProvider() {
  const pathChannel = MethodChannel('plugins.flutter.io/path_provider');
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
        pathChannel,
        (call) async => Directory.systemTemp.createTempSync('zchat_test_').path,
      );
  const recordChannel = MethodChannel('com.llfbandit.record/messages');
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(recordChannel, (call) async => null);
}

Widget _app({
  int? targetMessageId,
  bool group = false,
  String sessionId = 's1',
}) => ScreenUtilInit(
  designSize: const Size(360, 640),
  builder: (context, _) => MaterialApp(
    theme: buildLightTheme(),
    scaffoldMessengerKey: globalScaffoldMessengerKey,
    navigatorObservers: [routeObserver],
    home: Scaffold(
      body: Builder(
        builder: (ctx) => TextButton(
          onPressed: () => Navigator.push(
            ctx,
            MaterialPageRoute(
              settings: RouteSettings(
                arguments: {
                  'contactId': 'c1',
                  'contactType': group ? 1 : 0,
                  'sessionId': sessionId,
                  'targetMessageId': ?targetMessageId,
                },
              ),
              builder: (_) => const ChatMessagePage(),
            ),
          ),
          child: const Text('open'),
        ),
      ),
    ),
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('首次消息加载失败时保留会话未读', (tester) async {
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
      if (options.path == Api.getContactInfo) {
        return Future.value(_ok(_contactJson()));
      }
      if (options.path == Api.getMsgList) {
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
    messageStore.setSessionUnreadCount('s1', 3);

    await tester.pumpWidget(_app());
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('消息加载失败'), findsOneWidget);
    expect(messageStore.unreadCount['s1'], 3);
  });

  testWidgets('搜索定位滚动到加载页边缘不会退出定位或清未读', (tester) async {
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
      if (options.path == Api.getContactInfo) {
        return Future.value(_ok(_contactJson()));
      }
      if (options.path == Api.getMsgPageNum) {
        return Future.value(_ok(1));
      }
      if (options.path == Api.getMsgList) {
        return Future.value(
          _ok({
            'pages': 2,
            'total': 30,
            'list': [
              _textMessageJson(2, 'target'),
              _textMessageJson(1, 'older'),
            ],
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
    messageStore.setSessionUnreadCount('s1', 3);

    await tester.pumpWidget(_app(targetMessageId: 2));
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('target'), findsOneWidget);
    expect(find.text('回到最新消息'), findsOneWidget);

    final listView = tester.widget<ListView>(find.byType(ListView));
    listView.controller!.jumpTo(0);
    await tester.pump();

    expect(find.text('回到最新消息'), findsOneWidget);
    expect(messageStore.unreadCount['s1'], 3);
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('搜索定位期间新消息使目标页码后移仍能加载目标消息', (tester) async {
    Get.testMode = true;
    _mockPathProvider();
    await tester.runAsync(() async {
      await GetStorage.init();
      await GetStorage().erase();
    });
    final adapter = _StubAdapter();
    final originalAdapter = request.dio.httpClientAdapter;
    request.dio.httpClientAdapter = adapter;
    var pageNumCalls = 0;
    adapter.handler = (options) {
      if (options.path == Api.getContactInfo) {
        return Future.value(_ok(_contactJson()));
      }
      if (options.path == Api.getMsgPageNum) {
        pageNumCalls++;
        return Future.value(_ok(pageNumCalls == 1 ? 2 : 3));
      }
      if (options.path == Api.getMsgList) {
        final page = options.queryParameters['page'] as int? ?? 1;
        if (page == 2) {
          return Future.value(
            _ok({
              'pages': 3,
              'total': 45,
              'list': [
                _textMessageJson(31, 'newer'),
                _textMessageJson(30, 'page2'),
              ],
            }),
          );
        }
        if (page == 3) {
          return Future.value(
            _ok({
              'pages': 3,
              'total': 45,
              'list': [_textMessageJson(2, 'target')],
            }),
          );
        }
        return Future.value(
          _ok({
            'pages': 3,
            'total': 45,
            'list': [_textMessageJson(45, 'latest')],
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
    messageStore.setSessionUnreadCount('s1', 3);

    await tester.pumpWidget(_app(targetMessageId: 2));
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(pageNumCalls, greaterThanOrEqualTo(2));
    expect(find.text('target'), findsOneWidget);
    expect(find.text('回到最新消息'), findsOneWidget);
    expect(messageStore.unreadCount['s1'], 3);
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('搜索定位找不到目标消息时回退到最新消息并清除未读', (tester) async {
    Get.testMode = true;
    _mockPathProvider();
    await tester.runAsync(() async {
      await GetStorage.init();
      await GetStorage().erase();
    });
    final adapter = _StubAdapter();
    final originalAdapter = request.dio.httpClientAdapter;
    request.dio.httpClientAdapter = adapter;
    final listQueries = <Map<String, dynamic>>[];
    adapter.handler = (options) {
      if (options.path == Api.getContactInfo) {
        return Future.value(_ok(_contactJson()));
      }
      if (options.path == Api.getMsgPageNum) {
        return Future.value(_ok(2));
      }
      if (options.path == Api.getMsgList) {
        listQueries.add(Map<String, dynamic>.of(options.queryParameters));
        final page = options.queryParameters['page'] as int? ?? 1;
        final maxMessageId = options.queryParameters['maxMessageId'] as int?;
        if (maxMessageId != null) {
          return Future.value(
            _ok({
              'pages': 3,
              'total': 45,
              'list': [_textMessageJson(29, 'older')],
            }),
          );
        }
        return Future.value(
          _ok({
            'pages': 3,
            'total': 45,
            'list': page == 2
                ? [
                    _textMessageJson(31, 'page2 newer'),
                    _textMessageJson(30, 'page2 older'),
                  ]
                : [_textMessageJson(45, 'latest')],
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
    messageStore.setSessionUnreadCount('s1', 3);

    await tester.pumpWidget(_app(targetMessageId: 2));
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('latest'), findsOneWidget);
    expect(find.text('回到最新消息'), findsNothing);
    expect(messageStore.unreadCount['s1'], 0);
    expect(listQueries.last['page'], 1);
    expect(listQueries.last['maxMessageId'], isNull);
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('多文件上传中离开聊天页不抛异常且不继续发送', (tester) async {
    Get.testMode = true;
    _mockPathProvider();
    await tester.runAsync(() async {
      await GetStorage.init();
      await GetStorage().erase();
    });
    final tmp = Directory.systemTemp.createTempSync('zchat_files_');
    final fileA = File('${tmp.path}/a.txt')..writeAsStringSync('a');
    final fileB = File('${tmp.path}/b.txt')..writeAsStringSync('b');
    final originalPicker = FilePickerPlatform.instance;
    FilePickerPlatform.instance = _FakeFilePicker(
      FilePickerResult([
        PlatformFile(path: fileA.path, name: 'a.txt', size: 1),
        PlatformFile(path: fileB.path, name: 'b.txt', size: 1),
      ]),
    );
    final adapter = _StubAdapter();
    final originalAdapter = request.dio.httpClientAdapter;
    request.dio.httpClientAdapter = adapter;
    final sendResponse = Completer<ResponseBody>();
    var sendCount = 0;
    adapter.handler = (options) {
      if (options.path == Api.sendMessage) {
        sendCount++;
        return sendResponse.future;
      }
      if (options.path == Api.getContactInfo) {
        return Future.value(_ok(_contactJson()));
      }
      if (options.path == Api.getMsgList) {
        return Future.value(_ok({'pages': 0, 'total': 0, 'list': []}));
      }
      return Future.value(_ok());
    };
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      if (!sendResponse.isCompleted) sendResponse.complete(_ok(_messageJson()));
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      request.dio.httpClientAdapter = originalAdapter;
      FilePickerPlatform.instance = originalPicker;
      Get.reset();
      try {
        tmp.deleteSync(recursive: true);
      } catch (_) {}
    });
    Get.put(UserController());
    Get.put(UserContactController());
    Get.put(ChatSessionStore());
    Get.put(MessageController());

    await tester.pumpWidget(_app());
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.byIcon(MyIcon.messageAdd));
    await tester.pump();
    await tester.runAsync(() async {
      await tester.tap(find.text('文件'));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump();
    expect(sendCount, 1);

    Navigator.of(tester.element(find.byType(ChatMessagePage))).pop();
    await tester.pumpAndSettle();
    expect(find.byType(ChatMessagePage), findsNothing);
    sendResponse.complete(_ok(_messageJson()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(sendCount, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('失败草稿本地文件丢失后重试提示失效并保持失败态', (tester) async {
    Get.testMode = true;
    _mockPathProvider();
    await tester.runAsync(() async {
      await GetStorage.init();
      await GetStorage().erase();
    });
    final failedKey =
        '${chatDraftKey(sessionId: 's1', contactType: 0, contactId: 'c1')}_failed';
    await tester.runAsync(() async {
      await GetStorage().write(
        failedKey,
        jsonEncode([
          {
            'clientMsgId': 'missing-file-msg',
            'messageType': MessageTypeEnum.file.type,
            'messageContent': FileTypeEnum.file.messageContent,
            'localFilePath':
                '${Directory.systemTemp.path}/zchat_not_exists.pdf',
            'fileName': 'missing.pdf',
            'fileType': FileTypeEnum.file.type,
            'fileSize': 10,
          },
        ]),
      );
    });
    final adapter = _StubAdapter();
    final originalAdapter = request.dio.httpClientAdapter;
    request.dio.httpClientAdapter = adapter;
    var sendCount = 0;
    adapter.handler = (options) {
      if (options.path == Api.sendMessage) {
        sendCount++;
        return Future.value(_ok(_messageJson()));
      }
      if (options.path == Api.getContactInfo) {
        return Future.value(_ok(_contactJson()));
      }
      if (options.path == Api.getMsgList) {
        return Future.value(_ok({'pages': 0, 'total': 0, 'list': []}));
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
    Get.put(MessageController());

    await tester.pumpWidget(_app());
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('missing.pdf'), findsOneWidget);
    expect(find.text('重试'), findsOneWidget);

    await tester.runAsync(() async {
      await tester.tap(find.text('重试'));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump();
    expect(sendCount, 0);
    expect(find.text('本地文件已失效，无法重试'), findsOneWidget);
    expect(find.text('重试'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('重连后当前聊天页补拉漏掉的最新消息', (tester) async {
    Get.testMode = true;
    _mockPathProvider();
    await tester.runAsync(() async {
      await GetStorage.init();
      await GetStorage().erase();
    });
    final adapter = _StubAdapter();
    final originalAdapter = request.dio.httpClientAdapter;
    request.dio.httpClientAdapter = adapter;
    var reconnected = false;
    adapter.handler = (options) {
      if (options.path == Api.getContactInfo) {
        return Future.value(_ok(_contactJson()));
      }
      if (options.path == Api.getMsgList) {
        final list = reconnected
            ? [_textMessageJson(2, 'reconnect-new')]
            : [_textMessageJson(1, 'before-reconnect')];
        return Future.value(
          _ok({'pages': 1, 'total': list.length, 'list': list}),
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
    Get.put(MessageController());

    await tester.pumpWidget(_app());
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('before-reconnect'), findsOneWidget);

    reconnected = true;
    eventBus.fire(
      ServerMsgEvent<dynamic>(type: ServerMsgType.reconnected, msg: null),
    );
    await tester.pumpAndSettle();

    expect(find.text('reconnect-new'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('历史位置重连保留历史，回到底部后才补拉最新页', (tester) async {
    Get.testMode = true;
    _mockPathProvider();
    await tester.runAsync(() async {
      await GetStorage.init();
      await GetStorage().erase();
    });
    final adapter = _StubAdapter();
    final originalAdapter = request.dio.httpClientAdapter;
    request.dio.httpClientAdapter = adapter;
    var msgListCalls = 0;
    adapter.handler = (options) {
      if (options.path == Api.getContactInfo) {
        return Future.value(_ok(_contactJson()));
      }
      if (options.path == Api.getMsgList) {
        msgListCalls++;
        final list = msgListCalls == 1
            ? [for (var i = 20; i >= 1; i--) _textMessageJson(i, 'history-$i')]
            : [
                for (var i = 35; i >= 21; i--)
                  _textMessageJson(i, i == 35 ? 'reconnect-new' : 'new-$i'),
              ];
        return Future.value(
          _ok({'pages': 1, 'total': list.length, 'list': list}),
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
    Get.put(MessageController());

    await tester.pumpWidget(_app());
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(msgListCalls, 1);
    final listView = tester.widget<ListView>(find.byType(ListView));
    final scroll = listView.controller!;
    final historyOffset = scroll.position.maxScrollExtent / 2;
    expect(historyOffset, greaterThan(50));
    scroll.jumpTo(historyOffset);
    await tester.pump();

    eventBus.fire(
      ServerMsgEvent<dynamic>(type: ServerMsgType.reconnected, msg: null),
    );
    await tester.pump();
    // 正在看历史时不替换列表，也不发最新页请求
    expect(msgListCalls, 1);
    expect(find.text('reconnect-new'), findsNothing);

    scroll.jumpTo(0);
    await tester.pumpAndSettle();
    expect(msgListCalls, 2);
    expect(find.text('reconnect-new'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('从上层页面返回后历史位置收到新消息仍增加未读', (tester) async {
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
      if (options.path == Api.getContactInfo) {
        return Future.value(_ok(_contactJson()));
      }
      if (options.path == Api.getMsgList) {
        final list = [
          for (var i = 20; i >= 1; i--) _textMessageJson(i, 'history-$i'),
        ];
        return Future.value(
          _ok({'pages': 1, 'total': list.length, 'list': list}),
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
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    final listView = tester.widget<ListView>(find.byType(ListView));
    final scroll = listView.controller!;
    expect(scroll.position.maxScrollExtent, greaterThan(300));
    scroll.jumpTo(scroll.position.maxScrollExtent);
    await tester.pump();

    final navigator = Navigator.of(
      tester.element(find.byType(ChatMessagePage)),
    );
    unawaited(
      navigator.push(
        MaterialPageRoute(builder: (_) => const Scaffold(body: Text('cover'))),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('cover'), findsOneWidget);
    navigator.pop();
    await tester.pumpAndSettle();

    final live = _textMessageJson(99, 'live');
    handleServerMsg(jsonEncode({'type': ServerMsgType.chat, 'msg': live}));
    await tester.pump();
    expect(messageStore.unreadCount['s1'], 1);
    expect(scroll.offset, greaterThan(50));
  });

  testWidgets('群聊人数为空时标题不显示 null', (tester) async {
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
      if (options.path == Api.getContactInfo) {
        return Future.value(
          _ok({
            ..._contactJson(),
            'contactName': '测试群',
            'contactType': 1,
            'memberCount': null,
          }),
        );
      }
      if (options.path == Api.getMsgList) {
        return Future.value(_ok({'pages': 1, 'total': 0, 'list': []}));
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
    Get.put(MessageController());

    await tester.pumpWidget(_app(group: true));
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('测试群'), findsOneWidget);
    expect(find.textContaining('(null)'), findsNothing);
  });

  testWidgets('sessionId 未解析时收到的实时消息在解析后回放', (tester) async {
    Get.testMode = true;
    _mockPathProvider();
    await tester.runAsync(() async {
      await GetStorage.init();
      await GetStorage().erase();
    });
    final adapter = _StubAdapter();
    final originalAdapter = request.dio.httpClientAdapter;
    request.dio.httpClientAdapter = adapter;
    final contactResponse = Completer<ResponseBody>();
    adapter.handler = (options) {
      if (options.path == Api.getContactInfo) return contactResponse.future;
      if (options.path == Api.getMsgList) {
        return Future.value(_ok({'pages': 0, 'total': 0, 'list': []}));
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

    await tester.pumpWidget(_app(sessionId: ''));
    await tester.tap(find.text('open'));
    await tester.pump();
    handleServerMsg(
      jsonEncode({
        'type': ServerMsgType.chat,
        'msg': _textMessageJson(7, 'late message'),
      }),
    );
    await tester.pump();
    expect(find.text('late message'), findsNothing);

    contactResponse.complete(_ok(_contactJson()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('late message'), findsOneWidget);
    expect(messageStore.unreadCount['s1'] ?? 0, 0);
  });

  testWidgets('聊天页被上层页面覆盖时恢复未读，返回后重新清除', (tester) async {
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
      if (options.path == Api.getContactInfo) {
        return Future.value(_ok(_contactJson()));
      }
      if (options.path == Api.getMsgList) {
        return Future.value(_ok({'pages': 0, 'total': 0, 'list': []}));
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

    await tester.pumpWidget(_app());
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(activeSessionId, 's1');

    final navigator = Navigator.of(
      tester.element(find.byType(ChatMessagePage)),
    );
    unawaited(
      navigator.push(
        MaterialPageRoute(builder: (_) => const Scaffold(body: Text('cover'))),
      ),
    );
    await tester.pumpAndSettle();
    expect(activeSessionId, isEmpty);

    handleServerMsg(
      jsonEncode({
        'type': ServerMsgType.chat,
        'msg': _textMessageJson(99, 'behind cover'),
      }),
    );
    await tester.pump();
    expect(messageStore.unreadCount['s1'], 1);

    navigator.pop();
    await tester.pumpAndSettle();
    expect(activeSessionId, 's1');
    expect(messageStore.unreadCount['s1'], 0);
  });
}
