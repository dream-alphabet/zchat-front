import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:zchat/widgets/contact_avatar.dart';
import 'package:zchat/pages/chat/call_state_mixin.dart';
import 'package:zchat/theme/app_theme.dart';

// 语音通话页面
class VoiceCallPage extends StatefulWidget {
  const VoiceCallPage({super.key});

  @override
  State<VoiceCallPage> createState() => _VoiceCallPageState();
}

class _VoiceCallPageState extends State<VoiceCallPage> with CallStateMixin<VoiceCallPage> {
  @override
  void initState() {
    super.initState();
    initCallState();
  }

  @override
  List<Permission> get callPermissions => [Permission.microphone];

  @override
  String get callPermissionDeniedMessage => '未授予麦克风权限';

  @override
  Map<String, dynamic> get callMediaConstraints => {
    'audio': {
      'echoCancellation': true,
      'noiseSuppression': true,
      'autoGainControl': true,
    },
  };

  @override
  Future<void> onCallPageReady() async {}

  @override
  void onLocalStreamReady() {}

  @override
  void onRemoteTrack(RTCPeerConnection pc) {}

  // --- UI / 构建 ---

  // 构建圆形控制按钮（微信风格：半透明深色底+白色图标，非激活时白底+黑色图标）
  Widget _buildControlBtn({
    required VoidCallback onTap,
    required IconData icon,
    required bool active,
    String? label,
  }) {
    // 开=深色半透明底白图标；关=红色底白图标（与微信/主流通话一致，关闭就是红斜杠）
    return Semantics(
      button: true,
      label: label ?? '',
      child: InkResponse(
        onTap: onTap,
        radius: 28.w,
        child: Container(
          width: 50.w,
          height: 50.w,
          decoration: BoxDecoration(
            shape: .circle,
            color: active
                ? Colors.black.withValues(alpha: 0.4)
                : AppColors.danger,
          ),
          alignment: .center,
          child: Icon(icon, color: Colors.white, size: 24.w),
        ),
      ),
    );
  }

  // 构建麦克风开关按钮
  Widget _buildMicBtn() {
    return _buildControlBtn(
      onTap: toggleMic,
      icon: isMicOn ? Icons.mic : Icons.mic_off,
      active: isMicOn,
      label: isMicOn ? '关闭麦克风' : '打开麦克风',
    );
  }

  // 构建同意接听按钮
  Widget _buildAgreeCallBtn() {
    return GestureDetector(
      onTap: isAgreeing ? null : acceptCall,
      child: Container(
        width: 50.w,
        height: 50.w,
        decoration: BoxDecoration(shape: .circle, color: Colors.green),
        alignment: .center,
        // 加载中显示旋转指示器，否则显示电话图标
        child: isAgreeing
            ? SizedBox(
                width: 24.w,
                height: 24.w,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: Colors.white,
                ),
              )
            : Icon(Icons.call, color: Colors.white, size: 30.w),
      ),
    );
  }

  // 构建挂断按钮
  Widget _buildCallEndBtn() {
    return GestureDetector(
      onTap: callEnd,
      child: Container(
        width: 50.w,
        height: 50.w,
        decoration: BoxDecoration(shape: .circle, color: Colors.red),
        alignment: .center,
        child: Icon(Icons.call_end_rounded, color: Colors.white, size: 30.w),
      ),
    );
  }

  // 构建控制按钮区域
  Widget _buildControl() {
    if (isAccept) {
      // 通话中：麦克风开关 + 挂断
      return Row(
        mainAxisAlignment: .spaceEvenly,
        children: [_buildMicBtn(), _buildCallEndBtn()],
      );
    }
    return isCaller
        ? Center(child: _buildCallEndBtn())
        : Row(
            mainAxisAlignment: .spaceEvenly,
            children: [_buildCallEndBtn(), _buildAgreeCallBtn()],
          );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: canPop,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          // 系统返回键视为挂断，通知对端并释放通话锁
          callEnd();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          toolbarHeight: 0,
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          systemOverlayStyle: SystemUiOverlayStyle(
            statusBarColor: Colors.black,
            // 顶部状态栏背景颜色
            statusBarBrightness: Brightness.dark,
            statusBarIconBrightness: Brightness.light,
            systemNavigationBarColor: Colors.black,
            // 底部导航栏背景颜色
            systemNavigationBarIconBrightness: Brightness.light, // 底部导航栏图标颜色
          ),
        ),
        backgroundColor: Colors.black,
        body: SafeArea(
          child: Stack(
            children: [
              // 联系人信息区域（居中）
              Positioned(
                top: 120.w,
                left: 0,
                right: 0,
                child: Column(
                  spacing: 16.w,
                  crossAxisAlignment: .center,
                  children: [
                    ContactAvatar(contactId: contactId, size: 60),
                    Text(
                      contactInfo?.contactName ?? '',
                      style: TextStyle(color: Colors.white, fontSize: 18.sp),
                    ),
                    Text(
                      isAccept ? '通话中...' : '等待接听...',
                      style: TextStyle(color: Colors.white54, fontSize: 14.sp),
                    ),
                  ],
                ),
              ),
              // 控制按钮（底部居中）
              Positioned(
                bottom: 30.w,
                left: 0,
                right: 0,
                child: _buildControl(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    disposeCallState();
    super.dispose();
  }
}
