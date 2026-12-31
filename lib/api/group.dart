import 'package:dio/dio.dart';
import 'package:zchat/api/request.dart';
import 'package:zchat/common/constants.dart';
import 'package:zchat/model/contact.dart';
import 'package:zchat/model/group.dart';

// 创建群聊：无封面走 30 秒超时，带封面图才用 5 分钟上传超时
Future<void> createGroupApi(CreateGroupReq data) async {
  final timeout = data.cover == null
      ? const Duration(seconds: 30)
      : const Duration(minutes: 5);
  await request.upload(Api.createGroup, FormData.fromMap(data.toJson()), timeout: timeout);
}

// 获取群聊设置信息
Future<GetGroupSettingsRes> getGroupSettingsApi(String groupId) async {
  return GetGroupSettingsRes.fromJson(
    await request.get(Api.getGroupSettings + groupId),
  );
}

// 搜索群成员
Future<List<UserContactRes>> searchGroupMemberApi(
  String groupId,
  String keywords,
) async {
  final list = List.from(
    await request.get(
      Api.searchGroupMember,
      params: {'groupId': groupId, 'keywords': keywords},
    ),
  );
  return List.generate(
    list.length,
    (index) => UserContactRes.fromJson(list[index]),
  );
}

// 解散群聊
Future<void> dissolveGroupApi(String groupId) async {
  await request.post(Api.dissolveGroup + groupId);
}

// 更新群聊信息
Future<void> updateGroupApi(String groupId, UpdateGroupReq data) async {
  await request.post(Api.updateGroup + groupId, data: data.toJson());
}
