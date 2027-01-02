import 'dart:io';
import 'dart:math';

import 'package:zchat/api/group_file.dart';
import 'package:zchat/model/chat.dart' show safeDownloadFileName;
import 'package:zchat/model/group_file.dart';

int groupFileTotalChunks(
  int fileSize, {
  int chunkSize = 2 * 1024 * 1024,
}) => (fileSize + chunkSize - 1) ~/ chunkSize;

String groupFileFingerprint(String fileName, int fileSize, String contentTag) {
  var base = safeDownloadFileName(fileName);
  if (base.length > 200) {
    base = base.substring(0, 200);
  }
  return '$base|$fileSize|$contentTag';
}

String _sampleHash(List<int> bytes) {
  var hash = 0x811c9dc5;
  for (final b in bytes) {
    hash ^= b;
    hash = (hash * 0x01000193) & 0xFFFFFFFF;
  }
  return hash.toRadixString(16).padLeft(8, '0');
}

// shortcut: 只采样首尾 64KiB；同大小且首尾相同中间不同的文件可能误续传，出现该场景时改为全文件摘要
Future<String> groupFileContentFingerprint(
  String path,
  int fileSize,
) async {
  const sampleSize = 64 * 1024;
  final raf = await File(path).open();
  try {
    final headLength = min(sampleSize, fileSize);
    final head = await raf.read(headLength);
    if (head.length != headLength) {
      throw const FileSystemException('文件已变化，请重新选择');
    }
    final tailLength = min(sampleSize, fileSize);
    final tailStart = max(headLength, fileSize - tailLength);
    await raf.setPosition(tailStart);
    final tail = await raf.read(min(tailLength, fileSize - tailStart));
    if (tail.isEmpty) return _sampleHash(head);
    return '${_sampleHash(head)}${_sampleHash(tail)}';
  } finally {
    await raf.close();
  }
}

Future<List<int>> readGroupFileChunk({
  required String path,
  required int chunkIndex,
  required int chunkSize,
  required int totalChunks,
  required int fileSize,
}) async {
  if (chunkIndex < 0 || chunkIndex >= totalChunks) {
    throw RangeError('分片索引不正确');
  }
  final file = File(path);
  final raf = await file.open();
  try {
    final offset = chunkIndex * chunkSize;
    final expected = min(chunkSize, fileSize - offset);
    if (expected <= 0) {
      throw RangeError('分片索引不正确');
    }
    await raf.setPosition(offset);
    final bytes = await raf.read(expected);
    if (bytes.length != expected) {
      throw const FileSystemException('文件已变化，请重新选择');
    }
    return bytes;
  } finally {
    await raf.close();
  }
}

class GroupFileLocalFile {
  final String path;
  final String fileName;
  final int size;
  final String? contentTag;

  const GroupFileLocalFile({
    required this.path,
    required this.fileName,
    required this.size,
    this.contentTag,
  });
}

typedef GroupFileInitCallback =
    Future<GroupFileUploadSession> Function({
      required String groupId,
      int? folderId,
      required String fileName,
      required int fileSize,
      required String fingerprint,
    });

typedef GroupFileChunkCallback =
    Future<GroupFileChunkProgress> Function({
      required String uploadId,
      required int chunkIndex,
      required List<int> bytes,
    });

typedef GroupFileCompleteCallback =
    Future<GroupFileRes> Function(String uploadId);

typedef GroupFileCancelCallback = Future<void> Function(String uploadId);

typedef GroupFileReadChunkCallback =
    Future<List<int>> Function({
      required String path,
      required int chunkIndex,
      required int chunkSize,
      required int totalChunks,
      required int fileSize,
    });

typedef GroupFileProgressCallback = void Function(int uploaded, int total);

class GroupFileUploadTask {
  final GroupFileLocalFile file;
  final String groupId;
  final int? folderId;
  final GroupFileInitCallback? init;
  final GroupFileChunkCallback? sendChunk;
  final GroupFileCompleteCallback? complete;
  final GroupFileCancelCallback? cancelRequest;
  final GroupFileReadChunkCallback? readChunk;
  final GroupFileProgressCallback? onProgress;
  final int initialChunkSize;

