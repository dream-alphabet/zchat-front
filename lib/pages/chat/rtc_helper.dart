import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:get/get.dart';
import 'package:zchat/api/chat.dart';
import 'package:zchat/api/user.dart';
import 'package:zchat/common/constants.dart';
import 'package:zchat/model/chat.dart';
import 'package:zchat/model/enums/chat.dart';
import 'package:zchat/model/enums/contact.dart';
import 'package:zchat/stores/user.dart';

/// 语音/视频通话共用的 WebRTC 连接与信令逻辑
class RtcHelper {
  RtcHelper._();

  static String? _turnUsername;
  static String? _turnCredential;
  static int _turnExpireAt = 0;
  static String? _turnUserId;

  static Future<Map<String, dynamic>> _getTurnCredential() async {
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final currentUserId = Get.isRegistered<UserController>()
        ? Get.find<UserController>().userInfo.value?.userId
        : null;
    if (_turnUsername != null &&
        _turnCredential != null &&
        _turnUserId == currentUserId &&
        now < _turnExpireAt - 30) {
      return {'username': _turnUsername!, 'credential': _turnCredential!};
    }
    final res = await getTurnCredentialsApi();
    _turnUsername = res['username'] as String?;
    _turnCredential = res['credential'] as String?;
    _turnUserId = currentUserId;
    final ttl = (res['ttl'] as num?)?.toInt() ?? 300;
    _turnExpireAt = now + ttl;
    return {'username': _turnUsername!, 'credential': _turnCredential!};
  }

  static Future<RTCPeerConnection> createConnection() async {
    final turn = await _getTurnCredential();
    return createPeerConnection({
      'iceServers': [
        {'urls': 'stun:${GlobalConstants.host}:3478'},
        {
          'urls': 'turn:${GlobalConstants.host}:3478',
          'username': turn['username'],
          'credential': turn['credential'],
        },
        {
          'urls': 'turn:${GlobalConstants.host}:3478?transport=tcp',
          'username': turn['username'],
          'credential': turn['credential'],
        },
      ],
      'iceTransportPolicy': 'all',
      'bundlePolicy': 'max-bundle',
      'rtcpMuxPolicy': 'require',
      'iceCandidatePoolSize': 8,
    });
  }

  static void attachLocalTracks(RTCPeerConnection pc, MediaStream? stream) {
    if (stream == null) return;
    stream.getTracks().forEach((track) => pc.addTrack(track, stream));
  }

  // 返回候选批量器，挂断/重连时由调用方 cancel，避免通话结束后再发批次触发“通话不存在”
  static IceCandidateBatcher attachIceCandidateSender(
    RTCPeerConnection pc,
    String contactId,
  ) {
    final batcher = IceCandidateBatcher(contactId);
    pc.onIceGatheringState = (state) {
      debugPrint('ICE收集状态: $state');
      if (state == RTCIceGatheringState.RTCIceGatheringStateComplete) {
        batcher.flush();
      }
    };
    pc.onIceCandidate = (e) {
      if (e.candidate != null) {
        batcher.add(e);
      }
    };
    return batcher;
  }

  static Future<void> sendSignal(
    String contactId,
    String signalType,
    dynamic data,
  ) async {
    final msg = {'type': signalType, 'data': data};
    await sendMessageApi(
      SendMsgReq(
        contactId: contactId,
        contactType: UserContactTypeEnum.user,
        messageType: MessageTypeEnum.rtcSignal.type,
        messageContent: jsonEncode(msg),
      ),
    );
  }

  static Future<void> sendOffer(RTCPeerConnection pc, String contactId) async {
    final offer = await pc.createOffer();
    await pc.setLocalDescription(offer);
    await sendSignal(contactId, RTCSignalEnum.offer, offer.toMap());
  }

  static Future<void> sendAnswer(
    RTCPeerConnection pc,
    String contactId,
    dynamic offer,
    List<RTCIceCandidate> pendingCandidates,
  ) async {
    await pc.setRemoteDescription(
      RTCSessionDescription(offer['sdp'], offer['type']),
    );
    final answer = await pc.createAnswer();
    await pc.setLocalDescription(answer);
    await sendSignal(contactId, RTCSignalEnum.answer, answer.toMap());
    for (final c in pendingCandidates) {
      await pc.addCandidate(c);
    }
    pendingCandidates.clear();
  }

  static Future<void> receiveCandidate(
    RTCPeerConnection? pc,
    dynamic data,
    List<RTCIceCandidate> pendingCandidates,
  ) async {
    final candidate = RTCIceCandidate(
      data['candidate'],
      data['sdpMid'],
      data['sdpMLineIndex'],
    );
    final remoteDescription = await pc?.getRemoteDescription();
    if (remoteDescription == null) {
      pendingCandidates.add(candidate);
      return;
    }
    try {
      await pc?.addCandidate(candidate);
    } catch (_) {
      // 添加失败时保留候选，等重连重新应答时补加，避免静默丢失
      pendingCandidates.add(candidate);
    }
  }

  static Future<void> receiveAnswer(
    RTCPeerConnection pc,
    dynamic answer,
    List<RTCIceCandidate> pendingCandidates,
  ) async {
    await pc.setRemoteDescription(
      RTCSessionDescription(answer['sdp'], answer['type']),
    );
    for (final c in pendingCandidates) {
      await pc.addCandidate(c);
    }
    pendingCandidates.clear();
  }
}

// ICE 候选批量发送：攒一小批或收集结束后发一次，避免每条候选一次 HTTP 请求
class IceCandidateBatcher {
  IceCandidateBatcher(
    this.contactId, {
    Future<void> Function(String, String, dynamic)? sendSignal,
  }) : _sendSignal = sendSignal ?? RtcHelper.sendSignal;

  final String contactId;
  final Future<void> Function(String, String, dynamic) _sendSignal;
  final List<Map<String, dynamic>> _pending = [];
  Timer? _timer;
  bool _canceled = false;
  int _retryCount = 0;

  void add(RTCIceCandidate candidate) {
    if (_canceled) return;
    _pending.add(candidate.toMap());
    if (_pending.length >= 8) {
      flush();
      return;
    }
    _timer ??= Timer(const Duration(milliseconds: 400), flush);
  }

  void flush() {
    _timer?.cancel();
    _timer = null;
    if (_canceled || _pending.isEmpty) return;
    final batch = List<Map<String, dynamic>>.of(_pending);
    _pending.clear();
    unawaited(
      _sendSignal(contactId, RTCSignalEnum.candidates, batch).then((_) {
        _retryCount = 0;
      }).catchError((_) {
        if (_canceled) return;
        // 网络失败时保留批次并退避重试；重复候选对 WebRTC 无害
        _pending.insertAll(0, batch);
        if (_timer == null) {
          final exponent = _retryCount > 4 ? 4 : _retryCount;
          if (_retryCount < 4) {
            _retryCount++;
          }
          _timer = Timer(Duration(milliseconds: 400 * (1 << exponent)), flush);
        }
      }),
    );
  }

  // 通话结束/重连时取消，丢弃未发出的候选
  void cancel() {
    _canceled = true;
    _timer?.cancel();
    _timer = null;
    _pending.clear();
    _retryCount = 0;
  }
}
