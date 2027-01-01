import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:get/get.dart' hide navigator;
import 'package:permission_handler/permission_handler.dart';
import 'package:zchat/widgets/contact_avatar.dart';
import 'package:zchat/pages/chat/call_state_mixin.dart';
import 'package:zchat/stores/user.dart';
import 'package:zchat/theme/app_theme.dart';

// 视频通话页面
class VideoCallPage extends StatefulWidget {
  const VideoCallPage({super.key});

  @override
  State<VideoCallPage> createState() => _VideoCallPageState();
}

class _VideoCallPageState extends State<VideoCallPage> with CallStateMixin<VideoCallPage> {
  // 本地webrtc渲染
  final _localRenderer = RTCVideoRenderer();

  // 远程webrtc渲染
  final _remoteRenderer = RTCVideoRenderer();

  // 用户store
  final _userController = Get.find<UserController>();

  // 是否打开摄像头
  bool _isCameraOn = true;

  @override
  void initState() {
    super.initState();
    initCallState();
  }

  @override
  List<Permission> get callPermissions => [Permission.camera, Permission.microphone];

  @override
  String get callPermissionDeniedMessage => '未授予权限';

  @override
  Map<String, dynamic> get callMediaConstraints => {
    'video': {
      'width': {'ideal': 1280},
      'height': {'ideal': 720},
      'frameRate': {'ideal': 30},
      'facingMode': 'user',
    },
    'audio': {
      'echoCancellation': true,
      'noiseSuppression': true,
      'autoGainControl': true,
    },
  };

  @override
  Future<void> onCallPageReady() => _initRenderer();

  @override
  void onLocalStreamReady() {
    _localRenderer.srcObject = localStream;
  }

  @override
  void onRemoteTrack(RTCPeerConnection pc) {
    pc.onTrack = (event) {
      if (event.track.kind == 'video') {
        _remoteRenderer.srcObject = event.streams[0];
        if (mounted) setState(() {});
      }
    };
  }

  // --- UI / 构建 ---

  // 初始化渲染
  Future<void> _initRenderer() async {
    await _localRenderer.initialize();
    await _remoteRenderer.initialize();
  }

  // 切换前置/后置摄像头
  Future<void> _switchCamera() async {
    final tracks = localStream?.getVideoTracks();
    if (tracks == null || tracks.isEmpty) return;
    try {
      await Helper.switchCamera(tracks[0]);
    } catch (_) {
      // 设备不支持切换时忽略
    }
  }

  // 打开/关闭摄像头（关闭后发送黑帧，对方画面会变为黑色占位）
  void _toggleCamera() {
    setState(() => _isCameraOn = !_isCameraOn);
    localStream?.getVideoTracks().forEach((track) {
      track.enabled = _isCameraOn;
    });
  }

