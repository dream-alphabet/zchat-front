import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zchat/theme/app_theme.dart';
import 'package:zchat/widgets/contact_index_rail.dart';
import 'package:zchat/widgets/header_save_button.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('HeaderSaveButton：busy 时禁用并转圈，空闲时点击触发保存', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    var saved = 0;
    var busy = true;
    late StateSetter setOuterState;
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(360, 640),
        builder: (context, child) => MaterialApp(
          theme: buildLightTheme(),
          home: StatefulBuilder(
            builder: (context, setState) {
              setOuterState = setState;
              return Scaffold(
                body: HeaderSaveButton(
                  busy: busy,
                  onPressed: () => saved++,
                ),
              );
            },
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.tap(find.byType(HeaderSaveButton));
    await tester.pump();
    expect(saved, 0);

    busy = false;
    setOuterState(() {});
    await tester.pump();
    expect(find.text('完成'), findsOneWidget);
    await tester.tap(find.text('完成'));
    await tester.pump();
    expect(saved, 1);
  });

  testWidgets('ContactIndexRail 只渲染存在分组，点击字母直接定位', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    final selected = <String>[];
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(360, 640),
        builder: (context, child) => MaterialApp(
          theme: buildLightTheme(),
          home: Scaffold(
            body: Center(
              child: ContactIndexRail(
                letters: const ['A', 'Z'],
                onSelect: selected.add,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('A'), findsOneWidget);
    expect(find.text('Z'), findsOneWidget);
    expect(find.text('B'), findsNothing);

    await tester.tap(find.text('A'));
    await tester.pump();
    expect(selected, ['A']);
    expect(find.text('按字母快速定位'), findsNothing);
  });
}
