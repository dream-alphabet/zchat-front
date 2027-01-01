import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:zchat/api/chat.dart';
import 'package:zchat/common/constants.dart';
import 'package:zchat/common/event_bus.dart';
import 'package:zchat/common/message.dart';
import 'package:zchat/common/utils.dart';
import 'package:zchat/model/chat.dart';
import 'package:zchat/model/contact.dart';
import 'package:zchat/model/server_msg.dart';
import 'package:zchat/model/enums/chat.dart';
import 'package:zchat/model/enums/contact.dart';
import 'package:zchat/routes/index.dart';
import 'package:zchat/stores/message.dart';
import 'package:zchat/stores/session.dart';
import 'package:zchat/stores/contact.dart';
import 'package:zchat/stores/token.dart';
import 'package:zchat/stores/user.dart';
import 'package:zchat/widgets/contact_avatar.dart';
import 'package:zchat/widgets/moments_background.dart';

/// WebSocket状态
enum SocketStatus {
  socketStatusConnecting, // 连接中
  socketStatusConnected, // 已连接
  socketStatusFailed, // 失败
  socketStatusClosed, // 连接关闭
}

// 全局可监听的 Socket 状态：离线横幅、帮助页使用；初始置为连接中，避免启动即闪横幅
final ValueNotifier<SocketStatus> socketStatusNotifier = ValueNotifier(
  SocketStatus.socketStatusConnecting,
);

// websocket连接地址
const websocketUrl = GlobalConstants.wsUrl;

// 重连退避：3s 起步逐次翻倍，30s 封顶，避免断网时高频重连
int reconnectDelayMs(int attempt) {
  const base = 3000;
  const cap = 30000;
  final shift = attempt <= 1 ? 0 : (attempt - 1 > 4 ? 4 : attempt - 1);
  final ms = base << shift;
  return ms > cap ? cap : ms;
}

class WebSocketUtility {
  /// 单例对象
  static final WebSocketUtility _socket = WebSocketUtility._internal();

  /// 内部构造方法
  WebSocketUtility._internal();

  /// 获取单例
  factory WebSocketUtility() {
    return _socket;
  }

  WebSocketChannel? _webSocket; // WebSocket
  String? _socketToken; // 当前连接绑定的登录凭证，4001 清理时只清这一个
  bool _handlingUnauthorizedClose = false;
  StreamSubscription<dynamic>? _subscription; // 当前连接的消息订阅
  SocketStatus _socketStatus = SocketStatus.socketStatusClosed;
  void _setStatus(SocketStatus status) {
    _socketStatus = status;
    socketStatusNotifier.value = status;
  }

  Timer? _heartBeat; // 心跳定时器
  final int _heartInterval = 5 * 1000; // 心跳间隔
  // 用单调时钟记录最近一次收到服务端帧的时间（含心跳回执），避免用户改系统时间误触发重连
  final Stopwatch _sinceLastFrame = Stopwatch()..start();
  int _reconnectTimes = 0; // 当前重连次数
  Timer? _reconnectTimer; // 重连定时器

  Function? _onError; // 改为可空，避免late初始化问题
  Function? _onOpen;
  void Function(dynamic)? _onMessage;

  /// 初始化WebSocket
  void initWebSocket({
    required Function onOpen,
    required void Function(dynamic) onMessage,
    required Function onError,
  }) {
    _onOpen = onOpen;
    _onMessage = onMessage;
    _onError = onError;
    openSocket();
  }

  /// 开启WebSocket连接
  void openSocket() {
    final token = tokenManager.getToken();
    if (token.isEmpty) {
      return;
    }

    // 如果已有连接，先关闭
    closeSocket();

    _setStatus(SocketStatus.socketStatusConnecting);

    final url = websocketUrl;
    _socketToken = token;

    try {
      // token 放请求头，避免出现在 URL 与访问日志里
      final socket = IOWebSocketChannel.connect(
        Uri.parse(url),
        headers: {'token': token},
      );
      _webSocket = socket;

      // 监听连接就绪
      socket.ready
          .then((_) {
            // 旧连接/已关闭连接的 ready 回调不再处理
            if (_webSocket != socket) {
              socket.sink.close();
              return;
            }
            _setStatus(SocketStatus.socketStatusConnected);
            _sinceLastFrame.reset();
            _reconnectTimes = 0; // 重置重连计数

            // 取消重连定时器
            _reconnectTimer?.cancel();
            _reconnectTimer = null;

            // 执行开启回调
            _onOpen?.call();

            // 启动心跳
            initHeartBeat();

            // 监听消息（放到这里确保连接成功后才开始监听）
            _subscription = socket.stream.listen(
              (data) {
                if (_webSocket == socket) {
                  _sinceLastFrame.reset();
                  _onMessage?.call(data);
                }
              },
              onError: (error) {
                if (_webSocket == socket) {
                  webSocketOnError(error);
                }
              },
              onDone: () {
                // 只有当前连接关闭才触发重连，避免旧连接误伤新连接
                if (_webSocket == socket) {
                  unawaited(webSocketOnDone());
                }
              },
            );
          })
          .catchError((error) {
            if (_webSocket == socket) {
              webSocketOnError(error);
            }
          });
    } catch (e) {
      webSocketOnError(e);
    }
  }

