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
  final VoidCallback? onHelpTap;

  const OfflineBannerShell({
    super.key,
    required this.child,
    this.tokenProvider,
    this.onHelpTap,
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
        final helpTap = onHelpTap;
        return Column(
          children: [
            Semantics(
              button: helpTap != null,
              label: helpTap == null
                  ? '网络不可用，正在重连…'
                  : '网络不可用，正在重连，点击查看帮助',
              excludeSemantics: true,
              onTap: helpTap,
              liveRegion: true,
              child: SizedBox(
                width: double.infinity,
                child: Material(
                  color: palette.pinnedRow,
                  child: InkWell(
                    onTap: helpTap,
                    child: Padding(
                      padding: EdgeInsets.only(top: mq.padding.top),
                      child: Container(
                        constraints: BoxConstraints(minHeight: 48.h),
                        padding: EdgeInsets.symmetric(horizontal: 16.w),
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
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.labelMedium!.copyWith(
                                  color: palette.textSecondary,
                                ),
                              ),
                            ),
                            if (helpTap != null) ...[
                              Text(
                                '查看帮助',
                                style: Theme.of(context).textTheme.labelMedium!.copyWith(
                                  color: palette.link,
                                ),
                              ),
                              Icon(
                                Icons.chevron_right_rounded,
                                size: 18.w,
                                color: palette.arrowRight,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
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
