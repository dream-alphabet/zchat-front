import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:zchat/stores/token.dart';

typedef VoicePlayerFactory = AudioPlayer Function();
typedef VoiceDownload = Future<List<int>> Function(String url);

// 语音播放管理器（单例，互斥播放）
class VoicePlayer {
  VoicePlayer._()
      : _playerFactory = (() => AudioPlayer()),
        _download = _defaultDownload;

  @visibleForTesting
  VoicePlayer.test(this._playerFactory, this._download);

  // 单例
  static final VoicePlayer instance = VoicePlayer._();

  // 每次播放使用独立播放器，旧播放器的完成/错误事件不会影响新语音
  AudioPlayer? _player;
  StreamSubscription<AudioEvent>? _eventSub;
  final VoicePlayerFactory _playerFactory;
  final VoiceDownload _download;

  // 当前正在播放的语音消息key，null表示没有播放
  final ValueNotifier<String?> playingKey = ValueNotifier<String?>(null);

  // 当前临时音频文件路径，切歌/停止/播放完成后删除
  String? _currentFilePath;

  // 播放请求序号：快速点不同语音时只允许最后一次下载/播放生效
  int _playRequestSeq = 0;

  AudioPlayer _createPlayer(int requestSeq) {
    final player = _playerFactory();
    _player = player;
    _eventSub = player.eventStream.listen(
      (event) {
        if (requestSeq != _playRequestSeq) {
          return;
        }
        // 播放完成时清除播放状态
        if (event.eventType == AudioEventType.complete) {
          _clearCurrentFile();
          playingKey.value = null;
        }
      },
      // 播放出错时清除播放状态
      onError: (Object e, [StackTrace? stackTrace]) {
        if (requestSeq != _playRequestSeq) {
          return;
        }
        _clearCurrentFile();
        playingKey.value = null;
      },
    );
    return player;
  }

  Future<void> _disposePlayer() async {
    final player = _player;
    final eventSub = _eventSub;
    _player = null;
    _eventSub = null;
    await eventSub?.cancel();
    if (player != null) {
      try {
        await player.stop();
      } catch (_) {}
      try {
        await player.dispose();
      } catch (_) {}
    }
  }

  void _clearCurrentFile() {
    final path = _currentFilePath;
    _currentFilePath = null;
    _deleteFile(path);
  }

  void _deleteFile(String? path) {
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
    // 正在播放同一条，停止
    if (playingKey.value == key) {
      await stop();
      return;
    }
    final requestSeq = ++_playRequestSeq;
    // 停止并释放旧语音，旧播放器的事件不再影响新请求
    await _disposePlayer();
    if (requestSeq != _playRequestSeq) {
      return;
    }
    _clearCurrentFile();
    playingKey.value = key;
    String? path;
    try {
      final data = await _download(url);
      if (requestSeq != _playRequestSeq) {
        return;
      }
      final dot = url.lastIndexOf('.');
      final ext = dot != -1 && url.length - dot <= 6
          ? url.substring(dot)
          : '.m4a';
      path = '${Directory.systemTemp.path}/zchat_voice_${key}_$requestSeq$ext';
      await File(path).writeAsBytes(data);
      if (requestSeq != _playRequestSeq) {
        _deleteFile(path);
        return;
      }
      _currentFilePath = path;
      // 下载期间可能收到上一条语音的完成事件，真正开始播放前再确认一次当前 key
      playingKey.value = key;
      final player = _createPlayer(requestSeq);
      await player.play(DeviceFileSource(path));
    } catch (_) {
      // 播放失败(如网络错误)，清除播放状态
      _deleteFile(path);
      if (requestSeq == _playRequestSeq) {
        _currentFilePath = null;
        playingKey.value = null;
        await _disposePlayer();
      }
    }
  }

  // 用请求头鉴权拉取语音字节到临时文件再播放，避免 token 出现在 URL 里
  static Future<List<int>> _defaultDownload(String url) async {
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
    return data;
  }

  // 停止播放
  Future<void> stop() async {
    final requestSeq = ++_playRequestSeq;
    await _disposePlayer();
    if (requestSeq != _playRequestSeq) {
      return;
    }
    _clearCurrentFile();
    playingKey.value = null;
  }
}
