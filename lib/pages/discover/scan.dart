import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:zchat/common/constants.dart';
import 'package:zchat/common/toast.dart';
import 'package:zchat/model/common.dart';
import 'package:zchat/widgets/dialog.dart';
import 'package:zchat/theme/app_theme.dart';

// 只有扫码页在前台且页面可见时才允许启动相机
bool canRunScanner({
  required bool mounted,
  required bool isCurrentRoute,
  required bool processing,
}) {
  return mounted && isCurrentRoute && !processing;
}

// 扫一扫
class ScanPage extends StatefulWidget {
  const ScanPage({super.key});

  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  MobileScannerController cameraController = MobileScannerController(
    autoStart: false,
  );
  late AnimationController _animationController;

  // 是否正在处理二维码（避免同一帧序列重复触发弹窗/跳转）
  bool _processing = false;
  bool get _canRunCamera => canRunScanner(
    mounted: mounted,
    isCurrentRoute: ModalRoute.of(context)?.isCurrent ?? false,
    processing: _processing,
  );

  // 使用响应式尺寸变量
  late double scanAreaSize;
  late double screenWidth;
  late double screenHeight;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);
    // 注册生命周期观察者
    WidgetsBinding.instance.addObserver(this);
    _checkPermission();
  }

  // 检查权限
  Future<void> _checkPermission() async {
    final status = await Permission.camera.request();
    // 拒绝或永久拒绝都退出，避免停留在黑屏预览
    if (!status.isGranted) {
      if (!mounted) return;
      ToastUtils.showGlobalToast(
        msg: status.isPermanentlyDenied ? '请在系统设置中开启相机权限' : '您已拒绝授予相机权限',
      );
      Navigator.pop(context);
      return;
    }

    // 权限获取成功后，主动启动相机（避免组件提前渲染时相机未启动）
    if (mounted) {
      try {
        await cameraController.start();
      } catch (_) {
        if (mounted) {
          ToastUtils.showGlobalToast(msg: '相机启动失败');
        }
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // 如果相机没有权限，不要尝试操作它，否则会报错
    if (!cameraController.value.hasCameraPermission) {
      return;
    }

    switch (state) {
      case .resumed:
        // 切回前台：只有扫码页仍可见时才重启相机（“我的二维码”等上层页面不能重启背后相机）
        if (_canRunCamera) {
          unawaited(cameraController.start());
        }
        break;
      case .paused:
      case .detached:
      case .hidden:
        // 切到后台：停止相机，释放资源（省电）
        unawaited(cameraController.stop());
        break;
      default:
        break;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 系统开启“移除动画”时停止扫描线动画
    if (MediaQuery.disableAnimationsOf(context)) {
      _animationController.stop();
    } else if (!_animationController.isAnimating) {
      _animationController.repeat(reverse: true);
    }
    // 在依赖变化时更新响应式尺寸
    _updateResponsiveDimensions();
  }

  // 更新响应式尺寸
  void _updateResponsiveDimensions() {
    screenWidth = MediaQuery.sizeOf(context).width;
    screenHeight = MediaQuery.sizeOf(context).height;
    // 扫描区域设为屏幕宽度的70%，最大不超过400，最小不小于200
    scanAreaSize = (screenWidth * 0.7).clamp(200.w, 400.w);
  }

  @override
  void dispose() {
    // 移除生命周期观察者
    WidgetsBinding.instance.removeObserver(this);
    cameraController.dispose();
    _animationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // 确保尺寸是最新的
    _updateResponsiveDimensions();

    // 计算响应式尺寸
    final topBottomMargin = (screenHeight - scanAreaSize) / 2;
    final leftRightMargin = (screenWidth - scanAreaSize) / 2;

    return Scaffold(
      body: Stack(
        children: [
          // 全屏摄像头预览
          Positioned.fill(
            child: MobileScanner(
              controller: cameraController,
              onDetect: (capture) {
                if (!mounted || ModalRoute.of(context)?.isCurrent != true) {
                  return;
                }
                final List<Barcode> barcodes = capture.barcodes;
                if (barcodes.isNotEmpty) {
                  final String code = barcodes.first.rawValue ?? '';
                  if (code.isNotEmpty) {
                    // 处理扫描到的二维码
                    _onQRCodeScanned(code);
                  }
                }
              },
            ),
          ),

          // 顶部半透明遮罩
          _buildOverlaySection(height: topBottomMargin, top: 0),

          // 底部半透明遮罩
          _buildOverlaySection(height: topBottomMargin, bottom: 0),

          // 扫描窗口边框
          Center(
            child: Container(
              width: scanAreaSize,
              height: scanAreaSize,
              decoration: BoxDecoration(
                border: Border.all(color: AppColors.onMedia, width: 1.w),
              ),
            ),
          ),

          // 扫描窗口四个角
          _buildCorner(
            top: topBottomMargin - 2.w,
            left: leftRightMargin - 2.w,
            isTopLeft: true,
          ),
          _buildCorner(
            top: topBottomMargin - 2.w,
            right: leftRightMargin - 2.w,
            isTopRight: true,
          ),
          _buildCorner(
            bottom: topBottomMargin - 2.w,
            left: leftRightMargin - 2.w,
            isBottomLeft: true,
          ),
          _buildCorner(
            bottom: topBottomMargin - 2.w,
            right: leftRightMargin - 2.w,
            isBottomRight: true,
          ),

          // 扫描波纹效果
          _buildScanLine(scanAreaSize),

          // 提示文字
          Positioned(
            top: topBottomMargin + scanAreaSize + 20.h,
            left: 0,
            right: 0,
            child: Column(
              children: [
                Text(
                  '将二维码放入框内，即可自动扫描',
                  style: Theme.of(
                    context,
                  ).textTheme.bodyLarge!.copyWith(color: AppColors.onMedia),
                ),
              ],
            ),
          ),

          // 顶部操作栏
          Positioned(
            top: MediaQuery.paddingOf(context).top,
            left: 0,
            right: 0,
            child: Row(
              children: [
                SizedBox(width: 8.w),
                Semantics(
                  button: true,
                  label: '返回',
                  excludeSemantics: true,
                  onTap: () => Navigator.pop(context),
                  child: IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: Icon(
                      Icons.arrow_back_ios,
                      color: AppColors.onMedia,
                      size: 24.w,
                    ),
                    iconSize: 24.w,
                  ),
                ),
                Expanded(
                  child: Center(
                    child: Text(
                      '扫一扫',
                      style: Theme.of(context).textTheme.titleLarge!.copyWith(
                        color: AppColors.onMedia,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ),
                ValueListenableBuilder(
                  valueListenable: cameraController,
                  builder: (context, state, child) {
                    final torchOn = state.torchState == TorchState.on;
                    return Semantics(
                      button: true,
                      label: torchOn ? '关闭闪光灯' : '打开闪光灯',
                      excludeSemantics: true,
                      onTap: _toggleFlash,
                      child: IconButton(
                        onPressed: _toggleFlash,
                        icon: Icon(
                          torchOn ? Icons.flash_on : Icons.flash_off,
                          color: AppColors.onMedia,
                          size: 24.w,
                        ),
                        iconSize: 24.w,
                      ),
                    );
                  },
                ),
                SizedBox(width: 8.w),
              ],
            ),
          ),

          // 底部操作栏
          Positioned(
            bottom: MediaQuery.paddingOf(context).bottom + 20.h,
            left: 0,
            right: 0,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _buildActionButton(
                  icon: Icons.photo_library,
                  text: '相册',
                  onTap: _pickImageFromGallery,
                ),
                _buildActionButton(
                  icon: Icons.qr_code,
                  text: '我的二维码',
                  onTap: _showMyQRCode,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // 构建半透明遮罩区域
  Widget _buildOverlaySection({
    double? width,
    double? height,
    double? top,
    double? bottom,
    double? left,
    double? right,
  }) {
    return Positioned(
      top: top,
      bottom: bottom,
      left: left,
      right: right,
      child: Container(
        width: width,
        height: height,
        color: AppColors.mediaScrim,
      ),
    );
  }

  // 构建扫描窗口四个角
  Widget _buildCorner({
    double? top,
    double? bottom,
    double? left,
    double? right,
    bool isTopLeft = false,
    bool isTopRight = false,
    bool isBottomLeft = false,
    bool isBottomRight = false,
  }) {
    return Positioned(
      top: top,
      bottom: bottom,
      left: left,
      right: right,
      child: SizedBox(
        width: 20.w,
        height: 20.w,
        child: CustomPaint(
          painter: _CornerPainter(
            isTopLeft: isTopLeft,
            isTopRight: isTopRight,
            isBottomLeft: isBottomLeft,
            isBottomRight: isBottomRight,
          ),
        ),
      ),
    );
  }

  // 自定义扫描线
  Widget _buildScanLine(double scanAreaSize) {
    return Center(
      child: SizedBox(
        width: scanAreaSize - 20.w,
        child: AnimatedBuilder(
          animation: _animationController,
          builder: (context, child) {
            return Transform.translate(
              offset: Offset(
                0,
                (scanAreaSize - 40.w) * _animationController.value -
                    (scanAreaSize - 40.w) / 2,
              ),
              child: Container(
                height: 2.w,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Colors.transparent,
                      AppColors.primary,
                      Colors.transparent,
                    ],
                    stops: const [0.0, 0.5, 1.0],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.primary.withValues(alpha: 0.5),
                      blurRadius: 4.w,
                      spreadRadius: 2.w,
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  // 构建操作按钮
  Widget _buildActionButton({
    required IconData icon,
    required String text,
    required VoidCallback onTap,
  }) {
    return Semantics(
      button: true,
      label: text,
      excludeSemantics: true,
      onTap: onTap,
      child: Column(
        children: [
          Container(
            width: 56.w,
            height: 56.w,
            decoration: BoxDecoration(
              color: AppColors.mediaControlBg,
              shape: BoxShape.circle,
            ),
            child: IconButton(
              onPressed: onTap,
              icon: Icon(icon, color: AppColors.onMedia, size: 28.w),
              iconSize: 28.w,
            ),
          ),
          SizedBox(height: 8.h),
          Text(
            text,
            style: Theme.of(
              context,
            ).textTheme.bodySmall!.copyWith(color: AppColors.onMedia),
          ),
        ],
      ),
    );
  }

  // 处理扫描到的二维码
  Future<void> _onQRCodeScanned(String code) async {
    if (!mounted || _processing || ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    _processing = true;
    // 停止扫描避免重复
    try {
      await cameraController.stop();
    } catch (_) {}
    if (!mounted) return;

    // 振动反馈
    HapticFeedback.mediumImpact();

    try {
      // 处理二维码
      // 1.json解析数据
      final data = QrCodeData.fromJson(jsonDecode(code));
      // 根据二维码类型，执行操作
      if (data.type == QrCodeType.person.type) {
        // 个人二维码，跳转到联系人信息页面
        Navigator.popAndPushNamed(
          context,
          RoutePath.contactInfo,
          arguments: {'contactId': data.data},
        );
      } else {
        throw '未知的二维码类型';
      }
    } catch (e) {
      // 如果处理二维码失败，提示用户并继续扫描（点外部/返回关闭弹窗也要恢复）
      print('处理二维码失败：$e');
      if (!mounted) return;
      showPromptDialog(context, '解析二维码失败').whenComplete(() {
        if (mounted) {
          _processing = false;
          cameraController.start();
        }
      });
    }
  }

  // 切换闪光灯
  void _toggleFlash() {
    cameraController.toggleTorch();
  }

  // 从相册选择图片
  Future<void> _pickImageFromGallery() async {
    try {
      // 图片选择器
      final picker = ImagePicker();
      // 等待用户从相册中选择图片
      final image = await picker.pickImage(source: ImageSource.gallery);
      if (image == null || !mounted) return;
      // 解析图片
      final capture = await cameraController.analyzeImage(image.path);
      if (!mounted) return;
      if (capture != null && capture.barcodes.isNotEmpty) {
        final String? code = capture.barcodes.first.rawValue;
        // 解析出二维码了
        if (code != null && code.isNotEmpty) {
          _onQRCodeScanned(code);
          return;
        }
      }
      ToastUtils.showGlobalToast(msg: '没有解析出二维码');
    } catch (_) {
      if (mounted) {
        ToastUtils.showGlobalToast(msg: '解析二维码失败');
      }
    }
  }

  // 显示我的二维码
  Future<void> _showMyQRCode() async {
    try {
      await cameraController.stop();
    } catch (_) {}
    if (!mounted) return;
    // 跳转到我的二维码页面
    await Navigator.pushNamed(context, RoutePath.myQRCode);
    if (!_canRunCamera) return;
    try {
      await cameraController.start();
    } catch (_) {}
  }
}

// 自定义四个角的绘制
class _CornerPainter extends CustomPainter {
  final bool isTopLeft;
  final bool isTopRight;
  final bool isBottomLeft;
  final bool isBottomRight;

  _CornerPainter({
    this.isTopLeft = false,
    this.isTopRight = false,
    this.isBottomLeft = false,
    this.isBottomRight = false,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // 绘制扫描框角落
    final paint = Paint()
      ..color = AppColors.primary
      ..strokeWidth = 4.w
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    // 扫描框各个角的长度，响应式
    final cornerLength = 15.w;

    if (isTopLeft) {
      // 左上角
      canvas.drawLine(Offset(0, cornerLength), Offset(0, 0), paint);
      canvas.drawLine(Offset(0, 0), Offset(cornerLength, 0), paint);
    } else if (isTopRight) {
      // 右上角
      canvas.drawLine(
        Offset(size.width - cornerLength, 0),
        Offset(size.width, 0),
        paint,
      );
      canvas.drawLine(
        Offset(size.width, 0),
        Offset(size.width, cornerLength),
        paint,
      );
    } else if (isBottomLeft) {
      // 左下角
      canvas.drawLine(
        Offset(0, size.height - cornerLength),
        Offset(0, size.height),
        paint,
      );
      canvas.drawLine(
        Offset(0, size.height),
        Offset(cornerLength, size.height),
        paint,
      );
    } else if (isBottomRight) {
      // 右下角
      canvas.drawLine(
        Offset(size.width - cornerLength, size.height),
        Offset(size.width, size.height),
        paint,
      );
      canvas.drawLine(
        Offset(size.width, size.height - cornerLength),
        Offset(size.width, size.height),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
