import 'package:dio/dio.dart';
import 'package:zchat/api/request.dart';
import 'package:zchat/common/constants.dart';
import 'package:zchat/model/chat.dart';
import 'package:zchat/model/common.dart';

// 按客户端游标同步未读数（聊天消息 + 好友申请）
Future<List<dynamic>> syncUnreadCountsApi(
  Map<String, int> cursors,
  int? lastApplyId,
) async {
  final data = await request.post(
    Api.unreadSync,
    data: {
      'cursors': cursors,
      if (lastApplyId != null) 'lastApplyId': lastApplyId,
    },
  );
  return List<dynamic>.from((data as List?) ?? const []);
}

// 获取会话列表
Future<List<ChatSessionRes>> getChatSessionListApi() async {
  final list = List.from(await request.get(Api.getChatSessionList));
  return List.generate(
    list.length,
    (index) => ChatSessionRes.fromJson(list[index]),
  );
}

// 发送消息：带文件的走 5 分钟上传超时；文本/语音等也统一用 multipart，但用较短超时减少断网等待
Future<ChatMessageRes> sendMessageApi(SendMsgReq data) async {
  final formData = FormData.fromMap(data.toJson());
  final timeout = data.file == null ? const Duration(seconds: 30) : const Duration(minutes: 5);
  return ChatMessageRes.fromJson(
    await request.upload(Api.sendMessage, formData, timeout: timeout),
  );
}

// 获取消息列表
Future<PageRes> getMessageListApi(GetMsgListReq data) async {
  return PageRes.fromJson(
    await request.get(Api.getMsgList, params: data.toMap()),
  );
}

// 撤回消息
Future<void> recallMessageApi(int messageId) async {
  await request.post(Api.recallMessage + messageId.toString());
}

// 转发消息
Future<ChatMessageRes> shareMessageApi(ShareMsgReq data) async {
  return ChatMessageRes.fromJson(
    await request.post(Api.shareMessage, data: data.toJson()),
  );
}

// 搜索聊天记录
Future<PageRes> searchChatMessageApi(SearchMsgReq data) async {
  return PageRes.fromJson(
    await request.get(Api.searchChatMessage, params: data.toMap()),
  );
}

// 获取消息所在页码（用于搜索后跳转定位）
Future<int> getMsgPageNumApi(int messageId, int pageSize) async {
  return await request.get(
    Api.getMsgPageNum,
    params: {'messageId': messageId, 'pageSize': pageSize},
  );
}

// 收藏消息（单条/多选共用）
Future<void> addFavoriteApi(List<int> messageIds) async {
  await request.post(Api.addFavorite, data: {'messageIds': messageIds});
}

// 取消收藏
Future<void> removeFavoriteApi(int id) async {
  await request.post(Api.removeFavorite + id.toString());
}

// 获取收藏列表
Future<PageRes> getFavoriteListApi({int page = 1, int pageSize = 20}) async {
  return PageRes.fromJson(
    await request.get(
      Api.getFavoriteList,
      params: {'page': page, 'pageSize': pageSize},
    ),
  );
}
