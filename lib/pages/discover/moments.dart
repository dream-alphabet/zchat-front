import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:zchat/pages/discover/moments/moments_timeline.dart';
import 'package:zchat/stores/user.dart';

// 朋友圈首页（当前用户时间线）
class MomentsPage extends StatelessWidget {
  const MomentsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final userController = Get.find<UserController>();
    return Obx(() {
      final user = userController.userInfo.value;
      if (user == null) {
        return const Center(child: CircularProgressIndicator());
      }
      return MomentsTimelinePage(
        userId: user.userId,
        nickname: user.nickname,
        isMain: true,
      );
    });
  }
}
