import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zchat/theme/app_theme.dart';
import 'package:zchat/common/websocket.dart';
import 'package:zchat/pages/contact/group/group_qrcode.dart';
import 'package:zchat/stores/token.dart';
import 'package:zchat/widgets/app_menu.dart';
import 'package:zchat/widgets/base64_image.dart';
import 'package:zchat/widgets/offline_banner.dart';
import 'package:zchat/widgets/qrcode.dart';
import 'package:zchat/widgets/unsaved_changes_guard.dart';

double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('开关关闭态轨道与白面/白色滑块/深色面均达到 3:1', () {
    for (final bg in [
      AppColors.surface,
      AppColors.pageBg,
      Colors.white,
    ]) {
      expect(
        _contrast(AppColors.switchOffLight, bg),
        greaterThanOrEqualTo(3.0),
      );
    }
    expect(
      _contrast(AppColors.switchOffDark, AppColors.surfaceDark),
      greaterThanOrEqualTo(3.0),
    );
    expect(
      _contrast(AppColors.switchOffDark, Colors.white),
      greaterThanOrEqualTo(3.0),
    );
  });

  testWidgets('AppMenu 按系统返回关闭且底层页面保留', (tester) async {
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
            body: Builder(
              builder: (context) => Center(
                child: TextButton(
                  onPressed: () {
                    showAppMenu(context, const Offset(100, 100), [
                      AppMenuItem(label: '选项A', onTap: () {}),
                    ]);
                  },
                  child: const Text('打开菜单'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('打开菜单'));
    await tester.pumpAndSettle();
    expect(find.text('选项A'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('选项A'), findsNothing);
    expect(find.text('打开菜单'), findsOneWidget);
  });

  testWidgets('未保存保护：系统返回先确认，可继续编辑或放弃', (tester) async {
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
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => UnsavedChangesPopScope(
                        isDirty: () => true,
                        child: Scaffold(
                          appBar: AppBar(title: const Text('编辑页')),
                          body: const Text('内容'),
                        ),
                      ),
                    ),
                  ),
                  child: const Text('进入编辑'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('进入编辑'));
    await tester.pumpAndSettle();
    expect(find.text('编辑页'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('放弃未保存的修改？'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.text('编辑页'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('放弃修改'));
    await tester.pumpAndSettle();
    expect(find.text('进入编辑'), findsOneWidget);
  });

  testWidgets('合法 base64 但不是图片字节时显示刷新占位', (tester) async {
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
              base64String: base64Encode([1, 2, 3, 4]),
              onRefreshCaptcha: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('点击刷新'), findsOneWidget);
  });

  testWidgets('离线横幅只在已登录时显示，登出后的登录页不误显', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      socketStatusNotifier.value = SocketStatus.socketStatusConnecting;
    });
    socketStatusNotifier.value = SocketStatus.socketStatusFailed;
    var loggedIn = true;
    late StateSetter setOuterState;
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(360, 640),
        builder: (context, child) => MaterialApp(
          theme: buildLightTheme(),
          home: StatefulBuilder(
            builder: (context, setState) {
              setOuterState = setState;
              return OfflineBannerShell(
                tokenProvider: () => loggedIn ? 'test-token' : '',
                child: Scaffold(body: Center(child: Text('页面内容'))),
              );
            },
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('网络不可用，正在重连…'), findsOneWidget);

    loggedIn = false;
    setOuterState(() {});
    await tester.pump();
    expect(find.text('网络不可用，正在重连…'), findsNothing);
    expect(find.text('页面内容'), findsOneWidget);
  });

  testWidgets('离线横幅在 token 清空后立即消失（socket 状态不变）', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      socketStatusNotifier.value = SocketStatus.socketStatusConnecting;
    });
    await tester.runAsync(() => tokenManager.setToken('test-token'));
    socketStatusNotifier.value = SocketStatus.socketStatusClosed;
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(360, 640),
        builder: (context, child) => MaterialApp(
          theme: buildLightTheme(),
          home: OfflineBannerShell(
            child: Scaffold(body: Center(child: Text('页面内容'))),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('网络不可用，正在重连…'), findsOneWidget);

    await tester.runAsync(() => tokenManager.removeToken());
    await tester.pump();
    expect(find.text('网络不可用，正在重连…'), findsNothing);
    expect(find.text('页面内容'), findsOneWidget);
  });

  testWidgets('离线横幅可点击查看帮助', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    var tapped = false;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      socketStatusNotifier.value = SocketStatus.socketStatusConnecting;
    });
    socketStatusNotifier.value = SocketStatus.socketStatusFailed;
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(360, 640),
        builder: (context, child) => MaterialApp(
          theme: buildLightTheme(),
          home: OfflineBannerShell(
            tokenProvider: () => 'test-token',
            onHelpTap: () => tapped = true,
            child: const Scaffold(body: Center(child: Text('页面内容'))),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('查看帮助'), findsOneWidget);

    await tester.tap(find.text('查看帮助'));
    expect(tapped, isTrue);
  });

  testWidgets('群二维码页在群信息为空时不渲染空二维码', (tester) async {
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
          theme: buildLightTheme(),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    settings: const RouteSettings(arguments: {'group': null}),
                    builder: (_) => const GroupQrcodePage(),
                  ),
                ),
                child: const Text('打开二维码'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开二维码'));
    await tester.pumpAndSettle();
    expect(find.text('群信息不可用，请返回重试'), findsOneWidget);
    expect(find.textContaining('群聊：'), findsNothing);
    expect(find.byType(Qrcode), findsNothing);
    expect(find.text('保存图片'), findsNothing);
  });
}