  // 4001 表示登录态被服务端撤销（别处登录/退出/token失效）：清理本地登录态并回登录页
  Future<void> _handleUnauthorizedClose() async {
    if (_handlingUnauthorizedClose) return;
    _handlingUnauthorizedClose = true;
    _setStatus(SocketStatus.socketStatusClosed);
    destroyHeartBeat();
    final failedToken = _socketToken ?? tokenManager.getToken();
    final hadToken = tokenManager.getToken().isNotEmpty;
    try {
      await clearLocalSessionIfMatches(failedToken);
      // 主动退出或期间已登录新账号时不重复跳转
      if (!hadToken || tokenManager.getToken().isNotEmpty) {
        return;
      }
      final navigator = globalNavigatorKey.currentState;
      if (navigator != null) {
        navigator.pushNamedAndRemoveUntil(RoutePath.login, (_) => false);
      }
    } finally {
      _handlingUnauthorizedClose = false;
    }
  }

  /// WebSocket关闭连接回调
  Future<void> webSocketOnDone() async {
    // 无论连接处于哪个状态，4001 都停止重连并回登录页
    if (_webSocket?.closeCode == 4001) {
      await _handleUnauthorizedClose();
      return;
    }
    // 只有当前是连接状态才标记为关闭并重连（避免重复重连）
    if (_socketStatus == SocketStatus.socketStatusConnected) {
      _setStatus(SocketStatus.socketStatusClosed);
      destroyHeartBeat(); // 连接关闭时销毁心跳
      reconnect();
    }
  }

  /// WebSocket连接错误回调
  void webSocketOnError(dynamic error) {
    print('WebSocket错误: $error');
    _setStatus(SocketStatus.socketStatusFailed);
    // 握手阶段就被 4001 关闭时 ready 可能直接报错，也要按登录态失效处理而不是无限重连
    if (_webSocket?.closeCode == 4001) {
      unawaited(_handleUnauthorizedClose());
      return;
    }
    _onError?.call(error.toString());

    destroyHeartBeat(); // 出错时销毁心跳
    reconnect();
  }

  /// 初始化心跳
  void initHeartBeat() {
    destroyHeartBeat(); // 先销毁旧的心跳

    _heartBeat = Timer.periodic(Duration(milliseconds: _heartInterval), (
      timer,
    ) {
      if (_socketStatus == SocketStatus.socketStatusConnected) {
        // 超过 15 秒没收到任何帧（含心跳回执），说明 TCP 可能已半开，主动重建连接
        if (_sinceLastFrame.elapsed > const Duration(seconds: 15)) {
          print('WebSocket心跳超时，主动重连');
          closeSocket();
          reconnect();
          return;
        }
        sentHeart();
      } else {
        destroyHeartBeat();
      }
    });
  }

  /// 发送心跳
  void sentHeart() {
    sendMessage('heartbeat');
  }

  /// 销毁心跳
  void destroyHeartBeat() {
    if (_heartBeat != null) {
      _heartBeat?.cancel();
      _heartBeat = null;
    }
  }

  /// 关闭WebSocket
  void closeSocket() {
    // 销毁心跳
    destroyHeartBeat();

    // 取消重连
    _reconnectTimer?.cancel();
    _reconnectTimer = null;

    // 取消旧连接的消息监听，防止旧连接 onDone 干扰新连接
    _subscription?.cancel();
    _subscription = null;

    // 关闭连接
    _webSocket?.sink.close();
    _webSocket = null;
    _socketToken = null;

    _setStatus(SocketStatus.socketStatusClosed);
  }

  /// 发送WebSocket消息
  void sendMessage(dynamic message) {
    if (_socketStatus != SocketStatus.socketStatusConnected) {
      print('发送失败，当前状态: $_socketStatus');
      return;
    }

    try {
      _webSocket?.sink.add(message);
    } catch (e) {
      print('发送消息异常: $e');
    }
  }

  /// 重连机制
  void reconnect() {
    // 正在重连中
    if (_reconnectTimer != null) {
      return;
    }

    _reconnectTimes++;
    final delayMs = reconnectDelayMs(_reconnectTimes);
    print('准备第 $_reconnectTimes 次重连，${delayMs}ms 后');

    // 使用一次性Timer，而不是periodic！
    _reconnectTimer = Timer(Duration(milliseconds: delayMs), () {
      _reconnectTimer = null; // 清除定时器引用
      openSocket();
    });
  }
}

// 工具类实例
final _utility = WebSocketUtility();

