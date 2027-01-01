import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:zchat/common/constants.dart';
import 'package:zchat/stores/token.dart';

// 头像修改全局监听
class AvatarGlobal {
  static final Map<String, ValueNotifier<int>> _versionNotifiers = {};

  // 获取对应的监听
  static ValueNotifier<int> getNotifier(String contactId) {
    return _versionNotifiers.putIfAbsent(
      contactId,
      () => ValueNotifier<int>(0),
    );
  }

  static Future<void> refresh(String contactId) async {
    await NetworkImage(
      '${GlobalConstants.avatarUrl}/$contactId.jpg',
      headers: tokenManager.authHeaders,
    ).evict();
    getNotifier(contactId).value++; // 触发监听
  }

  // 退出登录时清理，避免版本监听表随历史联系人持续增长
  static void clear() {
    _versionNotifiers.clear();
  }
}

// 联系人(用户/群聊)头像组件
class ContactAvatar extends StatelessWidget {
  final String contactId;
  final int size;
  // 头像形状，默认圆形
  final BoxShape shape;

  const ContactAvatar({
    super.key,
    required this.contactId,
    this.size = 40,
    this.shape = .circle,
  });

  @override
  Widget build(BuildContext context) {
    // 计算cacheSize, 让flutter不需要在内存中保存全分辨率的大图
    final cacheSize = (size.w * MediaQuery.devicePixelRatioOf(context)).round();
    final hasAvatar = contactId.isNotEmpty && contactId != '-1';
    return ValueListenableBuilder(
      valueListenable: AvatarGlobal.getNotifier(contactId),
      builder: (ctx, version, child) {
        return ClipRRect(
          borderRadius: .circular(
            shape == BoxShape.circle ? (size / 2).r : 5.r,
          ),
          clipBehavior: Clip.antiAlias,
          child: hasAvatar
              ? Image.network(
                  '${GlobalConstants.avatarUrl}/$contactId.jpg',
                  headers: tokenManager.authHeaders,
                  key: ValueKey('avatar_$contactId$version'),
                  width: size.w,
                  height: size.w,
                  cacheWidth: cacheSize,
                  cacheHeight: cacheSize,
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stackTrace) {
                    // 用户头像显示失败，使用默认头像
                    return Image.asset(
                      GlobalConstants.defaultAvatar,
                      key: ValueKey('avatar_$contactId$version'),
                      width: size.w,
                      height: size.w,
                    );
                  },
                )
              : Image.asset(
                  GlobalConstants.defaultAvatar,
                  key: ValueKey('avatar_$contactId$version'),
                  width: size.w,
                  height: size.w,
                  fit: BoxFit.cover,
                ),
        );
      },
    );
  }
}
