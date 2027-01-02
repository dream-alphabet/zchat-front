import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:get_storage/get_storage.dart';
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
  String? clientMsgId;

  SendMsgReq({
    required this.contactId,
    required this.contactType,
    required this.messageType,
    required this.messageContent,
    this.file,
    this.data,
    this.clientMsgId,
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
    if (clientMsgId != null) {
      map['clientMsgId'] = clientMsgId;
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
  // 客户端消息幂等ID：本地占位/重试发送及服务端历史回带，用于失败气泡去重
  String? clientMsgId;

  // 本地乐观发送用的状态：失败后保留消息并显示重试，重试成功后替换为服务端消息
  // 仅前端使用，不参与 toJson / 不入库
  bool localFailed = false;
  bool localSending = false;
  // 本地待发送/失败的非文本消息：待上传的本地文件路径（仅前端使用）
  String? localFilePath;
  // 本地消息的临时 id（负数），服务端落库后用真实 messageId 替换
  bool get isLocalPending => messageId < 0;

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
    this.clientMsgId,
  });

  // 生成本地占位消息（messageId 为负数，不会和服务端消息冲突）
  factory ChatMessageRes.localPending({
    required int messageId,
    required String sessionId,
    required int messageType,
    required String messageContent,
    required String? sendUserId,
    required String? sendUserNickname,
    required String contactId,
    required int contactType,
    String? data,
    String? fileName,
    int? fileType,
    int? fileSize,
    String? localFilePath,
  }) {
    return ChatMessageRes(
        messageId: messageId,
        sessionId: sessionId,
        messageType: messageType,
        messageContent: messageContent,
        sendUserId: sendUserId,
        sendUserNickname: sendUserNickname,
        sendTime: DateTime.now().millisecondsSinceEpoch,
        contactId: contactId,
        contactName: '',
        contactType: contactType,
        fileId: null,
        fileName: fileName,
        fileType: fileType,
        fileSize: fileSize,
        status: MessageStatusEnum.sending.status,
        data: data,
      )
      ..localSending = true
      ..localFilePath = localFilePath;
  }

  // 复制服务端返回的字段（重试成功后替换本地占位消息）
  void applyServerMessage(ChatMessageRes server) {
    messageId = server.messageId;
    sendTime = server.sendTime;
    status = server.status;
    contactName = server.contactName;
    sendUserNickname = server.sendUserNickname;
    fileId = server.fileId;
    fileName = server.fileName;
    fileType = server.fileType;
    fileSize = server.fileSize;
    data = server.data;
    localSending = false;
    localFailed = false;
  }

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
    clientMsgId: json['clientMsgId'],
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

// 收藏消息（保存收藏时的消息快照）
class ChatFavoriteRes {
  int id;
  int messageId;
  int messageType;
  String messageContent;
  String? sendUserId;
  String? sendUserNickname;
  int sendTime;
  String contactId;
  int contactType;
  int? fileId;
  String? fileName;
  int? fileType;
  int? fileSize;
  String? data;
  int createTime;
  // 原消息已撤回失效 1:失效 0:正常
  int invalid;

  ChatFavoriteRes({
    required this.id,
    required this.messageId,
    required this.messageType,
    required this.messageContent,
    required this.sendUserId,
    required this.sendUserNickname,
    required this.sendTime,
    required this.contactId,
    required this.contactType,
    required this.fileId,
    required this.fileName,
    required this.fileType,
    required this.fileSize,
    required this.data,
    required this.createTime,
    required this.invalid,
  });

  factory ChatFavoriteRes.fromJson(Map<String, dynamic> json) =>
      ChatFavoriteRes(
        id: json['id'] ?? -1,
        messageId: json['messageId'] ?? -1,
        messageType: json['messageType'] ?? -1,
        messageContent: json['messageContent'] ?? '',
        sendUserId: json['sendUserId'],
        sendUserNickname: json['sendUserNickname'],
        sendTime: json['sendTime'] ?? 0,
        contactId: json['contactId'] ?? '',
        contactType: json['contactType'] ?? 0,
        fileId: json['fileId'],
        fileName: json['fileName'],
        fileType: json['fileType'],
        fileSize: json['fileSize'],
        data: json['data'],
        createTime: json['createTime'] ?? 0,
        invalid: json['invalid'] ?? 0,
      );

  // 转为聊天消息结构，复用聊天消息组件查看收藏内容
  ChatMessageRes toMessage() => ChatMessageRes(
    messageId: messageId,
    sessionId: '',
    messageType: messageType,
    messageContent: messageContent,
    sendUserId: sendUserId,
    sendUserNickname: sendUserNickname,
    sendTime: sendTime,
    contactId: contactId,
    contactName: '',
    contactType: contactType,
    fileId: fileId,
    fileName: fileName,
    fileType: fileType,
    fileSize: fileSize,
    status: MessageStatusEnum.sent.status,
    data: data,
  );
}

// 合并消息列表：本地占位消息（负 id）不参与服务端分页游标计算，重试成功后会替换为真实 id
// 后端分页条件是 message_id < maxMessageId，游标必须是本地最旧的服务端消息
int? lastServerMessageId(Iterable<ChatMessageRes> messages) {
  int? oldest;
  for (final m in messages) {
    if (!m.isLocalPending && (oldest == null || m.messageId < oldest)) {
      oldest = m.messageId;
    }
  }
  return oldest;
}

// 本地发送失败消息草稿：按 clientMsgId 幂等增删，返回 JSON 字符串（null 表示无剩余）
List<Map<String, dynamic>> decodeFailedDrafts(String? raw) {
  if (raw == null || raw.isEmpty) return [];
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! List) return [];
    return decoded
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  } catch (_) {
    return [];
  }
}