// 处理聊天消息
void _handleChatMsg(
  dynamic msg, {
  Map<String, int>? syncCoveredThrough,
  Map<String, int>? frameReadEpochs,
  Set<String>? clearedReadSessions,
}) {
  // 聊天消息本体
  final message = ChatMessageRes.fromJson(msg);
  // 消息store
  final messageStore = Get.find<MessageController>();
  // 会话store
  final sessionStore = Get.find<ChatSessionStore>();
  final readClearedDuringSync =
      clearedReadSessions?.contains(message.sessionId) ?? false;
  final arrivedBeforeReadClear =
      readClearedDuringSync &&
      (frameReadEpochs?[message.sessionId] ?? 0) !=
          (messageStore.sessionReadEpochs[message.sessionId] ?? 0);
  final coveredThrough = readClearedDuringSync
      ? null
      : syncCoveredThrough?[message.sessionId] ??
            (_unreadWatermarkToken == tokenManager.getToken()
                ? _unreadSyncWatermarks[message.sessionId]
                : null);
  final bool isNewMessage;
  if (arrivedBeforeReadClear) {
    // 帧在用户清未读前到达但一直缓冲，回放时按已读处理，不能计未读
    messageStore.noteSessionMessage(message.sessionId, message.messageId);
    isNewMessage = false;
  } else if (coveredThrough != null && message.messageId <= coveredThrough) {
    // 同步结果已统计过该会话到这个 id 的消息，回放时只推进游标不再加未读
    messageStore.noteSessionMessage(message.sessionId, message.messageId);
    isNewMessage = false;
  } else {
    // 实时消息按精确 id 去重，乱序到达的不同 id 仍需计数
    isNewMessage = messageStore.consumeLiveSessionMessage(
      message.sessionId,
      message.messageId,
    );
  }
  // 用户store
  final userController = Get.find<UserController>();
  // 联系人store
  final userContactController = Get.find<UserContactController>();
  // 类型为文本或媒体文件, 如果不是当前活跃会话的消息，弹出消息提示
  // 会话id
  final sessionId = message.sessionId;
  if ([
    MessageTypeEnum.text.type,
    MessageTypeEnum.file.type,
    MessageTypeEnum.systemNotice.type,
    MessageTypeEnum.personCard.type,
    MessageTypeEnum.voice.type,
    MessageTypeEnum.chatRecord.type,
  ].contains(message.messageType)) {
    // 联系人类型
    final contactType = message.contactType;
    // 消息内容
    String messageContent = message.messageContent;
    // 消息类型
    final messageType = message.messageType;
    // 如果是群聊，需要再做一下处理
    if (contactType == UserContactTypeEnum.group &&
        messageType != MessageTypeEnum.systemNotice.type) {
      messageContent = '${message.sendUserNickname}: $messageContent';
    }
    // 不是正在活跃的会话，消息提示和新增消息未读数量
    if (message.sessionId != activeSessionId &&
        message.sendUserId != userController.userInfo.value?.userId) {
      final contactId = contactType == UserContactTypeEnum.group
          ? message.contactId
          : message.sendUserId;
      // 根据发送方的contactId获取备注
      final contact = userContactController.getUserContact(contactId ?? '');
      // 未读同步已经统计过的消息或重复推送不能再加一次未读/提示
      if (isNewMessage) {
        messageStore.addSessionUnreadCount(sessionId);
        // 消息免打扰的会话不弹提示（未读数量正常增加）
        final isDisturb = contact?.disturb == DisturbStatusEnum.open;
        if (!isDisturb) {
          // 展示消息提示
          MessageUtils.show(
            contactId: contactId ?? '',
            contactName: contact?.contactName ?? '...',
            msg: messageContent,
            sendTime: message.sendTime,
            onTap: () {
              // 跳转到聊天消息页面
              navigateToPage(
                RoutePath.chatMessage,
                arguments: {
                  'contactId': contactId,
                  'contactType': contactType,
                  'sessionId': sessionId,
                },
              );
            },
          );
        }
      }
    } else if (message.sessionId == activeSessionId &&
        !activeSessionAtLatest &&
        message.sendUserId != userController.userInfo.value?.userId) {
      // 当前聊天页停在历史消息或搜索定位页时，新消息仍未读
      if (isNewMessage) {
        messageStore.addSessionUnreadCount(sessionId);
      }
    }
    // 更新会话的lastMessage和lastReceiveTime
    sessionStore.updateLastMessage(sessionId, messageContent, message.sendTime);
  }
  // 通话页还没打开时先缓存对端发来的 RTC 信令（offer/candidate），等页面订阅后回放
  if (message.messageType == MessageTypeEnum.rtcSignal.type &&
      !_rtcListenerActive) {
    _pendingRtcSignals.add(message);
    if (_pendingRtcSignals.length > 100) {
      _pendingRtcSignals.removeAt(0);
    }
  }
  // 正在通话/来电页面时忽略新的来电消息，避免叠加两个通话页抢摄像头麦克风
  final isIncomingCall =
      message.messageType == MessageTypeEnum.videoCall.type ||
      message.messageType == MessageTypeEnum.voiceCall.type;
  if (isIncomingCall && _rtcListenerActive) {
    return;
  }
  // 通知对应的页面(可能是聊天页面或者语音/视频通话页面)
  eventBus.fire(ServerMsgEvent(type: ServerMsgType.chat, msg: message));
  // 如果是视频通话，跳转到视频通话页面
  if (message.messageType == MessageTypeEnum.videoCall.type) {
    navigateToPage(
      RoutePath.videoCall,
      arguments: {
        'isCaller': false,
        'contactId': message.sendUserId,
        'messageId': message.messageId,
      },
    );
    // 更新会话的lastMessage和lastReceiveTime
    sessionStore.updateLastMessage(
      sessionId,
      message.messageContent,
      message.sendTime,
    );
  } else if (message.messageType == MessageTypeEnum.voiceCall.type) {
    navigateToPage(
      RoutePath.voiceCall,
      arguments: {
        'isCaller': false,
        'contactId': message.sendUserId,
        'messageId': message.messageId,
      },
    );
    // 更新会话的lastMessage和lastReceiveTime
    sessionStore.updateLastMessage(
      sessionId,
      message.messageContent,
      message.sendTime,
    );
  }
}