  String? uploadId;
  int uploadedChunks = 0;
  int totalChunks = 0;
  int chunkSize;
  bool _stopped = false;

  GroupFileUploadTask({
    required this.file,
    required this.groupId,
    this.folderId,
    this.init,
    this.sendChunk,
    this.complete,
    GroupFileCancelCallback? cancel,
    this.readChunk,
    this.onProgress,
    this.initialChunkSize = 2 * 1024 * 1024,
  }) : cancelRequest = cancel,
       chunkSize = initialChunkSize;

  Future<GroupFileRes?> run() async {
    if (_stopped) return null;
    if (file.path.isEmpty) {
      throw const FileSystemException('无法读取本地文件');
    }
    if (file.size <= 0) {
      throw StateError('文件不能为空');
    }
    if (readChunk == null) {
      final preTotal = groupFileTotalChunks(
        file.size,
        chunkSize: initialChunkSize,
      );
      await _read(0, initialChunkSize, preTotal);
    }
    if (_stopped) return null;
    final session = await (init ?? _defaultInit)(
      groupId: groupId,
      folderId: folderId,
      fileName: file.fileName,
      fileSize: file.size,
      fingerprint: groupFileFingerprint(
        file.fileName,
        file.size,
        file.contentTag ??
            await groupFileContentFingerprint(file.path, file.size),
      ),
    );
    uploadId = session.uploadId;
    uploadedChunks = session.uploadedChunks;
    totalChunks = session.totalChunks;
    chunkSize = session.chunkSize > 0 ? session.chunkSize : initialChunkSize;
    onProgress?.call(uploadedChunks, totalChunks);
    return _continue();
  }

  Future<GroupFileRes?> retry() async {
    if (_stopped) return null;
    if (uploadId == null) return run();
    if (uploadedChunks >= totalChunks) return _complete();
    return _continue();
  }

  Future<void> cancel() async {
    final id = uploadId;
    if (id == null) {
      clearLocal();
      return;
    }
    try {
      await (cancelRequest ?? _defaultCancel)(id);
    } finally {
      clearLocal();
    }
  }

  void stop() {
    _stopped = true;
  }

  void clearLocal() {
    uploadId = null;
    uploadedChunks = 0;
    totalChunks = 0;
  }

  Future<GroupFileRes?> _continue() async {
    while (uploadedChunks < totalChunks) {
      if (_stopped) return null;
      final index = uploadedChunks;
      final bytes = await _read(index, chunkSize, totalChunks);
      if (_stopped) return null;
      final progress = await (sendChunk ?? _defaultSendChunk)(
        uploadId: uploadId!,
        chunkIndex: index,
        bytes: bytes,
      );
      uploadedChunks = progress.uploadedChunks;
      totalChunks = progress.totalChunks;
      onProgress?.call(uploadedChunks, totalChunks);
    }
    if (_stopped) return null;
    return _complete();
  }

  Future<GroupFileRes> _complete() =>
      (complete ?? _defaultComplete)(uploadId!);

  Future<List<int>> _read(
    int chunkIndex,
    int size,
    int total,
  ) => (readChunk ?? readGroupFileChunk)(
    path: file.path,
    chunkIndex: chunkIndex,
    chunkSize: size,
    totalChunks: total,
    fileSize: file.size,
  );

  Future<GroupFileUploadSession> _defaultInit({
    required String groupId,
    int? folderId,
    required String fileName,
    required int fileSize,
    required String fingerprint,
  }) => initGroupFileUploadApi(
    groupId: groupId,
    folderId: folderId,
    fileName: fileName,
    fileSize: fileSize,
    fingerprint: fingerprint,
  );

  Future<GroupFileChunkProgress> _defaultSendChunk({
    required String uploadId,
    required int chunkIndex,
    required List<int> bytes,
  }) => uploadGroupFileChunkApi(
    uploadId: uploadId,
    chunkIndex: chunkIndex,
    bytes: bytes,
  );

  Future<GroupFileRes> _defaultComplete(String uploadId) =>
      completeGroupFileUploadApi(uploadId);

  Future<void> _defaultCancel(String uploadId) =>
      cancelGroupFileUploadApi(uploadId);
}
