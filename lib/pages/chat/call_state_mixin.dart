import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:zchat/api/contact.dart';
import 'package:zchat/common/call_tone.dart';
import 'package:zchat/common/event_bus.dart';
import 'package:zchat/common/toast.dart';
import 'package:zchat/common/websocket.dart';
import 'package:zchat/model/chat.dart';
import 'package:zchat/model/contact.dart';
import 'package:zchat/model/enums/chat.dart';
import 'package:zchat/pages/chat/rtc_helper.dart';

/// 语音/视频通话页共用的状态机：媒体初始化、WebRTC 信令监听、重连、响铃超时、挂断
mixin CallStateMixin<T extends StatefulWidget> on State<T> {
  static const int _maxRetryCount = 2;

  bool isAccept = false;
  bool isMicOn = true;
  bool isCaller = false;
  int messageId = -1;
  bool isAgreeing = false;
  String contactId = '';
  ContactInfoRes? contactInfo;
  MediaStream? localStream;
  RTCPeerConnection? peerConnection;
  StreamSubscription<ServerMsgEvent>? streamSubscription;
  dynamic pendingOffer;
  final List<RTCIceCandidate> pendingCandidates = [];
  int retryCount = 0;
  bool isRetrying = false;
  bool isManualHangup = false;
  bool canPop = false;
  Timer? reconnectTimer;
  Timer? ringTimer;
  Timer? acceptTimeoutTimer;
  bool isStartingMedia = false;
  // 页面参数解析前先到的信令
  final List<ChatMessageRes> _earlySignals = [];
  // 已应答过的 offer 签名，避免同一 offer 重复 answer
  String? _answeredOfferSig;
  // ICE 候选批量器，挂断/重连时取消未发出的批次
  IceCandidateBatcher? _candidateBatcher;

  // 页面差异：权限、媒体约束、渲染器
  List<Permission> get callPermissions;
  String get callPermissionDeniedMessage;
  Map<String, dynamic> get callMediaConstraints;
  Future<void> onCallPageReady();
  void onLocalStreamReady();
  void onRemoteTrack(RTCPeerConnection pc);

  // 初始化页面参数、铃声、信令监听（由 State.initState 调用）
  void initCallState() {
    // 先同步订阅信令并停止 websocket 层缓存，避免页面构建/解析参数期间 offer/candidate 丢失
    _listenRtcSignals();
    setRtcListenerActive(true);
    Future.microtask(() {
      if (ModalRoute.of(context) != null) {
        final params =
            ModalRoute.of(context)!.settings.arguments as Map<String, dynamic>;
        contactId = params['contactId'];
        isCaller = params['isCaller'];
        messageId = params['messageId'];
        // 回放页面订阅前 websocket 缓存的信令（仅被叫需要，呼叫方会自己发起 offer）
        final pending = takePendingRtcSignals();
        if (!isCaller) {
          _replayPendingSignals(pending);
        }
        final early = List<ChatMessageRes>.of(_earlySignals);
        _earlySignals.clear();
        for (final msg in early) {
          _handleRtcMessage(msg);
        }
        _getContactInfo();
        if (isCaller) {
          CallTone.startWaitingTone();
        } else {
          CallTone.startRingtone();
        }
      }
    }).then((_) async {
      try {
        await onCallPageReady();
      } catch (_) {
        if (!mounted) return;
        ToastUtils.showGlobalToast(msg: '通话初始化失败');
        await callEnd(showToast: false);
        return;
      }
      if (!mounted) return;
      // 被叫方等点击接听后再申请媒体，避免来电页面提前采集音视频
      if (isCaller) {
        _startMedia();
      }
      _startRingTimeout();
    });
  }

  // 监听当前通话对端的 WebRTC 信令
  void _listenRtcSignals() {
    streamSubscription?.cancel();
    streamSubscription = eventBus.on<ServerMsgEvent<ChatMessageRes>>().listen((
      event,
    ) {
      if (event.type != ServerMsgType.chat) {
        return;
      }
      final msg = event.msg;
      // 参数尚未解析时先缓存，解析后再按对端过滤回放
      if (contactId.isEmpty) {
        _earlySignals.add(msg);
        return;
      }
      _handleRtcMessage(msg);
    });
  }

  // 回放 websocket 层缓存的信令：回放 offer/candidate，以及属于本次通话的 callEnd，
  // 忽略可能残留的上一通电话 callEnd
  void _replayPendingSignals(Iterable<ChatMessageRes> signals) {
    for (final msg in signals) {
      if (!isRtcSignalFromPeer(msg, contactId)) {
        continue;
      }
      final Map<String, dynamic> signal;
      try {
        signal = jsonDecode(msg.messageContent) as Map<String, dynamic>;
      } catch (_) {
        continue;
      }
      final type = signal['type'];
      if (type == RTCSignalEnum.offer ||
          type == RTCSignalEnum.candidate ||
          type == RTCSignalEnum.candidates) {
        _handleRtcMessage(msg);
      } else if (type == RTCSignalEnum.callEnd &&
          isRtcCallEndForMessage(signal['data'], messageId)) {
        _handleRtcMessage(msg);
      }
    }
  }

  // 处理一条对端 RTC 信令
  void _handleRtcMessage(ChatMessageRes msg) {
    // 只接受当前通话对端发来的 RTC 信令，忽略其他会话/用户伪造的 offer/callEnd
    if (!isRtcSignalFromPeer(msg, contactId)) {
      return;
    }
    final Map<String, dynamic> signal;
    try {
      signal = jsonDecode(msg.messageContent) as Map<String, dynamic>;
    } catch (_) {
      return;
    }
    final signalType = signal['type'];
    final signalData = signal['data'];
    if (signalType == RTCSignalEnum.offer) {
      pendingOffer = signalData;
      if (mounted) setState(() {});
      // 被叫已点击接听且 pc 就绪时立即应答，覆盖 offer 晚于接听到达的情况
      if (shouldAnswerOfferOnArrival(
        isCaller: isCaller,
        isAgreeing: isAgreeing,
        hasPeerConnection: peerConnection != null,
      )) {
        unawaited(_answerPendingOffer());
      }
    } else if (signalType == RTCSignalEnum.answer) {
      // 呼叫方收到应答即停止响铃计时，避免慢 ICE 连接被“无人接听”挂断
      _stopRing();
      if (isCaller && peerConnection != null) {
        unawaited(
          RtcHelper.receiveAnswer(
            peerConnection!,
            signalData,
            pendingCandidates,
          ).catchError((_) {}),
        );
      }
    } else if (signalType == RTCSignalEnum.candidate) {
      unawaited(
        RtcHelper.receiveCandidate(
          peerConnection,
          signalData,
          pendingCandidates,
        ).catchError((_) {}),
      );
    } else if (signalType == RTCSignalEnum.candidates) {
      if (signalData is List) {
        for (final candidate in signalData) {
          unawaited(
            RtcHelper.receiveCandidate(
              peerConnection,
              candidate,
              pendingCandidates,
            ).catchError((_) {}),
          );
        }
      }
    } else if (signalType == RTCSignalEnum.callEnd) {
      if (isManualHangup) {
        return;
      }
      // 只接受属于当前通话的挂断信令，忽略上一通电话的迟到信令
      if (!isRtcCallEndForMessage(signalData, messageId)) {
        return;
      }
      _beCallEnd(toast: callEndToastMessage(signalData));
    }
  }

  // 被叫应答已收到的 offer；同一 offer 只应答一次，重连新建 pc 后重置标记
  Future<void> _answerPendingOffer() async {
    final offer = pendingOffer;
    final pc = peerConnection;
    if (offer == null || pc == null) {
      return;
    }
    final sig = jsonEncode(offer);
    if (_answeredOfferSig == sig) {
      return;
    }
    _answeredOfferSig = sig;
    try {
      await RtcHelper.sendAnswer(pc, contactId, offer, pendingCandidates);
    } catch (_) {
      // 发送失败允许后续重试重发
      _answeredOfferSig = null;
    }
  }

  // 停止响铃和超时计时
  void _stopRing() {
    ringTimer?.cancel();
    ringTimer = null;
    acceptTimeoutTimer?.cancel();
    acceptTimeoutTimer = null;
    CallTone.stop();
  }

  // 被叫接听后 offer 丢失或应答未送达时，不能让页面无限停在接通中
  void _startAcceptTimeout() {
    acceptTimeoutTimer?.cancel();
    acceptTimeoutTimer = Timer(const Duration(seconds: 30), () {
      if (!shouldTimeoutAcceptWait(
        mounted: mounted,
        isManualHangup: isManualHangup,
        isAgreeing: isAgreeing,
        isAccept: isAccept,
      )) {
        return;
      }
      ToastUtils.showGlobalToast(msg: '连接超时');
      unawaited(callEnd(abnormal: true, showToast: false));
    });
  }

  // 允许退出并关闭页面
  void _closePage() {
    if (!mounted) return;
    setState(() => canPop = true);
    Navigator.pop(context);
  }

  // 启动本地媒体（失败时通知对端挂断并关闭页面）
  Future<void> _startMedia() async {
    if (peerConnection != null || isStartingMedia) return;
    isStartingMedia = true;
    try {
      await _getUserMedia();
    } catch (_) {
      if (mounted) {
        ToastUtils.showGlobalToast(msg: '通话初始化失败');
        await callEnd(showToast: false);
      }
    } finally {
      isStartingMedia = false;
    }
  }

  // 打铃 60 秒无人接听自动挂断，释放双方通话锁
  void _startRingTimeout() {
    ringTimer?.cancel();
    ringTimer = Timer(const Duration(seconds: 60), () {
      if (!mounted || isAccept || isManualHangup) return;
      ToastUtils.showGlobalToast(msg: '无人接听');
      unawaited(callEnd(showToast: false));
    });
  }

  // 获取联系人信息
  Future<void> _getContactInfo() async {
    try {
      final info = await getContactInfoApi(contactId);
      if (!mounted) return;
      if (info == null) {
        ToastUtils.showGlobalToast(msg: '没有查询到该联系人信息');
        _closePage();
        return;
      }
      contactInfo = info;
      setState(() {});
    } catch (_) {
      // request.dart 已弹提示
    }
  }

  // 获取本地媒体流
  Future<void> _getUserMedia() async {
    final isPermitted = await _requestPermission();
    if (!isPermitted || !mounted || isManualHangup) {
      return;
    }
    final stream = await navigator.mediaDevices.getUserMedia(
      callMediaConstraints,
    );
    // 权限弹窗/采集期间用户可能已挂断或退出页面，及时释放摄像头/麦克风
    if (!mounted || isManualHangup) {
      stream.dispose();
      return;
    }
    localStream = stream;
    onLocalStreamReady();
    await _setupPeerConnection();
    if (!mounted || isManualHangup || peerConnection == null) {
      return;
    }
    // 呼叫方主动发起 offer
    if (isCaller) {
      await RtcHelper.sendOffer(peerConnection!, contactId);
    }
    if (mounted) setState(() {});
  }

  // 创建并配置 PeerConnection（重连时复用）
  Future<void> _setupPeerConnection() async {
    final pc = await RtcHelper.createConnection();
    // 创建期间已挂断/退出页面：关闭新连接，避免挂断后继续占用资源
    if (!mounted || isManualHangup) {
      try {
        await pc.close();
      } catch (_) {}
      await pc.dispose();
      return;
    }
    peerConnection = pc;
    _answeredOfferSig = null;
    RtcHelper.attachLocalTracks(pc, localStream);
    _candidateBatcher?.cancel();
    _candidateBatcher = RtcHelper.attachIceCandidateSender(pc, contactId);
    onRemoteTrack(pc);
    pc.onConnectionState = (state) async {
      switch (state) {
        case RTCPeerConnectionState.RTCPeerConnectionStateConnected:
          reconnectTimer?.cancel();
          _stopRing();
          retryCount = 0;
          isAccept = true;
          CallTone.vibrate();
          if (isCaller) {
            unawaited(
              RtcHelper.sendSignal(contactId, RTCSignalEnum.established, {
                'messageId': messageId,
              }).catchError((_) {}),
            );
          }
          if (mounted) setState(() {});
          break;
        case RTCPeerConnectionState.RTCPeerConnectionStateDisconnected:
          _startReconnectDelay();
          break;
        case RTCPeerConnectionState.RTCPeerConnectionStateFailed:
          reconnectTimer?.cancel();
          _tryRetryConnection();
          break;
        case RTCPeerConnectionState.RTCPeerConnectionStateClosed:
          break;
        default:
      }
    };
  }

  void _startReconnectDelay() {
    reconnectTimer?.cancel();
    reconnectTimer = Timer(const Duration(seconds: 3), () {
      _tryRetryConnection();
    });
  }

  Future<void> _tryRetryConnection() async {
    final action = decideCallRetry(
      isManualHangup: isManualHangup,
      isRetrying: isRetrying,
      retryCount: retryCount,
      maxRetryCount: _maxRetryCount,
    );
    if (action == CallRetryAction.ignore) return;
    if (action == CallRetryAction.endCall) {
      ToastUtils.showGlobalToast(msg: '连接失败，请稍后重试');
      await callEnd(abnormal: true);
      return;
    }
    _retryConnection();
  }

  // 执行 WebRTC 重连
  Future<void> _retryConnection() async {
    if (isRetrying || isManualHangup) return;
    isRetrying = true;
    retryCount++;
    var failed = false;
    try {
      final oldPc = peerConnection;
      peerConnection = null;
      await oldPc?.close();
      oldPc?.dispose();
      await _setupPeerConnection();
      if (!mounted || isManualHangup || peerConnection == null) return;
      if (isCaller) {
        await RtcHelper.sendOffer(peerConnection!, contactId);
      } else {
        // 被叫重连只重新应答已有 offer，不主动发 offer
        await _answerPendingOffer();
      }
    } catch (_) {
      failed = true;
    } finally {
      isRetrying = false;
    }
    // 失败后继续走重试计数逻辑（超过次数会异常挂断释放双方通话锁）
    if (failed && mounted && !isManualHangup) {
      await _tryRetryConnection();
    }
  }

  Future<bool> _requestPermission() async {
    final res = await callPermissions.request();
    for (final status in res.values) {
      if (!status.isGranted) {
        ToastUtils.showGlobalToast(
          msg: status.isPermanentlyDenied
              ? '请在系统设置中开启权限'
              : callPermissionDeniedMessage,
          duration: const Duration(milliseconds: 1500),
        );
        unawaited(callEnd(showToast: false));
        return false;
      }
    }
    return true;
  }

  Future<void> _beCallEnd({String toast = '对方已挂断'}) async {
    isManualHangup = true;
    reconnectTimer?.cancel();
    _candidateBatcher?.cancel();
    _stopRing();
    CallTone.vibrate();
    await peerConnection?.close();
    await ToastUtils.showGlobalToastAsync(
      msg: toast,
      duration: const Duration(seconds: 1),
    );
    pendingOffer = null;
    _closePage();
  }

  // 主动挂断通话（abnormal=true 表示异常挂断，如重连失败）
  Future<void> callEnd({bool abnormal = false, bool showToast = true}) async {
    if (isManualHangup) return;
    isManualHangup = true;
    reconnectTimer?.cancel();
    _candidateBatcher?.cancel();
    _stopRing();
    CallTone.vibrate();
    try {
      await RtcHelper.sendSignal(contactId, RTCSignalEnum.callEnd, {
        'messageId': messageId,
        'abnormal': abnormal,
      });
    } catch (_) {
      // 信令失败也要关闭本地页面，服务端会靠短锁/心跳超时清理通话锁
    }
    try {
      await peerConnection?.close();
    } catch (_) {}
    localStream?.getTracks().forEach((track) => track.stop());
    if (showToast) {
      await ToastUtils.showGlobalToastAsync(
        msg: '已挂断',
        duration: const Duration(seconds: 1),
      );
    }
    pendingOffer = null;
    _closePage();
  }

  void toggleMic() {
    setState(() => isMicOn = !isMicOn);
    localStream?.getAudioTracks().forEach((track) {
      track.enabled = isMicOn;
    });
  }

  // 接听：先确保本地媒体和 PeerConnection 就绪；被叫只应答呼叫方的 offer，不主动发 offer
  Future<void> acceptCall() async {
    if (isAgreeing || isManualHangup) return;
    // 用户点击接听后立即停止响铃和超时计时，慢设备初始化期间不会被自动挂断
    _stopRing();
    setState(() => isAgreeing = true);
    try {
      if (peerConnection == null) {
        await _startMedia();
      }
      if (!mounted || peerConnection == null) {
        if (mounted) setState(() => isAgreeing = false);
        return;
      }
      if (!isCaller) {
        // 媒体/权限初始化完成后才开始等 offer/连接超时，避免慢权限弹窗误挂断
        _startAcceptTimeout();
      }
      final action = decideAcceptAction(
        isCaller: isCaller,
        hasPendingOffer: pendingOffer != null,
        hasPeerConnection: peerConnection != null,
      );
      if (action == CallAcceptAction.sendAnswer) {
        await _answerPendingOffer();
      }
      // offer 尚未到达时等待信令监听器在收到 offer 后自动应答
    } catch (_) {
      if (mounted) setState(() => isAgreeing = false);
    }
  }

  void disposeCallState() {
    reconnectTimer?.cancel();
    ringTimer?.cancel();
    acceptTimeoutTimer?.cancel();
    streamSubscription?.cancel();
    _candidateBatcher?.cancel();
    _candidateBatcher = null;
    setRtcListenerActive(false);
    _earlySignals.clear();
    pendingOffer = null;
    _answeredOfferSig = null;
    peerConnection?.dispose();
    localStream?.getTracks().forEach((track) => track.stop());
    localStream?.dispose();
    CallTone.stop();
  }
}
