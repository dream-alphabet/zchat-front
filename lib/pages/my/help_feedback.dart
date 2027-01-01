import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:zchat/common/constants.dart';
import 'package:zchat/common/toast.dart';
import 'package:zchat/common/websocket.dart';
import 'package:zchat/theme/app_theme.dart';
import 'package:zchat/widgets/page_header.dart';

// 帮助与反馈：常见连接问题 + 当前服务器/连接状态
class HelpFeedbackPage extends StatelessWidget {
  const HelpFeedbackPage({super.key});

  String _statusText(SocketStatus status) {
    switch (status) {
      case SocketStatus.socketStatusConnected:
        return '已连接';
      case SocketStatus.socketStatusConnecting:
        return '连接中…';
      case SocketStatus.socketStatusFailed:
        return '连接失败，正在重连…';
      case SocketStatus.socketStatusClosed:
        return '已断开，正在重连…';
    }
  }

  Future<void> _copyDiagnostics() async {
    final text =
        '服务器：${GlobalConstants.host}\n连接状态：${_statusText(socketStatusNotifier.value)}';
    await Clipboard.setData(ClipboardData(text: text));
    ToastUtils.showGlobalToast(msg: '诊断信息已复制');
  }

  Widget _card(BuildContext context, String title, List<Widget> children) {
    final palette = AppPalette.of(context);
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(16.w),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg.r),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 10.h,
        children: [
          Text(
            title,
            style: Theme.of(context).textTheme.titleSmall!.copyWith(
              color: palette.textPrimary,
            ),
          ),
          ...children,
        ],
      ),
    );
  }

  Widget _row(
    BuildContext context,
    String label,
    String value, {
    Color? valueColor,
  }) {
    final palette = AppPalette.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 12.w,
      children: [
        SizedBox(
          width: 68.w,
          child: Text(
            label,
            style: Theme.of(context).textTheme.bodySmall!.copyWith(
              color: palette.textSecondary,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: Theme.of(context).textTheme.bodySmall!.copyWith(
              color: valueColor ?? palette.textPrimary,
            ),
          ),
        ),
      ],
    );
  }

  Widget _faq(BuildContext context, String title, String body) {
    final palette = AppPalette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 4.h,
      children: [
        Text(
          title,
          style: Theme.of(context).textTheme.bodySmall!.copyWith(
            color: palette.textPrimary,
            fontWeight: FontWeight.w500,
          ),
        ),
        Text(
          body,
          style: Theme.of(context).textTheme.bodySmall!.copyWith(
            height: 1.5,
            color: palette.textSecondary,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return Scaffold(
      backgroundColor: palette.pageBg,
      body: SafeArea(
        child: Column(
          children: [
            PageHeader(
              title: '帮助',
              showLeftBackIcon: true,
              showRightIcon: false,
            ),
            Expanded(
              child: ListView(
                padding: EdgeInsets.all(16.w),
                children: [
                  _card(context, '连接诊断', [
                    _row(context, '服务器', GlobalConstants.host),
                    ValueListenableBuilder<SocketStatus>(
                      valueListenable: socketStatusNotifier,
                      builder: (context, status, _) {
                        final connected =
                            status == SocketStatus.socketStatusConnected;
                        final p = AppPalette.of(context);
                        return _row(
                          context,
                          '连接状态',
                          _statusText(status),
                          valueColor: connected ? p.textSecondary : p.dangerText,
                        );
                      },
                    ),
                  ]),
                  SizedBox(height: 12.h),
                  _card(context, '常见问题', [
                    _faq(
                      context,
                      '消息发不出去或收不到',
                      '先确认手机网络可用；如果其它应用正常，可能是服务暂时连不上。网络恢复后会自动重连并同步消息。',
                    ),
                    _faq(
                      context,
                      '语音或视频通话打不开',
                      '请确认双方网络正常；如果一直打不开，请联系为你提供此应用的人检查通话服务。',
                    ),
                    _faq(
                      context,
                      '图片或文件发送失败',
                      '弱网下失败的消息会保留在聊天里并变暗，点击“重试”即可重新发送。',
                    ),
                  ]),
                  SizedBox(height: 12.h),
                  _card(context, '联系提供者', [
                    Text(
                      '遇到仍无法解决的问题：复制诊断信息，发给为你提供此应用的人。',
                      style: Theme.of(context).textTheme.bodySmall!.copyWith(
                        height: 1.5,
                        color: palette.textSecondary,
                      ),
                    ),
                    PrimaryButton(
                      text: '复制诊断信息',
                      width: 180.w,
                      height: 48,
                      onPressed: _copyDiagnostics,
                    ),
                  ]),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
