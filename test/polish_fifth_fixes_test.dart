import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:zchat/common/constants.dart';
import 'package:zchat/model/chat.dart';
import 'package:zchat/model/enums/chat.dart';
import 'package:zchat/pages/chat/widgets/chat_message.dart';
import 'package:zchat/pages/discover/moments/moments_timeline.dart';
import 'package:zchat/model/user.dart';
import 'package:zchat/stores/user.dart';
import 'package:zchat/theme/app_theme.dart';
import 'package:zchat/widgets/header_save_button.dart';
import 'package:zchat/widgets/page_header.dart';

Widget _app(Widget child) => ScreenUtilInit(
      designSize: const Size(360, 640),
      builder: (context, _) => MaterialApp(
        theme: buildLightTheme(),
        home: Scaffold(body: child),
      ),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('HeaderSaveButton：未改动（enabled=false）时置灰不可点', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    var saved = 0;
    await tester.pumpWidget(
      _app(HeaderSaveButton(busy: false, enabled: false, onPressed: () => saved++)),
    );
    await tester.pump();
    await tester.tap(find.byType(HeaderSaveButton), warnIfMissed: false);
    await tester.pump();
    expect(saved, 0);

    await tester.pumpWidget(
      _app(HeaderSaveButton(busy: false, onPressed: () => saved++)),
    );
    await tester.pump();
    await tester.tap(find.text('完成'));
    await tester.pump();
    expect(saved, 1);
  });

  testWidgets('PageHeader：长标题在右侧动作前省略且不重叠，短标题（两个动作）仍居中', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    const longTitle = '这是一个很长很长需要省略的会话名称用来验证不会压到图标下面去';
    Widget header(String title) => PageHeader(
          title: title,
          showLeftBackIcon: true,
          showRightIcon: true,
          rightIconList: const [
            SizedBox(
              key: ValueKey('action0'),
              width: 48,
              height: 48,
              child: Icon(Icons.checklist_rounded),
            ),
            SizedBox(
              key: ValueKey('action1'),
              width: 48,
              height: 48,
              child: Icon(Icons.phone_outlined),
            ),
            SizedBox(
              key: ValueKey('action2'),
              width: 48,
              height: 48,
              child: Icon(Icons.info_outline_rounded),
            ),
          ],
        );

    await tester.pumpWidget(_app(header(longTitle)));
    await tester.pump();
    final titleRect = tester.getRect(find.text(longTitle));
    final firstAction = tester.getRect(find.byKey(const ValueKey('action0')));
    final lastAction = tester.getRect(find.byKey(const ValueKey('action2')));
    expect(titleRect.right, lessThanOrEqualTo(firstAction.left));
    expect(lastAction.right, lessThanOrEqualTo(360));

    await tester.pumpWidget(
      _app(
        const PageHeader(
          title: '会话',
          showLeftBackIcon: true,
          showRightIcon: true,
          rightIconList: [
            SizedBox(width: 48, height: 48, child: Icon(Icons.phone_outlined)),
            SizedBox(
              width: 48,
              height: 48,
              child: Icon(Icons.info_outline_rounded),
            ),
          ],
        ),
      ),
    );
    await tester.pump();
    final shortCenter = tester.getCenter(find.text('会话'));
    expect(shortCenter.dx, closeTo(180, 1.0));
  });

  testWidgets('多选消息：勾选可点、热区 48dp，且语义含选中状态', (tester) async {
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

    var selected = false;
    final msg = ChatMessageRes(
      messageId: 1,
      sessionId: 's1',
      messageType: MessageTypeEnum.text.type,
      messageContent: '你好',
      sendUserId: 'u1',
      sendUserNickname: '小明',
      sendTime: DateTime.now().millisecondsSinceEpoch,
      contactId: 'c1',
      contactName: '小明',
      contactType: 0,
      fileId: null,
      fileName: null,
      fileType: null,
      fileSize: null,
      status: MessageStatusEnum.sent.status,
      data: null,
    );
    await tester.pumpWidget(
      _app(
        StatefulBuilder(
          builder: (context, setState) => ChatMessage(
            message: msg,
            onShareMessage: (_, _) {},
            onVideoOrVoiceCall: (_) {},
            multiSelectMode: true,
            selected: selected,
            onSelectTap: () => setState(() => selected = !selected),
          ),
        ),
      ),
    );
    await tester.pump();

    final checkbox = find.bySemanticsLabel('消息：你好');
    expect(checkbox, findsOneWidget);
    expect(
      tester.getSemantics(checkbox),
      containsSemantics(
        label: '消息：你好',
        isButton: true,
        isSelected: false,
        isLiveRegion: true,
        hasTapAction: true,
      ),
    );
    expect(tester.getSize(checkbox).width, greaterThanOrEqualTo(48));

    await tester.tap(checkbox);
    await tester.pump();
    expect(selected, isTrue);
    expect(
      tester.getSemantics(checkbox),
      containsSemantics(label: '消息：你好', isSelected: true),
    );
    handle.dispose();
  });

  testWidgets('多选模式下自己的消息勾选框也在最左侧', (tester) async {
    Get.testMode = true;
    final userController = Get.put(UserController());
    userController.userInfo.value = UserInfo(
      userId: 'u1',
      email: 'me@test.local',
      nickname: 'me',
      joinType: 1,
      gender: null,
      personDesc: null,
      createTime: 1,
      lastLoginTime: null,
      lastOffTime: null,
    );
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    final handle = tester.ensureSemantics();
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      Get.reset();
    });

    final msg = ChatMessageRes(
      messageId: 1,
      sessionId: 's1',
      messageType: MessageTypeEnum.text.type,
      messageContent: '我的消息' * 20,
      sendUserId: 'u1',
      sendUserNickname: 'me',
      sendTime: DateTime.now().millisecondsSinceEpoch,
      contactId: 'c1',
      contactName: '小明',
      contactType: 0,
      fileId: null,
      fileName: null,
      fileType: null,
      fileSize: null,
      status: MessageStatusEnum.sent.status,
      data: null,
    );
    await tester.pumpWidget(
      _app(
        ChatMessage(
          message: msg,
          onShareMessage: (_, _) {},
          onVideoOrVoiceCall: (_) {},
          multiSelectMode: true,
          selected: false,
          onSelectTap: () {},
        ),
      ),
    );
    await tester.pump();

    final checkbox = find.bySemanticsLabel(RegExp('^消息：'));
    expect(checkbox, findsOneWidget);
    // 行内边距约 12，勾选框应在最左侧，而不是跑到气泡右边
    expect(tester.getTopLeft(checkbox).dx, lessThan(50));
    handle.dispose();
  });

  test('PrimaryButton 拒绝低于 48dp 的高度', () {
    expect(
      () => PrimaryButton(text: '发表', height: 36, onPressed: () {}),
      throwsAssertionError,
    );
  });

  testWidgets('我的朋友圈入口在封面昵称，点开进入个人朋友圈', (tester) async {
    Get.testMode = true;
    Get.put(UserController());
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      Get.reset();
    });
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(360, 640),
        builder: (context, _) => MaterialApp(
          theme: buildLightTheme(),
          routes: {
            RoutePath.momentsUser: (_) =>
                const Scaffold(body: Text('MY_MOMENTS_ROUTE')),
          },
          home: const MomentsTimelinePage(
            userId: '',
            nickname: 'tester02',
            isMain: true,
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('轻触更换背景'), findsOneWidget);
    await tester.tap(find.text('tester02'));
    await tester.pumpAndSettle();
    expect(find.text('MY_MOMENTS_ROUTE'), findsOneWidget);
  });
}
