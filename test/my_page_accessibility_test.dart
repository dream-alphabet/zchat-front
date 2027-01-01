import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:zchat/model/user.dart';
import 'package:zchat/pages/my/my.dart';
import 'package:zchat/stores/user.dart';
import 'package:zchat/theme/app_theme.dart';

void main() {
  testWidgets('200% 字号下“我的”页验证开关行不溢出', (tester) async {
    Get.testMode = true;
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      Get.reset();
    });
    final userController = Get.put(UserController());
    userController.userInfo.value = UserInfo(
      userId: 'U1',
      email: 'emuuser01@zchat.com',
      nickname: 'emuuser01',
      joinType: 1,
      gender: null,
      personDesc: null,
      createTime: 0,
      lastLoginTime: null,
      lastOffTime: null,
    );

    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(360, 640),
        builder: (context, _) => MaterialApp(
          theme: buildLightTheme(),
          home: const MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(2.0)),
            child: MyPage(),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text('加我为朋友时需要验证'), findsOneWidget);
    final emailText =
        tester.widget<Text>(find.text('emuuser01@zchat.com'));
    expect(emailText.maxLines, 1);
    expect(emailText.overflow, TextOverflow.ellipsis);
  });
}