// 处理联系人申请
void _handleContactApply(
  dynamic msg, {
  int? syncLastApplyId,
  Map<String, int>? frameReadEpochs,
  Set<String>? clearedReadSessions,
}) {
  // 联系人申请
  final apply = ContactApplyRes.fromJson(msg);
  // 消息store
  final messageStore = Get.find<MessageController>();
  final bool isNewApply;
  final readClearedDuringSync =
      clearedReadSessions?.contains(UnreadType.contactApply) ?? false;
  final arrivedBeforeReadClear =
      readClearedDuringSync &&
      (frameReadEpochs?[UnreadType.contactApply] ?? 0) !=
          (messageStore.sessionReadEpochs[UnreadType.contactApply] ?? 0);
  final watermark = readClearedDuringSync
      ? null
      : syncLastApplyId ??
            (_unreadWatermarkToken == tokenManager.getToken()
                ? _unreadApplyWatermark
                : null);
  if (arrivedBeforeReadClear) {
    messageStore.noteContactApplyId(apply.applyId);
    isNewApply = false;
  } else if (watermark != null && apply.applyId <= watermark) {
    messageStore.noteContactApplyId(apply.applyId);
    isNewApply = false;
  } else {
    isNewApply = messageStore.consumeLiveContactApply(apply.applyId);
  }
  // 页面被详情页盖住但仍挂载时也要更新列表，避免返回后看不到新申请
  eventBus.fire(ServerMsgEvent(type: ServerMsgType.contactApply, msg: apply));
  // 如果不在联系人申请页面，消息提示并计未读
  if (activeSessionId != UnreadType.contactApply && isNewApply) {
    MessageUtils.show(
      msg: apply.applyInfo,
      contactId: apply.applyUserId,
      contactName: apply.contactName,
      sendTime: apply.applyTime,
      onTap: () {
        // 跳转到联系人申请页面
        navigateToPage(RoutePath.newFriend);
      },
    );
    // 新增联系人申请未读数量
    messageStore.addUnreadCount(UnreadType.contactApply);
  }
}

// 处理新增联系人
void _handleAddContact(dynamic msg) {
  final message = AddContactMsg.fromJson(msg);
  // 联系人store
  final contactStore = Get.find<UserContactController>();
  // 会话store
  final sessionStore = Get.find<ChatSessionStore>();
  _rosterEpoch++;
  // 新增联系人（store 内按 id 幂等）
  contactStore.addContact(message.contactType, message.contact);
  // 新增会话
  sessionStore.addSession(message.session);
}

// 处理撤回消息
void _handleRecallMessage(dynamic msg) {
  final message = ChatMessageRes.fromJson(msg);
  final userController = Get.find<UserController>();
  // 会话store
  final sessionStore = Get.find<ChatSessionStore>();
  // 联系人store
  final userContactController = Get.find<UserContactController>();
  // 如果是自己发送的消息，不需要处理
  if (message.sendUserId == userController.userInfo.value?.userId) {
    return;
  }
  // 会话id
  final sessionId = message.sessionId;
  // 当前时间
  final now = DateTime.now().millisecondsSinceEpoch;
  // 只有撤回的是会话最新一条（或本地没有更新的消息记录）时才更新会话摘要，避免历史消息撤回把会话顶到最前
  final sessionIndex = sessionStore.sessionList.indexWhere(
    (s) => s.sessionId == sessionId,
  );
  final session = sessionIndex == -1
      ? null
      : sessionStore.sessionList[sessionIndex];
  final isLatest =
      session == null ||
      session.lastReceiveTime == null ||
      message.sendTime >= session.lastReceiveTime!;
  // 如果用户在聊天消息页面
  if (activeSessionId == sessionId) {
    // 通知聊天消息页面
    eventBus.fire(
      ServerMsgEvent(type: ServerMsgType.recallMessage, msg: message),
    );
  } else {
    // 不在聊天消息页面，发送一条通知
    // 联系人类型
    final contactType = message.contactType;
    final contactId = contactType == UserContactTypeEnum.group
        ? message.contactId
        : message.sendUserId;
    final contact = userContactController.getUserContact(contactId ?? '');
    // 免打扰会话和普通消息一样不弹提示
    if (contact?.disturb != DisturbStatusEnum.open) {
      // 展示消息提示
      MessageUtils.show(
        contactId: contactId ?? '',
        contactName: contact?.contactName ?? '...',
        msg: '${message.sendUserNickname}已撤回一条消息',
        sendTime: now,
        onTap: () {
          // 跳转到聊天消息页面
          navigateToPage(
            RoutePath.chatMessage,
            arguments: {
              'contactId': contactId,
              'contactType': contactType,
              'sessionId': sessionId,
            },
          );
        },
      );
    }
  }
  if (isLatest) {
    // 更新会话lastMessage
    sessionStore.updateLastMessage(
      sessionId,
      '${message.sendUserNickname}已撤回一条消息',
      message.sendTime,
    );
  }
}

// 处理解散群聊
void _handleDissolveGroup(dynamic msg) {
  // 消息内容
  final message = ChatMessageRes.fromJson(msg);
  // 会话store
  final sessionStore = Get.find<ChatSessionStore>();
  // 用户store
  final userController = Get.find<UserController>();
  final sessionId = message.sessionId;
  // 如果不存在对应会话或者是自己解散的群聊
  if (!sessionStore.hasSession(sessionId) ||
      userController.userInfo.value?.userId == message.sendUserId) {
    return;
  }
  // 通知消息
  _notifyGroupMessage(message, sessionId, ServerMsgType.dissolveGroup);
}

