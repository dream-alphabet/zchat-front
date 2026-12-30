import 'package:dio/dio.dart';
import 'package:zchat/model/enums/chat.dart';

// 会话响应结果
class ChatSessionRes {
  String sessionId;
  String contactId;
  int contactType;
  String? remark;
  // 机器人等无用户记录的会话原始名称为空
  String? originName;
  String? lastMessage;
  int? lastReceiveTime;
  int disturb;
  int isTop;

  // 获取contactName: 优先使用备注，备注为空再使用原始名称
  String get contactName {
    if (remark == null || remark!.isEmpty) {
      return originName ?? '';
    }
    return remark!;
  }

  ChatSessionRes({
    required this.sessionId,
    required this.contactId,
    required this.contactType,
    this.remark,
    required this.originName,
    required this.lastMessage,
    required this.lastReceiveTime,
    this.disturb = 0,
    this.isTop = 0,
  });

  factory ChatSessionRes.fromJson(Map<String, dynamic> json) {
    return ChatSessionRes(
      sessionId: json['sessionId'],
      contactId: json['contactId'],
      contactType: json['contactType'],
      remark: json['remark'],
      originName: json['originName'],
      lastMessage: json['lastMessage'],
      lastReceiveTime: json['lastReceiveTime'],
      disturb: json['disturb'] ?? 0,
      isTop: json['isTop'] ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
    'sessionId': sessionId,
    'contactId': contactId,
    'contactType': contactType,
    'remark': remark,
    'originName': originName,
    'lastMessage': lastMessage,
    'lastReceiveTime': lastReceiveTime,
    'disturb': disturb,
    'isTop': isTop,
  };

  // 新增 copyWith 方法
  ChatSessionRes copyWith({
    String? sessionId,
    String? contactId,
    int? contactType,
    String? remark,
    String? originName,
    String? lastMessage,
    int? lastReceiveTime,
    int? disturb,
    int? isTop,
  }) {
    return ChatSessionRes(
      sessionId: sessionId ?? this.sessionId,
      contactId: contactId ?? this.contactId,
      contactType: contactType ?? this.contactType,
      remark: remark ?? this.remark,
      originName: originName ?? this.originName,
      lastMessage: lastMessage ?? this.lastMessage,
      lastReceiveTime: lastReceiveTime ?? this.lastReceiveTime,
      disturb: disturb ?? this.disturb,
      isTop: isTop ?? this.isTop,
    );
  }
}

// 发送消息请求参数
class SendMsgReq {
  String contactId;
  int contactType;
  int messageType;
  String messageContent;
  MultipartFile? file;
  String? data;

  SendMsgReq({
    required this.contactId,
    required this.contactType,
    required this.messageType,
    required this.messageContent,
    this.file,
    this.data,
  });

  Map<String, dynamic> toJson() {
    final map = {
      "contactId": contactId,
      "contactType": contactType,
      "messageType": messageType,
      "messageContent": messageContent,
      'data': data,
    };
    if (file != null) {
      map['file'] = file ?? '';
    }
    return map;
  }
}

// 获取消息列表请求参数
class GetMsgListReq {
  int page;
  int pageSize;
  String contactId;
  int? maxMessageId;

  GetMsgListReq({
    required this.page,
    required this.pageSize,
    required this.contactId,
    required this.maxMessageId,
  });

  Map<String, dynamic> toMap() => {
    "page": page,
    "pageSize": pageSize,
    "contactId": contactId,
    "maxMessageId": maxMessageId,
  };
}

// 搜索聊天记录请求参数
class SearchMsgReq {
  String keyword;
  String contactId;
  int page;
  int pageSize;

  SearchMsgReq({
    required this.keyword,
    required this.contactId,
    required this.page,
    required this.pageSize,
  });

  Map<String, dynamic> toMap() => {
    "keyword": keyword,
    "contactId": contactId,
    "page": page,
    "pageSize": pageSize,
  };
}

// 消息响应结果
class ChatMessageRes {
  int messageId;
  String sessionId;
  int messageType;
  String messageContent;
  String? sendUserId;
  String? sendUserNickname;
  int sendTime;
  String contactId;
  String contactName;
  int contactType;
  int? fileId;
  String? fileName;
  int? fileType;
  int? fileSize;
  int status;
  String? data;

  ChatMessageRes({
    required this.messageId,
    required this.sessionId,
    required this.messageType,
    required this.messageContent,
    required this.sendUserId,
    required this.sendUserNickname,
    required this.sendTime,
    required this.contactId,
    required this.contactName,
    required this.contactType,
    required this.fileId,
    required this.fileName,
    required this.fileType,
    required this.fileSize,
    required this.status,
    required this.data,
  });

