import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:zchat/model/chat.dart';
import 'package:zchat/model/contact.dart';
import 'package:zchat/model/enums/chat.dart';
import 'package:zchat/common/constants.dart';
import 'package:zchat/pages/chat/widgets/chat_message.dart';
import 'package:zchat/pages/discover/moments/publish.dart';
import 'package:zchat/stores/contact.dart';
import 'package:zchat/stores/user.dart';
import 'package:zchat/theme/app_theme.dart';

Widget _app(Widget child, {RouteFactory? onGenerateRoute}) => ScreenUtilInit(
      designSize: const Size(360, 640),
      builder: (context, _) => MaterialApp(
        theme: buildLightTheme(),
        home: child,
        onGenerateRoute: onGenerateRoute,
      ),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('发布页：顶栏不在滚动容器里，谁可以看弹层带说明与选中对勾', (tester) async {
    Get.testMode = true;
    Get.put(UserContactController());
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      Get.reset();
    });
    await tester.pumpWidget(_app(const MomentsPublishPage()));
    await tester.pump();

    // 顶栏固定：不在任何 Scrollable 内
    expect(
      find.ancestor(
        of: find.text('发表动态'),
        matching: find.byType(Scrollable),
      ),
      findsNothing,
    );

    await tester.tap(find.text('谁可以看'));
    await tester.pumpAndSettle();
    expect(find.text('所有人可见'), findsOneWidget);
    expect(find.text('选中的朋友可见'), findsOneWidget);
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);

    await tester.tap(find.text('部分可见'));
    await tester.pumpAndSettle();
    expect(find.text('选择联系人'), findsOneWidget);
  });

  testWidgets('发送失败重试：命中区至少 48×48dp 且可点击重试', (tester) async {
    Get.testMode = true;
    Get.put(UserController());
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    final handle = tester.ensureSemantics();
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
    local.localSending = false;
    local.localFailed = true;

    await tester.pumpWidget(
      _app(
        Scaffold(
          body: ChatMessage(
            message: local,
            onShareMessage: (_, _) {},
            onVideoOrVoiceCall: (_) {},
            onRetry: () => retried++,
          ),
        ),
      ),
    );
    await tester.pump();

    final retry = find.bySemanticsLabel('发送失败，点击重试');
    expect(retry, findsOneWidget);
    final size = tester.getSize(retry);
    expect(size.width, greaterThanOrEqualTo(48));
    expect(size.height, greaterThanOrEqualTo(48));

    await tester.tap(retry);
    await tester.pump();
    expect(retried, 1);
    handle.dispose();
  });

  testWidgets('发布页：切换可见类型后清空已选联系人', (tester) async {
    Get.testMode = true;
    final contacts = Get.put(UserContactController());
    contacts.userList.add(UserContactRes(
      userId: 'U1',
      contactId: 'F1',
      contactType: 0,
      status: 1,
      createTime: 0,
      updateTime: 0,
      originName: 'Friend',
    ));
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      Get.reset();
    });
    await tester.pumpWidget(_app(
      const MomentsPublishPage(),
      onGenerateRoute: (settings) {
        if (settings.name == RoutePath.contactSelect) {
          return MaterialPageRoute(
            builder: (ctx) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.pop(ctx, ['F1']),
                child: const Text('pick'),
              ),
            ),
          );
        }
        return null;
      },
    ));
    await tester.pump();

    await tester.tap(find.text('谁可以看'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('部分可见'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('选择联系人'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('pick'));
    await tester.pumpAndSettle();
    expect(find.text('Friend'), findsOneWidget);

    await tester.tap(find.text('谁可以看'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('公开'));
    await tester.pumpAndSettle();
    expect(find.text('Friend'), findsNothing);

    await tester.tap(find.text('谁可以看'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('部分可见'));
    await tester.pumpAndSettle();
    expect(find.text('Friend'), findsNothing);
    expect(find.text('选择联系人'), findsOneWidget);
  });
}