// 处理更新群聊信息
void _handleUpdateGroup(dynamic msg) {
  // 联系人store
  final contactStore = Get.find<UserContactController>();
  // 会话store
  final sessionStore = Get.find<ChatSessionStore>();
  final groupId = msg['groupId'];
  final sessionId = msg['sessionId'];
  final groupName = (msg['groupName'] as String?) ?? '';
  final messageList = ((msg['messageList'] as List?) ?? const [])
      .map((msg) => ChatMessageRes.fromJson(msg))
      .toList();
  // 更新了群名称
  if (groupName.isNotEmpty) {
    contactStore.updateGroupName(groupId, groupName);
    sessionStore.updateContactName(groupName, sessionId: sessionId);
  }
  // 通知消息
  for (final message in messageList) {
    _notifyGroupMessage(message, sessionId, ServerMsgType.chat);
  }
  if (sessionId == activeSessionId && groupName.isNotEmpty) {
    eventBus.fire(
      ServerMsgEvent(type: ServerMsgType.updateGroup, msg: groupName),
    );
  }
}

// 处理头像或朋友圈背景更新
void _handleProfileUpdate(dynamic msg) {
  final userId = msg['userId'] as String?;
  if (userId == null || userId.isEmpty) {
    return;
  }
  AvatarGlobal.refresh(userId);
  MomentsBackgroundVersion.refresh(userId);
  eventBus.fire(ServerMsgEvent(type: ServerMsgType.profileUpdate, msg: userId));
}

void _handleContactStatusUpdate(dynamic msg) {
  if (msg is! Map) return;
  final contactId = msg['contactId'];
  final status = msg['status'];
  if (contactId is! String || contactId.isEmpty || status is! int) return;
  if (Get.isRegistered<UserContactController>()) {
    Get.find<UserContactController>().updateStatus(contactId, status);
  }
  eventBus.fire(ServerMsgEvent(type: ServerMsgType.contactStatusUpdate, msg: msg));
}

// 通话页尚未订阅时的 RTC 信令缓存
bool _rtcListenerActive = false;
final List<ChatMessageRes> _pendingRtcSignals = [];
// 未读同步请求在途时先缓存实时帧，同步结果落地后再回放，避免同一消息被同步和推送各计一次
// 记录当前缓冲所属账号 token，切号时旧同步的 finally 不能清掉新账号的缓冲
String? _unreadSyncBufferToken;
final List<_BufferedServerMsg> _unreadSyncBufferedMessages = [];
// 最近一次未读同步已统计到的最大消息/申请 id，同步结束后迟到的旧帧仍按水位抑制未读
String? _unreadWatermarkToken;
final Map<String, int> _unreadSyncWatermarks = {};
int? _unreadApplyWatermark;

class _BufferedServerMsg {
  final dynamic msg;
  final Map<String, int> readEpochs;

  const _BufferedServerMsg(this.msg, this.readEpochs);
}

// 通话页订阅/退订信令时调用；退订时清空缓存避免残留信令影响下一次通话
void setRtcListenerActive(bool active) {
  _rtcListenerActive = active;
  if (!active) {
    _pendingRtcSignals.clear();
  }
}

List<ChatMessageRes> takePendingRtcSignals() {
  final pending = List<ChatMessageRes>.of(_pendingRtcSignals);
  _pendingRtcSignals.clear();
  return pending;
}

// 最近一次按用户刷新头像/背景版本的时间，短暂重连不重复清空全部图片缓存
final Map<String, int> _lastProfileRefreshAt = {};
const int _profileRefreshIntervalMs = 30 * 1000;

// 重连后刷新已加载联系人的头像/背景缓存，补偿离线期间错过的 profileUpdate 推送
void _refreshKnownProfiles() {
  final ids = <String>{};
  if (Get.isRegistered<UserController>()) {
    final userId = Get.find<UserController>().userInfo.value?.userId;
    if (userId != null && userId.isNotEmpty) {
      ids.add(userId);
    }
  }
  if (Get.isRegistered<UserContactController>()) {
    final store = Get.find<UserContactController>();
    for (final contact in store.userList) {
      ids.add(contact.contactId);
    }
    for (final group in store.groupList) {
      ids.add(group.contactId);
    }
  }
  final now = DateTime.now().millisecondsSinceEpoch;
  for (final id in ids) {
    final last = _lastProfileRefreshAt[id];
    if (last != null && now - last < _profileRefreshIntervalMs) {
      continue;
    }
    _lastProfileRefreshAt[id] = now;
    AvatarGlobal.refresh(id);
    MomentsBackgroundVersion.refresh(id);
  }
}

// 应用数据同步：首载与 WS 重连共用，并发调用合并为一次
Future<void>? _appDataSyncFuture;
String? _appDataSyncToken;
// 本次登录是否已处理首次 WS 连接（首次列表由 MainPage 加载，避免重复请求）
bool _firstOpenHandled = false;
// 联系人/会话成员变更计数：推送到达时递增，用于发现拉取列表期间发生的并发变更
int _rosterEpoch = 0;
// 最近一次 syncAppData 是否全部请求成功（失败时首次 WS 连接要补拉一次列表）
bool _lastSyncOk = false;

