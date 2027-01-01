import 'package:dio/dio.dart';
import 'package:zchat/api/request.dart';
import 'package:zchat/common/constants.dart';
import 'package:zchat/model/common.dart';
import 'package:zchat/model/moments.dart';

// 发布朋友圈动态
Future<void> publishMomentsApi({
  required String content,
  required List<MultipartFile> files,
  required int visibleType,
  String? visibleUsers,
}) async {
  final formData = FormData();
  if (content.isNotEmpty) {
    formData.fields.add(MapEntry('content', content));
  }
  formData.fields.add(MapEntry('visibleType', visibleType.toString()));
  if (visibleUsers != null && visibleUsers.isNotEmpty) {
    formData.fields.add(MapEntry('visibleUsers', visibleUsers));
  }
  for (final file in files) {
    formData.files.add(MapEntry('files', file));
  }
  // 纯文字发布走较短超时，带图才用 5 分钟上传超时
  final timeout = files.isEmpty
      ? const Duration(seconds: 30)
      : const Duration(minutes: 5);
  await request.upload(Api.publishMoments, formData, timeout: timeout);
}

// 获取朋友圈时间线
Future<PageRes> getTimelineApi({required int page, int pageSize = 10}) async {
  final res = await request.get(
    Api.getMomentsTimeline,
    params: {'page': page, 'pageSize': pageSize},
  );
  final pageRes = PageRes.fromJson(res);
  return PageRes(
    pages: pageRes.pages,
    total: pageRes.total,
    list: pageRes.list.map((e) => MomentsPostItem.fromJson(e)).toList(),
    hasMore: pageRes.hasMore,
  );
}

// 点赞/取消点赞，返回最终是否已点赞
Future<bool> toggleLikeApi(int postId) async {
  final res = await request.post('${Api.moments}/$postId/like');
  return res == true;
}

// 添加评论
Future<MomentsCommentItem> addCommentApi({
  required int postId,
  required String content,
  int? parentId,
  String? replyToUserId,
}) async {
  final res = await request.post(
    '${Api.moments}/$postId/comment',
    data: {
      'content': content,
      if (parentId != null) 'parentId': parentId,
      if (replyToUserId != null) 'replyToUserId': replyToUserId,
    },
  );
  return MomentsCommentItem.fromJson(res);
}

// 删除评论，返回后端实际删除条数（含级联子回复）
Future<int> deleteCommentApi(int commentId) async {
  final res = await request.post('${Api.moments}/comment/$commentId/delete');
  return (res as num?)?.toInt() ?? 0;
}

// 分页获取动态评论（按时间倒序，最新一页在前）
Future<PageRes> getMomentsCommentsApi({
  required int postId,
  required int page,
  int pageSize = 50,
}) async {
  final res = await request.get(
    '${Api.moments}/$postId/comments',
    params: {'page': page, 'pageSize': pageSize},
  );
  final pageRes = PageRes.fromJson(res);
  return PageRes(
    pages: pageRes.pages,
    total: pageRes.total,
    list: pageRes.list.map((e) => MomentsCommentItem.fromJson(e)).toList(),
  );
}

// 获取指定用户的动态列表
Future<PageRes> getUserTimelineApi({
  required String userId,
  required int page,
  int pageSize = 10,
}) async {
  final res = await request.get(
    '${Api.getUserMoments}/$userId',
    params: {'page': page, 'pageSize': pageSize},
  );
  final pageRes = PageRes.fromJson(res);
  return PageRes(
    pages: pageRes.pages,
    total: pageRes.total,
    list: pageRes.list.map((e) => MomentsPostItem.fromJson(e)).toList(),
    hasMore: pageRes.hasMore,
  );
}

// 更新朋友圈背景
Future<void> updateMomentsBackgroundApi(MultipartFile file) async {
  final formData = FormData();
  formData.files.add(MapEntry('background', file));
  await request.upload(
    Api.updateMomentsBackground,
    formData,
    timeout: const Duration(seconds: 60),
  );
}
