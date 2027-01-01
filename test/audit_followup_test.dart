import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:zchat/model/chat.dart';
import 'package:zchat/model/contact.dart';
import 'package:zchat/model/enums/chat.dart';
import 'package:zchat/model/group.dart';
import 'package:zchat/model/user.dart';
import 'package:zchat/pages/chat/widgets/chat_message.dart';
import 'package:zchat/pages/contact/contact_select.dart';
import 'package:zchat/pages/contact/group/group_notice.dart';
import 'package:zchat/stores/contact.dart';
import 'package:zchat/stores/user.dart';
import 'package:zchat/theme/app_theme.dart';
import 'package:zchat/widgets/adaptive_content.dart';
import 'package:zchat/widgets/base64_image.dart';

Widget _app(Widget child) => ScreenUtilInit(
      designSize: const Size(360, 640),
      builder: (context, _) => MaterialApp(
        theme: buildLightTheme(),
        home: child,
      ),
    );

UserContactRes _contact(String id) => UserContactRes(
      userId: id,
      contactId: id,
      contactType: 0,
      status: 1,
      createTime: 1,
      updateTime: 1,
      originName: id,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('选择联系人页：搜索框 48dp，清空按钮 48dp 且带读屏标签', (tester) async {
    Get.testMode = true;
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    final semantics = tester.ensureSemantics();
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      Get.reset();
    });
    Get.put(UserContactController()).addContact(0, _contact('Alice'));

    await tester.pumpWidget(_app(const ContactSelectPage()));
    await tester.pump();
    await tester.pump();

    expect(find.byType(TextField), findsOneWidget);
    expect(
      tester.getSize(find.byType(TextField)).height,
      greaterThanOrEqualTo(48),
    );

    await tester.enterText(find.byType(TextField), 'Ali');
    await tester.pump();
    final clear = find.bySemanticsLabel('清空搜索');
    expect(clear, findsOneWidget);
    final clearSize = tester.getSize(clear);
    expect(clearSize.width, greaterThanOrEqualTo(48));
    expect(clearSize.height, greaterThanOrEqualTo(48));

    await tester.tap(clear);
    await tester.pump(const Duration(milliseconds: 350));
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller?.text,
      isEmpty,
    );
    semantics.dispose();
  });

  testWidgets('选择联系人页：长列表惰性构建，索引可跳到末组', (tester) async {
    Get.testMode = true;
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      Get.reset();
    });
    final store = Get.put(UserContactController());
    for (final letter in ['A', 'B', 'C', 'Z']) {
      for (var i = 0; i < 40; i++) {
        store.addContact(0, _contact('$letter${i.toString().padLeft(3, '0')}'));
      }
    }

    await tester.pumpWidget(_app(const ContactSelectPage()));
    await tester.pump();
    await tester.pump();

    expect(find.byType(SliverList), findsOneWidget);
    expect(find.text('Z000'), findsNothing);
    await tester.tap(find.text('Z'));
    await tester.pumpAndSettle();
    expect(find.text('Z000'), findsOneWidget);
  });

  testWidgets('AdaptiveContent 在宽屏限制 720dp 并居中', (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    const key = ValueKey('content');
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: AdaptiveContent(child: SizedBox.expand(key: key)),
        ),
      ),
    );
    expect(tester.getSize(find.byKey(key)), const Size(720, 800));
    expect(tester.getTopLeft(find.byKey(key)), const Offset(240, 0));
  });

  testWidgets('选择联系人多选行向读屏播报选中状态', (tester) async {
    Get.testMode = true;
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      Get.reset();
    });
    Get.put(UserContactController()).addContact(0, _contact('Alice'));

    await tester.pumpWidget(
      _app(
        Builder(
          builder: (ctx) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.push(
                ctx,
                MaterialPageRoute(
                  settings: const RouteSettings(
                    arguments: {'multiSelect': true},
                  ),
                  builder: (_) => const ContactSelectPage(),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    Finder row() => find.byWidgetPredicate(
          (w) => w is Semantics && w.properties.label == 'Alice',
        );
    expect(row(), findsOneWidget);
    expect(tester.widget<Semantics>(row()).properties.selected, isFalse);
    await tester.tap(find.text('Alice'));
    await tester.pump();
    expect(tester.widget<Semantics>(row()).properties.selected, isTrue);
  });

  testWidgets('验证码图片暴露刷新语义标签', (tester) async {
    var refreshed = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildLightTheme(),
        home: Scaffold(
          body: Base64Image(
            base64String: '',
            onRefreshCaptcha: () => refreshed++,
          ),
        ),
      ),
    );
    final label = find.byWidgetPredicate(
      (w) => w is Semantics && w.properties.label == '刷新验证码',
    );
    expect(label, findsOneWidget);
    await tester.tap(label);
    expect(refreshed, 1);
  });

  testWidgets('群公告输入后完成按钮启用', (tester) async {
    Get.testMode = true;
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      Get.reset();
    });
    final user = Get.put(UserController());
    user.userInfo.value = UserInfo(
      userId: 'U1',
      email: 'a@b.c',
      nickname: 'owner',
      joinType: 0,
      gender: null,
      personDesc: null,
      createTime: 1,
      lastLoginTime: null,
      lastOffTime: null,
    );
    final group = Group(
      groupId: 'G1',
      groupName: 'testgroup',
      groupOwnerId: 'U1',
      groupNotice: 'old notice',
      joinType: 1,
      status: 0,
      createTime: 1,
    );

    await tester.pumpWidget(
      _app(
        Builder(
          builder: (ctx) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.push(
                ctx,
                MaterialPageRoute(
                  settings: RouteSettings(arguments: {'group': group}),
                  builder: (_) => const GroupNoticePage(),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    final save = find.ancestor(
      of: find.text('完成'),
      matching: find.byType(TextButton),
    );
    expect(tester.widget<TextButton>(save).onPressed, isNull);
    await tester.enterText(find.byType(TextField), 'new notice');
    await tester.pump();
    expect(tester.widget<TextButton>(save).onPressed, isNotNull);
  });

  testWidgets('图片消息加载失败的重试语义带点击动作', (tester) async {
    Get.testMode = true;
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    final handle = tester.ensureSemantics();
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      Get.reset();
    });
    Get.put(UserController());
    final message = ChatMessageRes.fromJson({
      'messageId': 1,
      'sessionId': 's1',
      'messageType': MessageTypeEnum.file.type,
      'messageContent': FileTypeEnum.image.messageContent,
      'sendUserId': 'u1',
      'sendUserNickname': 'n1',
      'sendTime': 1,
      'contactId': 'c1',
      'contactName': '',
      'contactType': 0,
      'fileId': 1,
      'fileName': 'photo.jpg',
      'fileType': FileTypeEnum.image.type,
      'fileSize': 10,
      'status': MessageStatusEnum.sent.status,
      'data': null,
    });

    await tester.pumpWidget(
      _app(
        Scaffold(
          body: ChatMessage(
            message: message,
            onShareMessage: (_, _) {},
            onVideoOrVoiceCall: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final retry = find.bySemanticsLabel('图片加载失败，点击重试');
    expect(retry, findsOneWidget);
    expect(tester.getSemantics(retry), containsSemantics(hasTapAction: true));
    handle.dispose();
  });
}
