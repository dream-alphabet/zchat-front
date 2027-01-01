import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zchat/common/voice_player.dart';

class _FakeAudioPlayer implements AudioPlayer {
  _FakeAudioPlayer({this.stopGate});

  final Completer<void>? stopGate;
  final events = StreamController<AudioEvent>.broadcast();
  int stopCalls = 0;
  int disposeCalls = 0;

  @override
  Stream<AudioEvent> get eventStream => events.stream;

  @override
  Future<void> play(
    Source source, {
    double? volume,
    double? balance,
    AudioContext? ctx,
    Duration? position,
    PlayerMode? mode,
  }) async {}

  @override
  Future<void> stop() async {
    stopCalls++;
    if (stopGate != null) {
      await stopGate!.future;
    }
  }

  @override
  Future<void> dispose() async {
    disposeCalls++;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('停止旧语音时旧 dispose 未完成，随后播放的新语音不会被清掉', () async {
    final gate = Completer<void>();
    final players = <_FakeAudioPlayer>[];
    final player = VoicePlayer.test(
      () {
        final fake = _FakeAudioPlayer(
          stopGate: players.isEmpty ? gate : null,
        );
        players.add(fake);
        return fake;
      },
      (_) async => [1, 2, 3],
    );
    await player.play(key: 'A', url: 'https://x/a.m4a');
    expect(player.playingKey.value, 'A');

    final stopFuture = player.stop();
    await Future<void>.delayed(Duration.zero);
    await player.play(key: 'B', url: 'https://x/b.m4a');
    expect(player.playingKey.value, 'B');

    gate.complete();
    await stopFuture;
    expect(player.playingKey.value, 'B');

    await player.stop();
    expect(player.playingKey.value, isNull);
    for (final fake in players) {
      await fake.events.close();
    }
  });

  test('旧播放器的事件不影响新语音，当前播放器错误会清状态', () async {
    final players = <_FakeAudioPlayer>[];
    final player = VoicePlayer.test(
      () {
        final fake = _FakeAudioPlayer();
        players.add(fake);
        return fake;
      },
      (_) async => [1, 2, 3],
    );
    await player.play(key: 'A', url: 'https://x/a.m4a');
    await player.play(key: 'B', url: 'https://x/b.m4a');
    expect(player.playingKey.value, 'B');

    players[0].events.addError(StateError('old playback error'));
    await Future<void>.delayed(Duration.zero);
    expect(player.playingKey.value, 'B');

    players[1].events.addError(StateError('current playback error'));
    await Future<void>.delayed(Duration.zero);
    expect(player.playingKey.value, isNull);

    await player.stop();
    for (final fake in players) {
      await fake.events.close();
    }
  });
}