  // 构建同意接听按钮
  Widget _buildAgreeCallBtn() {
    final onTap = isAgreeing ? null : acceptCall;
    return Semantics(
      button: true,
      label: '接听',
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
        width: 50.w,
        height: 50.w,
        decoration: BoxDecoration(shape: .circle, color: AppColors.callAccept),
        alignment: .center,
        // 加载中显示旋转指示器，否则显示电话图标
        child: isAgreeing
            ? SizedBox(
                width: 24.w,
                height: 24.w,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: AppColors.onMedia,
                ),
              )
            : Icon(Icons.call, color: AppColors.onMedia, size: 30.w),
      ),
      ),
    );
  }

  // 构建挂断按钮
  Widget _buildCallEndBtn() {
    return Semantics(
      button: true,
      label: '挂断',
      excludeSemantics: true,
      onTap: callEnd,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: callEnd,
        child: Container(
        width: 50.w,
        height: 50.w,
        decoration: BoxDecoration(shape: .circle, color: AppColors.callEnd),
        alignment: .center,
        child: Icon(Icons.call_end_rounded, color: AppColors.onMedia, size: 30.w),
      ),
      ),
    );
  }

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
                ? AppColors.mediaControlBg
                : AppColors.danger,
          ),
          alignment: .center,
          child: Icon(icon, color: AppColors.onMedia, size: 24.w),
        ),
      ),
    );
  }

  // 构建切换摄像头按钮
  Widget _buildSwitchCameraBtn() {
    return _buildControlBtn(
      onTap: _switchCamera,
      icon: Icons.cameraswitch_outlined,
      active: true,
      label: '切换摄像头',
    );
  }

  // 构建摄像头开关按钮
  Widget _buildCameraBtn() {
    return _buildControlBtn(
      onTap: _toggleCamera,
      icon: _isCameraOn ? Icons.videocam : Icons.videocam_off,
      active: _isCameraOn,
      label: _isCameraOn ? '关闭摄像头' : '打开摄像头',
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

  // 构建摄像头关闭占位视图（黑色背景+头像+提示文字）
  Widget _buildCameraOffView() {
    return Container(
      color: AppColors.mediaBlack,
      alignment: .center,
      child: Column(
        mainAxisAlignment: .center,
        spacing: 8.w,
        children: [
          ContactAvatar(
            contactId: _userController.userInfo.value?.userId ?? '',
            size: 34,
          ),
          Text(
            '摄像头已关闭',
            style: Theme.of(context).textTheme.labelSmall!.copyWith(
              color: AppColors.onMediaMuted,
            ),
          ),
        ],
      ),
    );
  }

  // 构建控制按钮区域
  Widget _buildControl() {
    if (isAccept) {
      // 通话中：切换摄像头 + 麦克风开关 + 挂断 + 摄像头开关
      return Row(
        mainAxisAlignment: .spaceEvenly,
        children: [
          _buildSwitchCameraBtn(),
          _buildMicBtn(),
          _buildCallEndBtn(),
          _buildCameraBtn(),
        ],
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
          backgroundColor: AppColors.mediaBlack,
          foregroundColor: AppColors.onMedia,
          systemOverlayStyle: SystemUiOverlayStyle(
            statusBarColor: AppColors.mediaBlack,
            // 顶部状态栏背景颜色
            statusBarBrightness: Brightness.dark,
            statusBarIconBrightness: Brightness.light,
            systemNavigationBarColor: AppColors.mediaBlack,
            // 底部导航栏背景颜色
            systemNavigationBarIconBrightness: Brightness.light, // 底部导航栏图标颜色
          ),
        ),
        body: SafeArea(
          child: Stack(
            children: [
              // 底部全屏显示(接听时是对方，等待中是自己)
              Positioned.fill(
                child: RTCVideoView(
                  isAccept ? _remoteRenderer : _localRenderer,
                  objectFit: .RTCVideoViewObjectFitCover,
                  filterQuality: .medium,
                ),
              ),
              // 等待中显示联系人信息
              if (!isAccept)
                Positioned(
                  top: 100.w,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: Column(
                      spacing: 10.w,
                      crossAxisAlignment: .center,
                      children: [
                        ContactAvatar(contactId: contactId, size: 50),
                        Text(
                          contactInfo?.contactName ?? '',
                          style: Theme.of(context).textTheme.bodyLarge!.copyWith(
                            color: AppColors.onMedia,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              // 右上角的是用户自己(接听时才显示)
              if (isAccept)
                Positioned(
                  top: 0,
                  right: 0,
                  child: SizedBox(
                    width: 150.w,
                    height: 180.w,
                    child: _isCameraOn
                        ? RTCVideoView(
                            _localRenderer,
                            objectFit: .RTCVideoViewObjectFitCover,
                            filterQuality: .medium,
                          )
                        // 摄像头关闭时显示头像占位
                        : _buildCameraOffView(),
                  ),
                ),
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
    _remoteRenderer.dispose();
    _localRenderer.dispose();
    super.dispose();
  }
}
