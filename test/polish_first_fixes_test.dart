import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:zchat/common/icon.dart';
import 'package:zchat/model/chat.dart';
import 'package:zchat/model/enums/chat.dart';
import 'package:zchat/pages/chat/widgets/chat_message.dart';
import 'package:zchat/stores/user.dart';
import 'package:zchat/theme/app_theme.dart';
import 'package:zchat/widgets/page_header.dart';

double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('对比度 token', () {
    test('白字落在 primaryFill 上达到 AA', () {
      expect(_contrast(Colors.white, AppColors.primaryFill), greaterThanOrEqualTo(4.5));
    });

    test('link 浅/深色在各自表面上达到 AA', () {
      for (final bg in [AppColors.surface, AppColors.pageBg, AppColors.inputBg]) {
        expect(_contrast(AppColors.linkLight, bg), greaterThanOrEqualTo(4.5));
      }
      for (final bg in [
        AppColors.surfaceDark,
        AppColors.pageBgDark,
        AppColors.inputBgDark,
        AppColors.sectionBgDark,
      ]) {
        expect(_contrast(AppColors.linkDark, bg), greaterThanOrEqualTo(4.5));
      }
    });
  });

  test('本地待发送非文本消息携带文件元信息', () {
    final m = ChatMessageRes.localPending(
      messageId: -1,
      sessionId: 's1',
      messageType: MessageTypeEnum.file.type,
      messageContent: FileTypeEnum.image.messageContent,
      sendUserId: 'u1',
      sendUserNickname: 'n1',
      contactId: 'c1',
      contactType: 0,
      fileName: 'photo.jpg',
      fileType: FileTypeEnum.image.type,
      fileSize: 2048,
      localFilePath: '/tmp/photo.jpg',
    );
    expect(m.isLocalPending, isTrue);
    expect(m.localSending, isTrue);
    expect(m.localFilePath, '/tmp/photo.jpg');
    expect(m.fileName, 'photo.jpg');
    expect(m.fileType, FileTypeEnum.image.type);
    expect(m.fileSize, 2048);

    final raw = upsertFailedDraft(null, {
      'clientMsgId': 'c1',
      'messageType': m.messageType,
      'messageContent': m.messageContent,
      'localFilePath': m.localFilePath,
      'fileName': m.fileName,
      'fileType': m.fileType,
      'fileSize': m.fileSize,
    });
    final restored = decodeFailedDrafts(raw).single;
    expect(restored['localFilePath'], '/tmp/photo.jpg');
    expect(restored['fileSize'], 2048);
  });

  testWidgets('PrimaryButton 忙时保持主色和转圈，禁用时用灰底', (tester) async {
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(360, 640),
        builder: (context, child) => MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                PrimaryButton(text: '登录', busy: true, onPressed: () {}),
                PrimaryButton(text: '不可用', onPressed: null),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(
      find.byWidgetPredicate(
        (w) => w is Material && w.color == AppColors.primaryFill,
      ),
      findsOneWidget,
    );
    expect(
      find.byWidgetPredicate(
        (w) => w is Material && w.color == AppColors.disabledBg,
      ),
      findsOneWidget,
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('不可用'), findsOneWidget);
  });

  testWidgets('PageHeader 默认不显示右侧动作，聊天可只保留“+”', (tester) async {
    Widget app(Widget header) => ScreenUtilInit(
          designSize: const Size(360, 640),
          builder: (context, child) => MaterialApp(
            home: Scaffold(body: header),
          ),
        );

    await tester.pumpWidget(app(const PageHeader(title: '发现')));
    await tester.pump();
    expect(find.byIcon(MyIcon.search), findsNothing);
    expect(find.byIcon(MyIcon.add), findsNothing);

    await tester.pumpWidget(
      app(const PageHeader(title: '消息', showRightIcon: true, showSearchIcon: false)),
    );
    await tester.pump();
    expect(find.byIcon(MyIcon.search), findsNothing);
    expect(find.byIcon(MyIcon.add), findsOneWidget);
  });

  testWidgets('本地待发送文件消息上屏并可在失败后点击重试', (tester) async {
    Get.testMode = true;
    Get.put(UserController());
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      Get.reset();
    });

    var retried = 0;
    final local = ChatMessageRes.localPending(
      messageId: -2,
      sessionId: 's1',
      messageType: MessageTypeEnum.file.type,
      messageContent: FileTypeEnum.file.messageContent,
      sendUserId: null,
      sendUserNickname: null,
      contactId: 'c1',
      contactType: 0,
      fileName: '报告.pdf',
      fileType: FileTypeEnum.file.type,
      fileSize: 1024,
      localFilePath: '/tmp/report.pdf',
    )..clientMsgId = 'c1';

    Widget app() => ScreenUtilInit(
          designSize: const Size(360, 640),
          builder: (context, child) => MaterialApp(
            home: Scaffold(
              body: ChatMessage(
                message: local,
                onShareMessage: (_, _) {},
                onVideoOrVoiceCall: (_) {},
                onRetry: () => retried++,
              ),
            ),
          ),
        );
    await tester.pumpWidget(app());
    await tester.pump();
    expect(find.text('报告.pdf'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    local.localSending = false;
    local.localFailed = true;
    await tester.pumpWidget(app());
    await tester.pump();
    expect(find.text('重试'), findsOneWidget);
    await tester.tap(find.text('重试'));
    await tester.pump();
    expect(retried, 1);
  });
}
