import 'package:dio/dio.dart';
import 'package:zchat/api/request.dart';
import 'package:zchat/common/constants.dart';
import 'package:zchat/model/chat.dart';
import 'package:zchat/model/common.dart';

// 获取会话列表
Future<List<ChatSessionRes>> getChatSessionListApi() async {
  final list = List.from(await request.get(Api.getChatSessionList));
  return List.generate(
    list.length,
    (index) => ChatSessionRes.fromJson(list[index]),
  );
}

// 发送消息：普通文本走默认短超时，带文件/语音的消息使用 5 分钟上传超时
Future<ChatMessageRes> sendMessageApi(SendMsgReq data) async {
  if (data.file == null) {
    return ChatMessageRes.fromJson(
      await request.post(Api.sendMessage, data: data.toJson(), isFormData: true),
    );
  }
  final formData = FormData.fromMap(data.toJson());
  return ChatMessageRes.fromJson(await request.upload(Api.sendMessage, formData));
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