Future<void> syncAppData() {
  final token = tokenManager.getToken();
  if (token.isEmpty) {
    return Future.value();
  }
  final existing = _appDataSyncFuture;
  if (existing != null && _appDataSyncToken == token) {
    return existing;
  }
  late final Future<void> future;
  future = _doSyncAppData().whenComplete(() {
    if (identical(_appDataSyncFuture, future)) {
      _appDataSyncFuture = null;
      _appDataSyncToken = null;
    }
  });
  _appDataSyncFuture = future;
  _appDataSyncToken = token;
  return future;
}

// 同步用户信息、联系人、群、会话，补偿离线期间错过的 ADD_CONTACT/DELETE_CONTACT 等推送
Future<void> _doSyncAppData() async {
  final syncToken = tokenManager.getToken();
  if (syncToken.isEmpty) {
    return;
  }
  bool authUnchanged() => tokenManager.getToken() == syncToken;
  var ok = true;
  if (Get.isRegistered<UserController>()) {
    await Get.find<UserController>()
        .getUserInfo(expectedToken: syncToken)
        .catchError((_) {
          ok = false;
        });
    if (!authUnchanged()) return;
  }
  // 拉取联系人/群/会话期间若有推送改动了名单，整表响应可能是旧数据，重拉一次避免覆盖掉新变更
  for (var attempt = 0; attempt < 3; attempt++) {
    final epoch = _rosterEpoch;
    if (Get.isRegistered<UserContactController>()) {
      final store = Get.find<UserContactController>();
      await store.getUserContactList(expectedToken: syncToken).catchError((_) {
        ok = false;
      });
      if (!authUnchanged()) return;
      await store.getGroupList(expectedToken: syncToken).catchError((_) {
        ok = false;
      });
      if (!authUnchanged()) return;
    }
    if (Get.isRegistered<ChatSessionStore>()) {
      await Get.find<ChatSessionStore>()
          .getSessionList(expectedToken: syncToken)
          .catchError((_) {
            ok = false;
          });
      if (!authUnchanged()) return;
    }
    if (epoch == _rosterEpoch) {
      break;
    }
  }
  // 聊天消息和好友申请用客户端游标统计未同步的部分，避免快速重连跳过同时间戳批次
  if (Get.isRegistered<MessageController>()) {
    if (!authUnchanged()) return;
    final messageStore = Get.find<MessageController>();
    final requestReadEpochs = messageStore.sessionReadEpochs;
    final requestAuthGeneration = messageStore.authGeneration;
    _unreadSyncBufferToken = syncToken;
    _unreadSyncBufferedMessages.clear();
    var buffered = const <_BufferedServerMsg>[];
    var coveredThrough = const <String, int>{};
    int? syncedApplyId;
    try {
      final items = await syncUnreadCountsApi(
        messageStore.seenMessageIds,
        messageStore.lastContactApplyId,
      );
      if (authUnchanged() &&
          messageStore.authGeneration == requestAuthGeneration) {
        messageStore.applyUnreadSync(items, requestReadEpochs);
        if (_unreadWatermarkToken != syncToken) {
          _unreadWatermarkToken = syncToken;
          _unreadSyncWatermarks.clear();
          _unreadApplyWatermark = null;
        }
        final covered = <String, int>{};
        for (final raw in items) {
          if (raw is! Map) continue;
          final sessionId = raw['sessionId'];
          final lastId = (raw['lastMessageId'] as num?)?.toInt();
          if (sessionId is! String || lastId == null || lastId <= 0) continue;
          // 同步期间用户清过未读，这笔计数已被 applyUnreadSync 跳过，也不能写入水位
          if ((requestReadEpochs[sessionId] ?? 0) !=
              (messageStore.sessionReadEpochs[sessionId] ?? 0)) {
            continue;
          }
          if (sessionId == UnreadType.contactApply) {
            syncedApplyId = lastId;
            if (lastId > (_unreadApplyWatermark ?? 0)) {
              _unreadApplyWatermark = lastId;
            }
          } else {
            covered[sessionId] = lastId;
            if (lastId > (_unreadSyncWatermarks[sessionId] ?? 0)) {
              _unreadSyncWatermarks[sessionId] = lastId;
            }
          }
        }
        coveredThrough = covered;
      }
    } catch (_) {
      if (authUnchanged()) {
        ok = false;
      }
    } finally {
      // 切号后新账号同步可能已接管缓冲，旧同步只清理自己持有的那份
      if (_unreadSyncBufferToken == syncToken) {
        _unreadSyncBufferToken = null;
        buffered = List<_BufferedServerMsg>.of(_unreadSyncBufferedMessages);
        _unreadSyncBufferedMessages.clear();
      }
    }
    if (authUnchanged() &&
        messageStore.authGeneration == requestAuthGeneration) {
      final currentReadEpochs = messageStore.sessionReadEpochs;
      final clearedReadSessions = <String>{
        for (final key in {
          ...requestReadEpochs.keys,
          ...currentReadEpochs.keys,
        })
          if ((requestReadEpochs[key] ?? 0) != (currentReadEpochs[key] ?? 0))
            key,
      };
      for (final item in buffered) {
        handleServerMsg(
          item.msg,
          syncCoveredThrough: coveredThrough,
          syncLastApplyId: syncedApplyId,
          frameReadEpochs: item.readEpochs,
          clearedReadSessions: clearedReadSessions,
        );
      }
    }
  }
  if (authUnchanged()) {
    _lastSyncOk = ok;
  }
}

