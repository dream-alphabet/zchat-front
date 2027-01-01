import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:zchat/common/websocket.dart';
import 'package:zchat/stores/token.dart';
import 'package:zchat/theme/app_theme.dart';

// 全路由共享的离线/重连横幅：挂在 MaterialApp.builder 顶层，子页面也能看到
class OfflineBannerShell extends StatelessWidget {
  final Widget child;
  // 默认读全局 token；单测可注入，避免依赖安全存储插件
  final String Function()? tokenProvider;

  const OfflineBannerShell({
    super.key,
    required this.child,
    this.tokenProvider,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        socketStatusNotifier,
        tokenManager.tokenRevision,
      ]),
      builder: (context, _) {
        final status = socketStatusNotifier.value;
        // 未登录（登录/注册页）不发 WebSocket，主动关闭不应显示“网络不可用”
        final hasToken = (tokenProvider ?? tokenManager.getToken)().isNotEmpty;
        final offline = hasToken &&
            (status == SocketStatus.socketStatusFailed ||
                status == SocketStatus.socketStatusClosed);
        if (!offline) return child;
        final palette = AppPalette.of(context);
        final mq = MediaQuery.of(context);
        return Column(
          children: [
            Semantics(
              liveRegion: true,
              child: Container(
                width: double.infinity,
                color: palette.pinnedRow,
                padding: EdgeInsets.only(top: mq.padding.top),
                child: Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: 16.w,
                    vertical: 6.h,
                  ),
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(color: palette.divider, width: 0.5),
                    ),
                  ),
                  child: Row(
                    spacing: 6.w,
                    children: [
                      Icon(
                        Icons.wifi_off_rounded,
                        size: 14.w,
                        color: palette.dangerText,
                      ),
                      Expanded(
                        child: Text(
                          '网络不可用，正在重连…',
                          style: Theme.of(context).textTheme.labelMedium!.copyWith(
                            color: palette.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            // 状态栏区域已被横幅占用，子页面不再重复加顶部安全区
            Expanded(
              child: MediaQuery(
                data: mq.removePadding(removeTop: true),
                child: child,
              ),
            ),
          ],
        );
      },
    );
  }
}
