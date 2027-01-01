import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:gal/gal.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:video_player/video_player.dart';
import 'package:zchat/common/toast.dart';
import 'package:zchat/common/utils.dart';
import 'package:zchat/stores/token.dart';
import 'package:zchat/theme/app_theme.dart';

// 视频预览组件
class VideoPreview extends StatefulWidget {
  final String videoUrl;
  final int messageId;

  const VideoPreview({
    super.key,
    required this.videoUrl,
    required this.messageId,
  });

  @override
  State<VideoPreview> createState() => _VideoPreviewState();
}

class _VideoPreviewState extends State<VideoPreview> {
  late VideoPlayerController _videoController;

  // 用于标记用户是否正在拖动进度条
  bool _isDragging = false;

  // 是否显示控制区域
  bool _showControl = false;

  // 视频进度文本
  String _progressText = '';

  // 当前播放位置
  Duration _currentPosition = Duration.zero;

  // 总播放时长
  Duration _totalDuration = Duration.zero;

  @override
  void initState() {
    super.initState();
    _videoController =
        VideoPlayerController.networkUrl(
            Uri.parse(widget.videoUrl),
            httpHeaders: tokenManager.authHeaders,
          )
          ..setLooping(false);
    _videoController.addListener(_onVideoChanged);
    _initVideo();
  }

  // 初始化播放器（失败时提示，避免未处理的 Future error）
  Future<void> _initVideo() async {
    try {
      await _videoController.initialize();
      if (!mounted) return;
      setState(() {});
      await _videoController.play();
    } catch (_) {
      if (mounted) {
        ToastUtils.showGlobalToast(msg: '视频加载失败');
      }
    }
  }

  void _onVideoChanged() {
    if (!mounted) return;
    // 如果不在拖动进度条，正常更新视频进度
    if (!_isDragging) {
      setState(() {
        _currentPosition = _videoController.value.position;
        _totalDuration = _videoController.value.duration;
        _progressText =
            '${_formatDuration(_currentPosition)}/${_formatDuration(_totalDuration)}';
      });
    }
    // 视频播放完毕
    if (_videoController.value.isCompleted) {
      _videoController.pause();
      if (mounted) setState(() {});
    }
  }

  // 格式化时长
  String _formatDuration(Duration duration) {
    String twoDigits(int n) => n.toString().padLeft(2, '0');
    final minutes = twoDigits(duration.inMinutes.remainder(60));
    final seconds = twoDigits(duration.inSeconds.remainder(60));
    return '$minutes:$seconds';
  }