// 处理删除联系人/退出群聊
void _handleDeleteContact(dynamic msg) {
  final contactId = msg['contactId'] as String?;
  final contactType = msg['contactType'] as int?;
  if (contactId == null || contactType == null) {
    return;
  }
  final contactStore = Get.find<UserContactController>();
  final sessionStore = Get.find<ChatSessionStore>();
  _rosterEpoch++;
  contactStore.del(contactId, contactType);
  sessionStore.delSession(contactId);
  eventBus.fire(ServerMsgEvent(type: ServerMsgType.deleteContact, msg: msg));
}

// 处理服务器推送的消息
void handleServerMsg(
  dynamic msg, {
  Map<String, int>? syncCoveredThrough,
  int? syncLastApplyId,
  Map<String, int>? frameReadEpochs,
  Set<String>? clearedReadSessions,
}) {
  final bufferToken = _unreadSyncBufferToken;
  if (bufferToken != null && bufferToken == tokenManager.getToken()) {
    if (msg != 'heartbeat') {
      final epochs = Get.isRegistered<MessageController>()
          ? Get.find<MessageController>().sessionReadEpochs
          : const <String, int>{};
      _unreadSyncBufferedMessages.add(_BufferedServerMsg(msg, epochs));
    }
    return;
  }
  // 服务端心跳回执不是 JSON，也不能让坏包打断整个监听
  if (msg == 'heartbeat') {
    return;
  }
  try {
    final serverMsg = ServerMsgEvent.fromJson(jsonDecode(msg));
    // 聊天消息
    if (serverMsg.type == ServerMsgType.chat) {
      _handleChatMsg(
        serverMsg.msg,
        syncCoveredThrough: syncCoveredThrough,
        frameReadEpochs: frameReadEpochs,
        clearedReadSessions: clearedReadSessions,
      );
    } else if (serverMsg.type == ServerMsgType.contactApply) {
      // 联系人申请
      _handleContactApply(
        serverMsg.msg,
        syncLastApplyId: syncLastApplyId,
        frameReadEpochs: frameReadEpochs,
        clearedReadSessions: clearedReadSessions,
      );
    } else if (serverMsg.type == ServerMsgType.addContact) {
      // 新增联系人
      _handleAddContact(serverMsg.msg);
    } else if (serverMsg.type == ServerMsgType.recallMessage) {
      // 撤回消息
      _handleRecallMessage(serverMsg.msg);
    } else if (serverMsg.type == ServerMsgType.dissolveGroup) {
      // 解散群聊
      _handleDissolveGroup(serverMsg.msg);
    } else if (serverMsg.type == ServerMsgType.updateGroup) {
      // 更新群聊信息
      _handleUpdateGroup(serverMsg.msg);
    } else if (serverMsg.type == ServerMsgType.deleteContact) {
      // 删除联系人/退出群聊
      _handleDeleteContact(serverMsg.msg);
    } else if (serverMsg.type == ServerMsgType.aiTyping) {
      // 机器人输入中状态
      eventBus.fire(
        ServerMsgEvent(type: ServerMsgType.aiTyping, msg: serverMsg.msg),
      );
    } else if (serverMsg.type == ServerMsgType.profileUpdate) {
      // 头像或朋友圈背景更新
      _handleProfileUpdate(serverMsg.msg);
    } else if (serverMsg.type == ServerMsgType.contactStatusUpdate) {
      // 拉黑/解除拉黑后同步双方联系人状态
      _handleContactStatusUpdate(serverMsg.msg);
    }
  } catch (e) {
    // 解析失败只丢弃这一帧，不能让上层监听退出
    print('处理服务器推送消息失败: $e');
  }
}

// 通知群聊消息
void _notifyGroupMessage(
  ChatMessageRes message,
  String sessionId,
  String type,
) {
  // 会话store
  final sessionStore = Get.find<ChatSessionStore>();
  // 消息store
  final messageStore = Get.find<MessageController>();
  // 发送时间
  final sendTime = message.sendTime;
  // 消息内容
  final messageContent = message.messageContent;
  // 联系人store
  final userContactController = Get.find<UserContactController>();
  // 就在当前群聊
  if (sessionId == activeSessionId) {
    // 通知聊天消息页面
    eventBus.fire(ServerMsgEvent(type: type, msg: message));
  } else {
    final contactId = message.contactId;
    final contact = userContactController.getUserContact(contactId);
    // 新增未读数量
    messageStore.addSessionUnreadCount(sessionId);
    // 展示消息提示
    MessageUtils.show(
      contactId: contactId,
      contactName: contact?.contactName ?? '',
      msg: messageContent,
      sendTime: sendTime,
      onTap: () {
        // 跳转到聊天消息页面
        navigateToPage(
          RoutePath.chatMessage,
          arguments: {
            'contactId': contactId,
            'contactType': UserContactTypeEnum.group,
            'sessionId': sessionId,
          },
        );
      },
    );
  }
  // 更新会话lastMessage
  sessionStore.updateLastMessage(sessionId, messageContent, sendTime);
}

