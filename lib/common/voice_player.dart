import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:zchat/stores/token.dart';

// 语音播放管理器（单例，互斥播放）
class VoicePlayer {
  VoicePlayer._();

  // 单例
  static final VoicePlayer instance = VoicePlayer._();

  // 音频播放器
  final AudioPlayer _player = AudioPlayer();

  // 当前正在播放的语音消息key，null表示没有播放
  final ValueNotifier<String?> playingKey = ValueNotifier<String?>(null);

  // 当前临时音频文件路径，切歌/停止/播放完成后删除
  String? _currentFilePath;

  // 是否已监听播放状态
  bool _listening = false;

  void _ensureListeners() {
    if (_listening) {
      return;
    }
    _listening = true;
    _player.eventStream.listen(
      (event) {
        // 播放完成时清除播放状态
        if (event.eventType == AudioEventType.complete) {
          _clearCurrentFile();
          playingKey.value = null;
        }
      },
      // 播放出错时清除播放状态
      onError: (Object e, [StackTrace? stackTrace]) {
        _clearCurrentFile();
        playingKey.value = null;
      },
    );
  }

  void _clearCurrentFile() {
    final path = _currentFilePath;
    _currentFilePath = null;
    if (path != null) {
      try {
        final file = File(path);
        if (file.existsSync()) {
          file.deleteSync();
        }
      } catch (_) {}
    }
  }

  // 播放语音消息，再次点击同一条会停止
  Future<void> play({required String key, required String url}) async {
    _ensureListeners();
    // 正在播放同一条，停止
    if (playingKey.value == key) {
      await stop();
      return;
    }
    // 停止正在播放的语音
    await _player.stop();
    _clearCurrentFile();
    playingKey.value = key;
    try {
      // 用请求头鉴权拉取语音字节到临时文件再播放，避免 token 出现在 URL 里
      final response = await Dio().get<List<int>>(
        url,
        options: Options(
          responseType: ResponseType.bytes,
          headers: tokenManager.authHeaders,
        ),
      );
      final data = response.data;
      if (data == null) {
        throw Exception('empty voice');
      }
      final dot = url.lastIndexOf('.');
      final ext = dot != -1 && url.length - dot <= 6
          ? url.substring(dot)
          : '.m4a';
      final path = '${Directory.systemTemp.path}/zchat_voice_$key$ext';
      await File(path).writeAsBytes(data);
      _currentFilePath = path;
      await _player.play(DeviceFileSource(path));
    } catch (_) {
      // 播放失败(如网络错误)，清除播放状态
      _clearCurrentFile();
      playingKey.value = null;
    }
  }

  // 停止播放
  Future<void> stop() async {
    await _player.stop();
    _clearCurrentFile();
    playingKey.value = null;
  }
}