String upsertFailedDraft(String? raw, Map<String, dynamic> item) {
  final list = decodeFailedDrafts(raw);
  final clientMsgId = item['clientMsgId'];
  if (clientMsgId != null && list.any((e) => e['clientMsgId'] == clientMsgId)) {
    return jsonEncode(list);
  }
  list.add(item);
  return jsonEncode(list);
}

String? removeFailedDraft(String? raw, String? clientMsgId) {
  if (raw == null || clientMsgId == null) return raw;
  final list = decodeFailedDrafts(
    raw,
  ).where((e) => e['clientMsgId'] != clientMsgId).toList();
  return list.isEmpty ? null : jsonEncode(list);
}

// 删除指定 clientMsgId 集合的失败草稿（历史已包含这些消息时调用），返回 null 表示无剩余
String? removeFailedDrafts(String? raw, Set<String> clientMsgIds) {
  if (raw == null || clientMsgIds.isEmpty) return raw;
  final list = decodeFailedDrafts(
    raw,
  ).where((e) => !clientMsgIds.contains(e['clientMsgId'])).toList();
  return list.isEmpty ? null : jsonEncode(list);
}

// sessionId 补齐后选择保留哪份草稿：联系人 fallback 是最近一次在无 sessionId 时输入的，优先保留
// 草稿变更通知：会话列表用它刷新 "[草稿]" 预览
final ValueNotifier<int> chatDraftRevision = ValueNotifier<int>(0);

String chatListPreview(String? lastMessage, String? draft) {
  if (draft != null && draft.isNotEmpty) return '[草稿] $draft';
  return lastMessage ?? '';
}

String? chooseDraftAfterSessionResolved({String? existing, String? fallback}) {
  if (fallback != null && fallback.isNotEmpty) return fallback;
  if (existing != null && existing.isNotEmpty) return existing;
  return null;
}

String chatDraftKey({
  required String sessionId,
  required int contactType,
  required String contactId,
}) {
  return sessionId.isEmpty
      ? 'chat_draft_contact_${contactType}_$contactId'
      : 'chat_draft_$sessionId';
}

