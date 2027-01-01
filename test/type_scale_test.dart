import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zchat/theme/app_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Material 类型阶角色与 DESIGN 字号阶梯一致', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    late TextTheme textTheme;
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(360, 640),
        builder: (context, _) => MaterialApp(
          theme: buildLightTheme(),
          home: Builder(
            builder: (context) {
              textTheme = Theme.of(context).textTheme;
              return const SizedBox();
            },
          ),
        ),
      ),
    );

    final expected = <String, (double, FontWeight)>{
      'headlineSmall': (20, FontWeight.w700),
      'titleLarge': (18, FontWeight.w600),
      'titleMedium': (16, FontWeight.w600),
      'titleSmall': (15, FontWeight.w600),
      'bodyLarge': (16, FontWeight.w400),
      'bodyMedium': (15, FontWeight.w400),
      'bodySmall': (13, FontWeight.w400),
      'labelLarge': (15, FontWeight.w600),
      'labelMedium': (12, FontWeight.w400),
      'labelSmall': (11, FontWeight.w400),
    };
    final actual = <String, TextStyle?>{
      'headlineSmall': textTheme.headlineSmall,
      'titleLarge': textTheme.titleLarge,
      'titleMedium': textTheme.titleMedium,
      'titleSmall': textTheme.titleSmall,
      'bodyLarge': textTheme.bodyLarge,
      'bodyMedium': textTheme.bodyMedium,
      'bodySmall': textTheme.bodySmall,
      'labelLarge': textTheme.labelLarge,
      'labelMedium': textTheme.labelMedium,
      'labelSmall': textTheme.labelSmall,
    };
    for (final entry in expected.entries) {
      expect(
        actual[entry.key]?.fontSize,
        closeTo(entry.value.$1, 0.01),
        reason: '${entry.key} 字号',
      );
      expect(
        actual[entry.key]?.fontWeight,
        entry.value.$2,
        reason: '${entry.key} 字重',
      );
    }
  });

  test('页面样式统一从 textTheme 取字号（app_theme 定义为唯一例外）', () {
    final offenders = <String>[];
    for (final entity in Directory('lib').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final path = entity.path.replaceAll(r'\', '/');
      if (path.endsWith('lib/theme/app_theme.dart')) continue;
      if (RegExp(r'fontSize\s*:').hasMatch(entity.readAsStringSync())) {
        offenders.add(path);
      }
    }
    expect(offenders, isEmpty, reason: '发现内联 fontSize：$offenders');
  });
}