// 初始化websocket
void initWebSocket() {
  _utility.initWebSocket(
    onOpen: () {
      print('$websocketUrl连接成功...');
      if (_firstOpenHandled) {
        // 重连：先同步列表和游标未读，再通知聊天页补拉并刷新头像/背景版本
        unawaited(
          syncAppData().whenComplete(() {
            eventBus.fire(
              ServerMsgEvent<dynamic>(
                type: ServerMsgType.reconnected,
                msg: null,
              ),
            );
            _refreshKnownProfiles();
          }),
        );
        return;
      }
      _firstOpenHandled = true;
      // 首次连接：首载已成功则直接刷新头像/背景；首载失败或未执行则补拉一次列表
      final initialSync = _appDataSyncFuture;
      if (initialSync != null) {
        unawaited(
          initialSync.whenComplete(() {
            if (_lastSyncOk) {
              _refreshKnownProfiles();
            } else {
              unawaited(syncAppData().whenComplete(_refreshKnownProfiles));
            }
          }),
        );
      } else if (_lastSyncOk) {
        _refreshKnownProfiles();
      } else {
        unawaited(syncAppData().whenComplete(_refreshKnownProfiles));
      }
    },
    onMessage: handleServerMsg,
    onError: (e) {
      print('WebSocket错误: $e');
    },
  );
}

// 断开websocket连接
void closeWebSocket() {
  _utility.closeSocket();
}

// 活跃的会话id
String activeSessionId = '';
// 当前活跃会话是否停在最新消息处（滚动到历史或搜索定位时为 false）
bool activeSessionAtLatest = true;

// 设置活跃会话
void setActiveSession(String sessionId, {bool atLatest = true}) {
  activeSessionId = sessionId;
  activeSessionAtLatest = atLatest;
}

void setActiveSessionAtLatest(bool atLatest) {
  activeSessionAtLatest = atLatest;
}

// 删除活跃会话
void removeActiveSession() {
  activeSessionId = '';
  activeSessionAtLatest = true;
}

// 清理串行化：并发 401/退出登录同时触发时排队执行，避免后一次清理打断前一次已建立的新会话。
// 每次入队前吞掉上一次异常，单次清理失败不能让链变成 failed 导致后续清理全部被跳过。
Future<void> _sessionClearChain = Future.value();

Future<void> _enqueueSessionClear(Future<void> Function() action) {
  _sessionClearChain = _sessionClearChain
      .catchError((_) {})
      .then((_) => action());
  return _sessionClearChain;
}

// 退出登录/token 失效时清理本地登录态和内存 store（两端共用）
Future<void> clearLocalSession() {
  return _enqueueSessionClear(() async {
    await tokenManager.removeToken();
    _clearLocalMemory();
  });
}

// 仅当当前 token 仍是 failedToken 时才清理，避免旧请求的迟到 401 把刚重新登录的新会话清掉。
// 判断和清理串行化在同一条 Future 链里，不会被并发的另一条 401 清理插入。
Future<void> clearLocalSessionIfMatches(String? failedToken) {
  return _enqueueSessionClear(() async {
    if (failedToken == null || tokenManager.getToken() != failedToken) {
      return;
    }
    await tokenManager.removeToken();
    // removeToken 是 await：期间如果用户已重新登录拿到新 token，不能清掉新会话内存
    if (tokenManager.getToken().isNotEmpty) {
      return;
    }
    _clearLocalMemory();
  });
}

void _clearLocalMemory() {
  _runSafely(closeWebSocket);
  // 清理通话信令缓存，避免旧账号的信令残留到新账号
  _pendingRtcSignals.clear();
  _rtcListenerActive = false;
  _unreadSyncBufferToken = null;
  _unreadSyncBufferedMessages.clear();
  _unreadWatermarkToken = null;
  _unreadSyncWatermarks.clear();
  _unreadApplyWatermark = null;
  _runSafely(() {
    if (Get.isRegistered<MessageController>()) {
      Get.find<MessageController>().resetForLogout();
    }
  });
  _runSafely(() {
    if (Get.isRegistered<ChatSessionStore>()) {
      Get.find<ChatSessionStore>().sessionList.clear();
    }
  });
  _runSafely(() {
    if (Get.isRegistered<UserContactController>()) {
      final contactStore = Get.find<UserContactController>();
      contactStore.userList.clear();
      contactStore.groupList.clear();
    }
  });
  _runSafely(() {
    if (Get.isRegistered<UserController>()) {
      Get.find<UserController>().userInfo.value = null;
    }
  });
  // 清理本设备上所有会话草稿，避免换账号后看到上一账号的未发送内容
  _runSafely(() {
    final storage = GetStorage();
    // 测试/异常环境未初始化存储时，避免初始化 Future 抛出的错误变成未处理异常
    unawaited(storage.initStorage.catchError((_) => false));
    final draftKeys = storage
        .getKeys<Iterable<String>>()
        .where((key) => key.startsWith('chat_draft_'))
        .toList();
    for (final key in draftKeys) {
      storage.remove(key);
    }
  });
  _runSafely(AvatarGlobal.clear);
  _runSafely(MomentsBackgroundVersion.clear);
  _lastProfileRefreshAt.clear();
  _firstOpenHandled = false;
  _lastSyncOk = false;
  activeSessionId = '';
  activeSessionAtLatest = true;
}

void _runSafely(void Function() action) {
  try {
    action();
  } catch (_) {
    // 单个 store/连接清理失败不能阻断其余清理
  }
}
