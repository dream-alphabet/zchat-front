import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:zchat/model/contact.dart';
import 'package:zchat/model/moments.dart';
import 'package:zchat/pages/contact/contact.dart';
import 'package:zchat/stores/contact.dart';
import 'package:zchat/stores/message.dart';
import 'package:zchat/stores/session.dart';
import 'package:zchat/stores/user.dart';
import 'package:zchat/widgets/app_menu.dart';
import 'package:zchat/widgets/moments_post_card.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('computeAppMenuOffset', () {
    test('靠近屏幕右下角时菜单仍完整留在屏幕内', () {
      const screen = Size(360, 640);
      final offset = computeAppMenuOffset(
        position: const Offset(340, 600),
        screenSize: screen,
        menuWidth: 190,
        menuHeight: 96,
      );
      expect(offset.dx, 360 - 190 - 8);
      expect(offset.dy, 640 - 96 - 8);
      expect(offset.dx + 190 <= screen.width - 8, isTrue);
      expect(offset.dy + 96 <= screen.height - 8, isTrue);
    });

    test('位置充足时直接落在点击点下方', () {
      final offset = computeAppMenuOffset(
        position: const Offset(10, 20),
        screenSize: const Size(360, 640),
        menuWidth: 100,
        menuHeight: 96,
      );
      expect(offset, const Offset(10, 26));
    });
  });

  testWidgets('通讯录索引栏可跳到远处分组，联系人变更后仍可跳转', (tester) async {
    Get.testMode = true;
    const pathChannel = MethodChannel('plugins.flutter.io/path_provider');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      pathChannel,
      (call) async => Directory.systemTemp.createTempSync('zchat_test_').path,
    );
    final sessionStore = Get.put(ChatSessionStore());
    final contactStore = Get.put(UserContactController());
    Get.put(UserController());
    Get.put(MessageController());

    UserContactRes contact(String id, String name) => UserContactRes(
          userId: 'U$id',
          contactId: 'C$id',
          contactType: 0,
          status: 1,
          createTime: 1,
          updateTime: 1,
          originName: name,
        );
    for (var i = 0; i < 30; i++) {
      contactStore.addContact(0, contact('A$i', 'A$i 联系人'));
    }
    contactStore.addContact(0, contact('Z', 'Zoe'));

    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(360, 640),
        builder: (context, child) => const MaterialApp(home: ContactPage()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // 懒加载：首屏之外的联系人行不应被一次性构建
    expect(find.text('A29 联系人'), findsNothing);
    expect(tester.takeException(), isNull);

    final scrollable =
        tester.state<ScrollableState>(find.byType(Scrollable).first);
    expect(scrollable.position.pixels, 0);

    // 列表很长，Z 组在首屏之外；点索引栏 Z 应能滚动过去
    await tester.tap(find.text('Z').last);
    await tester.pumpAndSettle();
    expect(scrollable.position.pixels, greaterThan(0));

    // 联系人列表变化后回到顶部，再点 Z 仍能跳转
    scrollable.position.jumpTo(0);
    await tester.pump();
    contactStore.addContact(0, contact('B', 'Bob'));
    await tester.pump();
    await tester.tap(find.text('Z').last);
    await tester.pumpAndSettle();
    expect(scrollable.position.pixels, greaterThan(0));

    expect(sessionStore.sessionList, isEmpty);
    Get.reset();
  });

  testWidgets('通讯录分隔线按展示顺序计算，最后一行不画', (tester) async {
    Get.testMode = true;
    const pathChannel = MethodChannel('plugins.flutter.io/path_provider');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      pathChannel,
      (call) async => Directory.systemTemp.createTempSync('zchat_test_').path,
    );
    Get.put(ChatSessionStore());
    final contactStore = Get.put(UserContactController());
    Get.put(UserController());
    Get.put(MessageController());

    UserContactRes contact(String id, String name) => UserContactRes(
          userId: 'U$id',
          contactId: 'C$id',
          contactType: 0,
          status: 1,
          createTime: 1,
          updateTime: 1,
          originName: name,
        );
    // 原列表顺序与分组后的展示顺序不同：展示为 李四(L) 在前、张三(Z) 在后
    contactStore.addContact(0, contact('1', '张三'));
    contactStore.addContact(0, contact('2', '李四'));

    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(360, 640),
        builder: (context, child) => const MaterialApp(home: ContactPage()),
      ),
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(hasBottomDivider(tester, '李四'), isTrue);
    expect(hasBottomDivider(tester, '张三'), isFalse);
    Get.reset();
  });

  testWidgets('朋友圈卡片构建不再触发 Container color+decoration 断言', (tester) async {
    Get.testMode = true;
    Get.put(UserController());
    Get.put(UserContactController());
    final post = MomentsPostItem(
      postId: 1,
      userId: 'U1',
      nickname: '张三',
      content: 'hello',
      visibleType: 0,
      createTime: DateTime.now().toIso8601String(),
      liked: false,
      mediaList: [],
      likeList: [],
      commentList: [],
    );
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
            body: SingleChildScrollView(
              child: MomentsPostCard(post: post),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('hello'), findsOneWidget);
    Get.reset();
  });
}

// 联系人行文字最近的 Container 是否有底部分隔线
bool hasBottomDivider(WidgetTester tester, String name) {
  Container? container;
  tester.element(find.text(name)).visitAncestorElements((ancestor) {
    final widget = ancestor.widget;
    if (widget is Container) {
      container = widget;
      return false;
    }
    return true;
  });
  final decoration = container?.decoration;
  if (decoration is! BoxDecoration) return false;
  final border = decoration.border;
  return border is Border && border.bottom.style != BorderStyle.none;
}
