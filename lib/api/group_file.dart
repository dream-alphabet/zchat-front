import 'package:dio/dio.dart';
import 'package:zchat/api/request.dart';
import 'package:zchat/common/constants.dart';
import 'package:zchat/model/group_file.dart';

Future<GroupFileListRes> getGroupFileListApi({
  required String groupId,
  int? folderId,
  int page = 1,
  int pageSize = 20,
  String sort = 'time_desc',
  String? keyword,
}) async {
  final data = await request.get(
    Api.getGroupFileList,
    params: {
      'groupId': groupId,
      if (folderId != null) 'folderId': folderId.toString(),
      'page': page,
      'pageSize': pageSize,
      'sort': sort,
      if (keyword != null && keyword.trim().isNotEmpty) 'keyword': keyword,
    },
  );
  return GroupFileListRes.fromJson(
    Map<String, dynamic>.from(data as Map),
  );
}

Future<void> createGroupFolderApi(String groupId, String folderName) async {
  await request.post(
    Api.createGroupFolder,
    data: {'groupId': groupId, 'folderName': folderName},
  );
}

Future<void> renameGroupFolderApi(int id, String folderName) async {
  await request.post(
    '${Api.renameGroupFolder}$id',
    data: {'folderName': folderName},
  );
}

Future<void> deleteGroupFolderApi(int id) async {
  await request.post('${Api.deleteGroupFolder}$id');
}

Future<void> renameGroupFileApi(int id, String fileName) async {
  await request.post(
    '${Api.renameGroupFile}$id',
    data: {'fileName': fileName},
  );
}

Future<void> deleteGroupFileApi(int id) async {
  await request.post('${Api.deleteGroupFile}$id');
}

Future<GroupFileUploadSession> initGroupFileUploadApi({
  required String groupId,
  int? folderId,
  required String fileName,
  required int fileSize,
  required String fingerprint,
}) async {
  final data = await request.post(
    Api.initGroupFileUpload,
    data: {
      'groupId': groupId,
      'folderId': ?folderId,
      'fileName': fileName,
      'fileSize': fileSize,
      'fingerprint': fingerprint,
    },
  );
  return GroupFileUploadSession.fromJson(
    Map<String, dynamic>.from(data as Map),
  );
}

Future<GroupFileChunkProgress> uploadGroupFileChunkApi({
  required String uploadId,
  required int chunkIndex,
  required List<int> bytes,
}) async {
  final formData = FormData.fromMap({
    'uploadId': uploadId,
    'chunkIndex': chunkIndex,
    'chunk': MultipartFile.fromBytes(
      bytes,
      filename: '$chunkIndex.chunk',
    ),
  });
  final data = await request.upload(
    Api.uploadGroupFileChunk,
    formData,
    timeout: const Duration(minutes: 2),
  );
  return GroupFileChunkProgress.fromJson(
    Map<String, dynamic>.from(data as Map),
  );
}

Future<GroupFileRes> completeGroupFileUploadApi(String uploadId) async {
  final data = await request.post(
    Api.completeGroupFileUpload,
    data: {'uploadId': uploadId},
    timeout: const Duration(minutes: 5),
  );
  return GroupFileRes.fromJson(
    Map<String, dynamic>.from(data as Map),
  );
}

Future<void> cancelGroupFileUploadApi(String uploadId) async {
  await request.post(
    Api.cancelGroupFileUpload,
    data: {'uploadId': uploadId},
  );
}
