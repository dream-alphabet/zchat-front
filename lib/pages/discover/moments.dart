import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:zchat/pages/discover/moments/moments_timeline.dart';
import 'package:zchat/stores/user.dart';
import 'package:zchat/widgets/chat_blank.dart';

// 朋友圈首页（当前用户时间线）
class MomentsPage extends StatelessWidget {
  const MomentsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final userController = Get.find<UserController>();
    return Obx(() {
      final user = userController.userInfo.value;
      if (user == null) {
        if (userController.loadFailed.value && !userController.loading.value) {
          return Scaffold(
            body: Center(
              child: ChatBlank(
                msg: '用户信息加载失败\n请检查网络后重试',
                actionText: '重试',
                onAction: () async {
                  try {
                    await userController.getUserInfo();
                  } catch (_) {
                    // 请求层已提示，保留错误态等待再次重试
                  }
                },
              ),
            ),
          );
        }
        return const Scaffold(
          body: Center(child: CircularProgressIndicator()),
        );
      }
      return MomentsTimelinePage(
        userId: user.userId,
        nickname: user.nickname,
        isMain: true,
      );
    });
  }
}