String? readChatDraft(
  GetStorage storage, {
  required String sessionId,
  required int contactType,
  required String contactId,
}) {
  final draft = storage.read<String>(
    chatDraftKey(
      sessionId: sessionId,
      contactType: contactType,
      contactId: contactId,
    ),
  );
  return draft != null && draft.isNotEmpty ? draft : null;
}

// 发送/重试成功后的本地占位处理：服务端消息已在列表中（如响应丢失后又加载过历史）则更新已有行并移除占位，避免重复 messageId
ChatMessageRes reconcileLocalWithServer(
  List<ChatMessageRes> messages,
  ChatMessageRes local,
  ChatMessageRes server,
) {
  for (final m in messages) {
    if (identical(m, local)) continue;
    if (!m.isLocalPending && m.messageId == server.messageId) {
      m.applyServerMessage(server);
      messages.remove(local);
      return m;
    }
  }
  local.applyServerMessage(server);
  return local;
}

// 加载更多失败提示条与加载中转圈只能显示一个（两者共用同一列表尾下标，同时显示会越界）
bool shouldShowLoadFailedFooter({
  required bool loadFailed,
  required bool isLoading,
  required bool hasMessages,
}) {
  return loadFailed && !isLoading && hasMessages;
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

// 通话挂断信令必须属于当前通话，忽略上一通电话的迟到 callEnd
bool isRtcCallEndForMessage(dynamic signalData, int messageId) {
  return signalData is Map && signalData['messageId'] == messageId;
}

// 被拉黑中断通话和普通挂断使用不同提示
String callEndToastMessage(dynamic signalData) {
  return signalData is Map && signalData['reason'] == 'blocked'
      ? '已拉黑'
      : '对方已挂断';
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
  return hasPendingOffer
      ? CallAcceptAction.sendAnswer
      : CallAcceptAction.waitForOffer;
}

// 被叫已点击接听且 pc 就绪时，收到 offer 应立即应答
bool shouldAnswerOfferOnArrival({
  required bool isCaller,
  required bool isAgreeing,
  required bool hasPeerConnection,
}) {
  return !isCaller && isAgreeing && hasPeerConnection;
}

// 被叫接听后等待 offer/连接的兜底超时判断
bool shouldTimeoutAcceptWait({
  required bool mounted,
  required bool isManualHangup,
  required bool isAgreeing,
  required bool isAccept,
}) {
  return mounted && isAgreeing && !isManualHangup && !isAccept;
}

// 仅保留文件名部分，防止发送方文件名带路径分隔符写出目标目录
String safeDownloadFileName(String fileName) {
  final parts = fileName
      .split(RegExp(r'[/\\]'))
      .where((s) => s.isNotEmpty)
      .toList();
  final name = parts.isEmpty ? 'file' : parts.last;
  return (name == '.' || name == '..') ? 'file' : name;
}

// 会话列表刷新后找出本地已不存在会话的未读 key，用于清理残留红点
List<String> staleUnreadSessionIds(
  Iterable<String> unreadKeys,
  Iterable<String> sessionIds,
) {
  final validIds = sessionIds.toSet();
  return unreadKeys.where((id) => !validIds.contains(id)).toList();
}

bool isLatestMessage(
  ChatMessageRes message,
  Iterable<ChatMessageRes> messages,
) {
  final real = messages.where((m) => !m.isLocalPending);
  if (real.isEmpty) {
    return false;
  }
  return real.every((m) => m.messageId <= message.messageId);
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
  // 本地占位消息（负 id）始终排在最新（索引 0）一侧，再按 id 倒序；否则加载更多合并后会跳到历史最旧端
  return byId.values.toList()..sort((a, b) {
    if (a.isLocalPending != b.isLocalPending) {
      return a.isLocalPending ? -1 : 1;
    }
    return b.messageId.compareTo(a.messageId);
  });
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