  factory ChatMessageRes.fromJson(Map<String, dynamic> json) => ChatMessageRes(
    messageId: json["messageId"] ?? -1,
    sessionId: json["sessionId"],
    messageType: json["messageType"],
    messageContent: json["messageContent"],
    sendUserId: json["sendUserId"],
    sendUserNickname: json["sendUserNickname"],
    sendTime: json["sendTime"],
    contactId: json["contactId"],
    contactName: json['contactName'] ?? '',
    contactType: json["contactType"],
    fileId: json["fileId"],
    fileName: json["fileName"],
    fileType: json["fileType"],
    fileSize: json["fileSize"],
    status: json["status"],
    data: json['data'],
  );

  @override
  String toString() {
    return 'ChatMessageRes{'
        'messageId: $messageId, '
        'sessionId: $sessionId, '
        'messageType: $messageType, '
        'messageContent: $messageContent, '
        'sendUserId: $sendUserId, '
        'sendUserNickname: $sendUserNickname, '
        'sendTime: $sendTime, '
        'contactId: $contactId, '
        'contactName: $contactName, '
        'contactType: $contactType, '
        'fileId: $fileId, '
        'fileName: $fileName, '
        'fileType: $fileType, '
        'fileSize: $fileSize, '
        'status: $status, '
        'data: $data'
        '}';
  }
}

// 聊天页只接收当前会话的消息，避免其他会话的推送插入当前聊天记录
bool isMessageInSession(ChatMessageRes message, String sessionId) {
  return message.sessionId == sessionId;
}

// 通话页只接收当前对端发来的 RTC 信令，忽略其他用户伪造的 offer/callEnd
bool isRtcSignalFromPeer(ChatMessageRes message, String contactId) {
  return message.messageType == MessageTypeEnum.rtcSignal.type &&
      message.sendUserId == contactId;
}

// 撤回消息只有在没有更新消息时才允许更新会话预览
// 通话重连决策：手动挂断/重连中忽略，超过重试次数异常挂断，否则重试
enum CallRetryAction { ignore, endCall, retry }

CallRetryAction decideCallRetry({
  required bool isManualHangup,
  required bool isRetrying,
  required int retryCount,
  int maxRetryCount = 2,
}) {
  if (isManualHangup || isRetrying) return CallRetryAction.ignore;
  if (retryCount >= maxRetryCount) return CallRetryAction.endCall;
  return CallRetryAction.retry;
}

// 被叫接听后应执行的动作：只应答已收到的 offer，不再主动发 offer（避免双方同时 offer）
enum CallAcceptAction { waitForOffer, sendAnswer }

CallAcceptAction decideAcceptAction({
  required bool isCaller,
  required bool hasPendingOffer,
  required bool hasPeerConnection,
}) {
  if (isCaller || !hasPeerConnection) return CallAcceptAction.waitForOffer;
  return hasPendingOffer ? CallAcceptAction.sendAnswer : CallAcceptAction.waitForOffer;
}

// 被叫已点击接听且 pc 就绪时，收到 offer 应立即应答
bool shouldAnswerOfferOnArrival({
  required bool isCaller,
  required bool isAgreeing,
  required bool hasPeerConnection,
}) {
  return !isCaller && isAgreeing && hasPeerConnection;
}

// 仅保留文件名部分，防止发送方文件名带路径分隔符写出目标目录
String safeDownloadFileName(String fileName) {
  final parts = fileName
      .split(RegExp(r'[/\\]'))
      .where((s) => s.isNotEmpty)
      .toList();
  return parts.isEmpty ? 'file' : parts.last;
}

// 会话列表刷新后找出本地已不存在会话的未读 key，用于清理残留红点
List<String> staleUnreadSessionIds(
  Iterable<String> unreadKeys,
  Iterable<String> sessionIds,
) {
  final validIds = sessionIds.toSet();
  return unreadKeys.where((id) => !validIds.contains(id)).toList();
}

bool isLatestMessage(ChatMessageRes message, Iterable<ChatMessageRes> messages) {
  return messages.every((m) => m.messageId <= message.messageId);
}

// 按 messageId 合并消息列表并倒序排列，避免 HTTP 分页与 WebSocket/本地发送重复插入同一条消息
List<ChatMessageRes> mergeMessagesById(
  Iterable<ChatMessageRes> existing,
  Iterable<ChatMessageRes> incoming,
) {
  final byId = <int, ChatMessageRes>{};
  for (final message in existing) {
    byId[message.messageId] = message;
  }
  for (final message in incoming) {
    byId.putIfAbsent(message.messageId, () => message);
  }
  return byId.values.toList()
    ..sort((a, b) => b.messageId.compareTo(a.messageId));
}

// 转发消息请求参数
class ShareMsgReq {
  int messageId;
  String contactId;
  int contactType;

  ShareMsgReq({
    required this.messageId,
    required this.contactId,
    required this.contactType,
  });

  factory ShareMsgReq.fromJson(Map<String, dynamic> json) {
    return ShareMsgReq(
      messageId: json['messageId'],
      contactId: json['contactId'],
      contactType: json['contactType'],
    );
  }

  Map<String, dynamic> toJson() => {
    'messageId': messageId,
    'contactId': contactId,
    'contactType': contactType,
  };
}
