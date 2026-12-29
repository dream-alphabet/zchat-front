import 'package:flutter/material.dart';
import 'package:zchat/pages/discover/moments/moments_timeline.dart';

// 用户朋友圈页面（查看自己或好友的动态）
class MomentsUserPage extends StatelessWidget {
  const MomentsUserPage({super.key});

  @override
  Widget build(BuildContext context) {
    final params =
        ModalRoute.of(context)?.settings.arguments as Map<String, dynamic>?;
    return MomentsTimelinePage(
      userId: params?['userId'] ?? '',
      nickname: params?['nickname'] ?? '',
    );
  }
}
