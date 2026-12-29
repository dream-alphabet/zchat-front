import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zchat/widgets/modal.dart';

void main() {
  testWidgets('点击底部菜单项后自动关闭弹层并执行回调', (tester) async {
    var tapped = false;
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(360, 640),
        builder: (context, child) => MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => TextButton(
                onPressed: () {
                  showMyBottomSheet(ctx, [
                    SheetItem('测试项', () => tapped = true),
                  ]);
                },
                child: const Text('打开'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();
    expect(find.text('测试项'), findsOneWidget);

    await tester.tap(find.text('测试项'));
    await tester.pumpAndSettle();

    expect(tapped, isTrue);
    expect(find.text('测试项'), findsNothing);
  });
}