  // 播放/暂停按钮
  Widget _buildPlayBtn() {
    final onTap = () {
        // 根据视频状态播放/暂停视频
        setState(() {
          _videoController.value.isPlaying
              ? _videoController.pause()
              : _videoController.play();
        });
      };
    final playing = _videoController.value.isPlaying;
    return Semantics(
      button: true,
      label: playing ? '暂停' : '播放',
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          width: 48.w,
          height: 48.w,
          child: Center(
            child: Icon(
              playing ? Icons.pause : Icons.play_arrow,
              color: AppColors.onMedia,
              size: 35.w,
            ),
          ),
        ),
      ),
    );
  }

  // 进度条
  Widget _buildProgress() {
    return Expanded(
      child: Stack(
        // 允许子元素超出边界
        clipBehavior: .none,
        children: [
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 2.w,
              thumbShape: RoundSliderThumbShape(enabledThumbRadius: 8.w),
              overlayShape: RoundSliderOverlayShape(overlayRadius: 12.w),
              activeTrackColor: AppColors.onMedia,
              inactiveTrackColor: AppColors.onMedia.withValues(alpha: 0.4),
              thumbColor: AppColors.onMedia,
              overlayColor: AppColors.onMedia.withValues(alpha: 0.2),
              padding: EdgeInsets.all(0),
            ),
            child: Slider(
              padding: EdgeInsets.all(0),
              value: _currentPosition.inMilliseconds.toDouble().clamp(
                0.0,
                _totalDuration.inMilliseconds.toDouble(),
              ),
              max: _totalDuration.inMilliseconds.toDouble(),
              onChangeStart: (value) {
                // 暂停视频播放
                setState(() {
                  if (!_isDragging) {
                    setState(() => _isDragging = true);
                  }
                  _videoController.pause();
                });
              },
              onChanged: (value) {
                setState(() {
                  // 更新当前进度
                  _currentPosition = Duration(milliseconds: value.toInt());
                  _progressText =
                      '${_formatDuration(_currentPosition)}/${_formatDuration(_totalDuration)}';
                  _videoController.seekTo(
                    Duration(milliseconds: value.toInt()),
                  );
                });
              },
              onChangeEnd: (value) {
                _videoController.seekTo(Duration(milliseconds: value.toInt()));
                setState(() {
                  _isDragging = false;
                  _progressText =
                      '${_formatDuration(_currentPosition)}/${_formatDuration(_totalDuration)}';
                  _videoController.play();
                });
              },
            ),
          ),
          if (!_isDragging)
            Positioned(
              top: -18.w,
              left: 0,
              child: Text(
                _progressText,
                style: Theme.of(context).textTheme.bodySmall!.copyWith(
                  color: AppColors.onMedia,
                ),
              ),
            ),
        ],
      ),
    );
  }

  // 保存视频到相册
  void _saveVideoToGallery() async {
    String? videoPath;
    try {
      final status = await requestGalleryPermission();
      if (!status.isGranted) {
        if (mounted) {
          ToastUtils.showGlobalToast(
            msg: status.isPermanentlyDenied ? '请在系统设置中开启相册权限' : '没有权限',
          );
        }
        return;
      }
      if (!mounted) return;
      videoPath =
          '${Directory.systemTemp.path}/zchat_video_${DateTime.now().millisecondsSinceEpoch}.mp4';
      await Dio().download(
        widget.videoUrl,
        videoPath,
        options: Options(headers: tokenManager.authHeaders),
      );
      await Gal.putVideo(videoPath);
      if (mounted) {
        ToastUtils.showGlobalToast(msg: '已保存到系统相册');
      }
    } catch (_) {
      if (mounted) {
        ToastUtils.showGlobalToast(msg: '保存失败');
      }
    } finally {
      if (videoPath != null) {
        try {
          final file = File(videoPath);
          if (await file.exists()) {
            await file.delete();
          }
        } catch (_) {}
      }
    }
  }

  // 构建功能区域
  Widget _buildFunction() {
    return Column(
      spacing: 5.w,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            _buildPlayBtn(),
            SizedBox(width: 6.w),
            _buildProgress(),
          ],
        ),
        Row(
          spacing: 15.w,
          mainAxisAlignment: MainAxisAlignment.end,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            _buildFunctionItem(Icons.save_alt_sharp, '保存视频', _saveVideoToGallery),
          ],
        ),
      ],
    );
  }

  // 构建功能列表项
  Widget _buildFunctionItem(
    IconData icon,
    String label,
    GestureTapCallback onTap,
  ) {
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          width: 48.w,
          height: 48.w,
          child: Center(
            child: Container(
              width: 30.w,
              height: 30.w,
              decoration: BoxDecoration(
                color: AppColors.mediaControlBgSolid,
                borderRadius: .circular(15.w),
              ),
              alignment: .center,
              child: Icon(icon, color: AppColors.onMedia, size: 18.w),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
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
      backgroundColor: AppColors.mediaBlack,
      body: SafeArea(
        child: Stack(
          children: [
            Semantics(
              button: true,
              label: '视频画面，点击显示或隐藏播放控制',
              child: Hero(
                tag: '${widget.videoUrl}-${widget.messageId}',
                child: GestureDetector(
                  onTap: () {
                    setState(() {
                      _showControl = !_showControl;
                    });
                  },
                  child: Center(
                    child: _videoController.value.isInitialized
                        ? AspectRatio(
                            aspectRatio: _videoController.value.aspectRatio,
                            child: VideoPlayer(_videoController),
                          )
                        : SizedBox(),
                  ),
                ),
              ),
            ),
            // 拖动时，居中显示视频进度
            if (_isDragging)
              Center(
                child: Text(
                  _progressText,
                  style: Theme.of(context).textTheme.titleLarge!.copyWith(
                    color: AppColors.onMedia,
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ),
            // 关闭按钮
            if (_showControl)
              Positioned(
                top: 20.w,
                left: 20.w,
                child: Semantics(
                  button: true,
                  label: '关闭视频',
                  excludeSemantics: true,
                  onTap: () => Navigator.pop(context),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      Navigator.pop(context);
                    },
                    child: SizedBox(
                      width: 48.w,
                      height: 48.w,
                      child: Center(
                        child: Container(
                          width: 40.w,
                          height: 40.w,
                          decoration: BoxDecoration(
                            color: AppColors.mediaControlBgSolid,
                            borderRadius: .circular(20.w),
                          ),
                          alignment: .center,
                          child: Icon(
                            Icons.close_outlined,
                            color: AppColors.onMedia,
                            size: 30.w,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            // 功能区域
            if (_showControl)
              Positioned(
                left: 20.w,
                right: 20.w,
                bottom: 20.w,
                child: _buildFunction(),
              ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _videoController.removeListener(_onVideoChanged);
    _videoController.dispose();
    super.dispose();
  }
}
