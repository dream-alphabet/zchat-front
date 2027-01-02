import 'package:zchat/model/common.dart';

int _toInt(dynamic value) =>
    value is int ? value : (value is num ? value.toInt() : 0);

int? _toNullableInt(dynamic value) =>
    value is num ? value.toInt() : null;

class GroupFileFolder {
  final int id;
  final String folderName;
  final String creatorId;
  final String creatorName;
  final int createTime;
  final int updateTime;
  final bool canManage;

  const GroupFileFolder({
    required this.id,
    required this.folderName,
    required this.creatorId,
    required this.creatorName,
    required this.createTime,
    required this.updateTime,
    required this.canManage,
  });

  factory GroupFileFolder.fromJson(Map<String, dynamic> json) =>
      GroupFileFolder(
        id: _toInt(json['id']),
        folderName: json['folderName']?.toString() ?? '',
        creatorId: json['creatorId']?.toString() ?? '',
        creatorName: json['creatorName']?.toString() ?? '',
        createTime: _toInt(json['createTime']),
        updateTime: _toInt(json['updateTime']),
        canManage: json['canManage'] == true,
      );
}

class GroupFileRes {
  final int id;
  final int? folderId;
  final String? folderName;
  final int fileId;
  final String fileName;
  final int fileSize;
  final int fileType;
  final String uploaderId;
  final String uploaderName;
  final int createTime;
  final int updateTime;
  final bool canManage;

  const GroupFileRes({
    required this.id,
    required this.folderId,
    required this.folderName,
    required this.fileId,
    required this.fileName,
    required this.fileSize,
    required this.fileType,
    required this.uploaderId,
    required this.uploaderName,
    required this.createTime,
    required this.updateTime,
    required this.canManage,
  });

  factory GroupFileRes.fromJson(Map<String, dynamic> json) => GroupFileRes(
    id: _toInt(json['id']),
    folderId: _toNullableInt(json['folderId']),
    folderName: json['folderName']?.toString(),
    fileId: _toInt(json['fileId']),
    fileName: json['fileName']?.toString() ?? '',
    fileSize: _toInt(json['fileSize']),
    fileType: _toInt(json['fileType']),
    uploaderId: json['uploaderId']?.toString() ?? '',
    uploaderName: json['uploaderName']?.toString() ?? '',
    createTime: _toInt(json['createTime']),
    updateTime: _toInt(json['updateTime']),
    canManage: json['canManage'] == true,
  );
}

class GroupFileListRes {
  final int quotaBytes;
  final int usedBytes;
  final List<GroupFileFolder> folders;
  final PageRes files;

  const GroupFileListRes({
    required this.quotaBytes,
    required this.usedBytes,
    required this.folders,
    required this.files,
  });

  factory GroupFileListRes.fromJson(Map<String, dynamic> json) {
    final foldersJson = json['folders'];
    final filesJson = json['files'];
    return GroupFileListRes(
      quotaBytes: _toInt(json['quotaBytes']),
      usedBytes: _toInt(json['usedBytes']),
      folders: foldersJson is List
          ? foldersJson
              .map(
                (e) => GroupFileFolder.fromJson(
                  Map<String, dynamic>.from(e as Map),
                ),
              )
              .toList()
          : [],
      files: filesJson is Map
          ? PageRes.fromJson(Map<String, dynamic>.from(filesJson))
          : PageRes(pages: 0, total: 0, hasMore: false, list: []),
    );
  }

  List<GroupFileRes> get fileItems => files.list
      .map((e) => GroupFileRes.fromJson(Map<String, dynamic>.from(e as Map)))
      .toList();
}

class GroupFileUploadSession {
  final String uploadId;
  final int chunkSize;
  final int totalChunks;
  final int uploadedChunks;
  final int expireTime;

  const GroupFileUploadSession({
    required this.uploadId,
    required this.chunkSize,
    required this.totalChunks,
    required this.uploadedChunks,
    required this.expireTime,
  });

  factory GroupFileUploadSession.fromJson(Map<String, dynamic> json) =>
      GroupFileUploadSession(
        uploadId: json['uploadId']?.toString() ?? '',
        chunkSize: _toInt(json['chunkSize']),
        totalChunks: _toInt(json['totalChunks']),
        uploadedChunks: _toInt(json['uploadedChunks']),
        expireTime: _toInt(json['expireTime']),
      );
}

class GroupFileChunkProgress {
  final int uploadedChunks;
  final int totalChunks;

  const GroupFileChunkProgress({
    required this.uploadedChunks,
    required this.totalChunks,
  });

  factory GroupFileChunkProgress.fromJson(Map<String, dynamic> json) =>
      GroupFileChunkProgress(
        uploadedChunks: _toInt(json['uploadedChunks']),
        totalChunks: _toInt(json['totalChunks']),
      );
}
