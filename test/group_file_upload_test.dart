import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zchat/api/request.dart';
import 'package:zchat/common/constants.dart';
import 'package:zchat/model/group_file.dart';
import 'package:zchat/pages/contact/group_file.dart';
import 'package:zchat/routes/index.dart'
    show globalScaffoldMessengerKey, routeObserver;
import 'package:zchat/theme/app_theme.dart';
import 'package:zchat/utils/group_file_upload.dart';

class _StubAdapter implements HttpClientAdapter {
  Future<ResponseBody> Function(RequestOptions options)? handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return handler!(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _ok([Object? data]) {
  return ResponseBody.fromString(
    jsonEncode({'code': 200, 'msg': 'ok', 'data': data}),
    200,
    headers: {
      Headers.contentTypeHeader: ['application/json; charset=utf-8'],
    },
  );
}

Widget _app(Widget home) => ScreenUtilInit(
  designSize: const Size(360, 640),
  builder: (context, _) => MaterialApp(
    theme: buildLightTheme(),
    scaffoldMessengerKey: globalScaffoldMessengerKey,
    navigatorObservers: [routeObserver],
    home: home,
  ),
);

GroupFileUploadSession _session({
  String uploadId = 'u1',
  int uploaded = 0,
  int total = 5,
}) => GroupFileUploadSession(
  uploadId: uploadId,
  chunkSize: 2 * 1024 * 1024,
  totalChunks: total,
  uploadedChunks: uploaded,
  expireTime: 1700000000000,
);

GroupFileRes _fileRes() => GroupFileRes.fromJson({
  'id': 1,
  'fileId': 30,
  'fileName': 'big.bin',
  'fileSize': 5,
  'fileType': 2,
  'uploaderId': 'U1',
  'uploaderName': '我',
  'createTime': 1,
  'updateTime': 1,
  'canManage': true,
});

GroupFileLocalFile _localFile({String path = 'unused', int size = 5}) =>
    GroupFileLocalFile(
      path: path,
      fileName: 'a.bin',
      size: size,
      contentTag: 'fp',
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('分片数与指纹边界', () {
    const chunk = 2 * 1024 * 1024;
    expect(groupFileTotalChunks(1, chunkSize: chunk), 1);
    expect(groupFileTotalChunks(chunk, chunkSize: chunk), 1);
    expect(groupFileTotalChunks(chunk + 1, chunkSize: chunk), 2);
    expect(groupFileTotalChunks(100000000, chunkSize: chunk), 48);
    expect(
      groupFileFingerprint(r'C:\tmp\a.txt', 100, 'abc'),
      'a.txt|100|abc',
    );
    final fp = groupFileFingerprint('x' * 400, 100, 'abc');
    expect(fp.length, lessThanOrEqualTo(255));
    expect(fp, '${'x' * 200}|100|abc');
  });

  test('指纹按内容采样，不受路径和修改时间影响', () async {
    final dir = await Directory.systemTemp.createTemp('zchat_fp_test');
    addTearDown(() => dir.delete(recursive: true));
    final a = File('${dir.path}/a.bin');
    final b = File('${dir.path}/b.bin');
    await a.writeAsBytes(List<int>.generate(200000, (i) => i % 251));
    await b.writeAsBytes(await a.readAsBytes());
    await b.setLastModified(DateTime(2020));
    final fpA = await groupFileContentFingerprint(a.path, 200000);
    final fpB = await groupFileContentFingerprint(b.path, 200000);
    expect(fpA, fpB);
    final bytes = await b.readAsBytes();
    bytes[bytes.length - 1] = (bytes.last + 1) % 256;
    await b.writeAsBytes(bytes);
    final changed = await groupFileContentFingerprint(b.path, 200000);
    expect(changed, isNot(fpA));
  });

  test('按分片偏移读取且越界拒绝', () async {
    final dir = await Directory.systemTemp.createTemp('zchat_upload_test');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/a.bin');
    await file.writeAsBytes([1, 2, 3, 4, 5]);
    final first = await readGroupFileChunk(
      path: file.path,
      chunkIndex: 0,
      chunkSize: 2,
      totalChunks: 3,
      fileSize: 5,
    );
    final last = await readGroupFileChunk(
      path: file.path,
      chunkIndex: 2,
      chunkSize: 2,
      totalChunks: 3,
      fileSize: 5,
    );
    expect(first, [1, 2]);
    expect(last, [5]);
    await expectLater(
      readGroupFileChunk(
        path: file.path,
        chunkIndex: 3,
        chunkSize: 2,
        totalChunks: 3,
        fileSize: 5,
      ),
      throwsA(isA<RangeError>()),
    );
  });

  test('从 init 返回的已传进度继续，且 5/5 直接 complete', () async {
    final sent = <int>[];
    final initCalls = <String>[];
    final task = GroupFileUploadTask(
      file: _localFile(),
      groupId: 'G1',
      folderId: 9,
      readChunk: ({
        required path,
        required chunkIndex,
        required chunkSize,
        required totalChunks,
        required fileSize,
      }) async => [chunkIndex],
      init: ({
        required groupId,
        int? folderId,
        required fileName,
        required fileSize,
        required fingerprint,
      }) async {
        initCalls.add('$groupId/$folderId/$fileName/$fileSize/$fingerprint');
        return _session(uploaded: 2, total: 5);
      },
      sendChunk: ({
        required uploadId,
        required chunkIndex,
        required bytes,
      }) async {
        sent.add(chunkIndex);
        return GroupFileChunkProgress(
          uploadedChunks: chunkIndex + 1,
          totalChunks: 5,
        );
      },
      complete: (uploadId) async => _fileRes(),
      cancel: (uploadId) async {},
    );
    await task.run();
    expect(initCalls, hasLength(1));
    expect(sent, [2, 3, 4]);
    expect(task.uploadId, 'u1');
    expect(task.uploadedChunks, 5);

    var chunkCalls = 0;
    var completeCalls = 0;
    final done = GroupFileUploadTask(
      file: _localFile(),
      groupId: 'G1',
      readChunk: ({
        required path,
        required chunkIndex,
        required chunkSize,
        required totalChunks,
        required fileSize,
      }) async {
        chunkCalls++;
        return [];
      },
      init: ({
        required groupId,
        int? folderId,
        required fileName,
        required fileSize,
        required fingerprint,
      }) async => _session(uploaded: 5, total: 5),
      sendChunk: ({required uploadId, required chunkIndex, required bytes}) async {
        chunkCalls++;
        return GroupFileChunkProgress(uploadedChunks: 5, totalChunks: 5);
      },
      complete: (uploadId) async {
        completeCalls++;
        return _fileRes();
      },
      cancel: (uploadId) async {},
    );
    await done.run();
    expect(chunkCalls, 0);
    expect(completeCalls, 1);
  });

  test('分片失败保留进度，retry 只补发当前及后续分片', () async {
    final sent = <int>[];
    var failNext = true;
    final task = GroupFileUploadTask(
      file: _localFile(),
      groupId: 'G1',
      readChunk: ({
        required path,
        required chunkIndex,
        required chunkSize,
        required totalChunks,
        required fileSize,
      }) async => [chunkIndex],
      init: ({
        required groupId,
        int? folderId,
        required fileName,
        required fileSize,
        required fingerprint,
      }) async => _session(uploaded: 2, total: 5),
      sendChunk: ({
        required uploadId,
        required chunkIndex,
        required bytes,
      }) async {
        sent.add(chunkIndex);
        if (failNext) {
          failNext = false;
          throw StateError('network');
        }
        return GroupFileChunkProgress(
          uploadedChunks: chunkIndex + 1,
          totalChunks: 5,
        );
      },
      complete: (uploadId) async => _fileRes(),
      cancel: (uploadId) async {},
    );
    await expectLater(task.run(), throwsA(isA<StateError>()));
    expect(task.uploadId, 'u1');
    expect(task.uploadedChunks, 2);
    await task.retry();
    expect(sent, [2, 2, 3, 4]);
    expect(task.uploadedChunks, 5);
  });

  test('complete 失败保留状态，retry 只重试 complete', () async {
    var sentChunks = 0;
    var completeCalls = 0;
    var failNext = true;
    final task = GroupFileUploadTask(
      file: _localFile(),
      groupId: 'G1',
      readChunk: ({
        required path,
        required chunkIndex,
        required chunkSize,
        required totalChunks,
        required fileSize,
      }) async => [],
      init: ({
        required groupId,
        int? folderId,
        required fileName,
        required fileSize,
        required fingerprint,
      }) async => _session(uploaded: 5, total: 5),
      sendChunk: ({required uploadId, required chunkIndex, required bytes}) async {
        sentChunks++;
        return GroupFileChunkProgress(uploadedChunks: 5, totalChunks: 5);
      },
      complete: (uploadId) async {
        completeCalls++;
        if (failNext) {
          failNext = false;
          throw StateError('complete failed');
        }
        return _fileRes();
      },
      cancel: (uploadId) async {},
    );
    await expectLater(task.run(), throwsA(isA<StateError>()));
    expect(task.uploadId, 'u1');
    expect(task.uploadedChunks, 5);
    await task.retry();
    expect(sentChunks, 0);
    expect(completeCalls, 2);
  });

  test('读取本地文件失败时不调用 init；cancel 清理状态', () async {
    var initCalls = 0;
    final task = GroupFileUploadTask(
      file: _localFile(path: '/no/such/file.bin'),
      groupId: 'G1',
      init: ({
        required groupId,
        int? folderId,
        required fileName,
        required fileSize,
        required fingerprint,
      }) async {
        initCalls++;
        return _session();
      },
      sendChunk: ({required uploadId, required chunkIndex, required bytes}) async {
        return GroupFileChunkProgress(uploadedChunks: chunkIndex + 1, totalChunks: 5);
      },
      complete: (uploadId) async => _fileRes(),
      cancel: (uploadId) async {},
    );
    await expectLater(task.run(), throwsA(isA<FileSystemException>()));
    expect(initCalls, 0);

    String? cancelledId;
    final upload = GroupFileUploadTask(
      file: _localFile(),
      groupId: 'G1',
      readChunk: ({
        required path,
        required chunkIndex,
        required chunkSize,
        required totalChunks,
        required fileSize,
      }) async => [],
      init: ({
        required groupId,
        int? folderId,
        required fileName,
        required fileSize,
        required fingerprint,
      }) async => _session(uploaded: 5, total: 5),
      sendChunk: ({required uploadId, required chunkIndex, required bytes}) async {
        return GroupFileChunkProgress(uploadedChunks: 5, totalChunks: 5);
      },
      complete: (uploadId) async => _fileRes(),
      cancel: (uploadId) async => cancelledId = uploadId,
    );
    await upload.run();
    await upload.cancel();
    expect(cancelledId, 'u1');
    expect(upload.uploadId, isNull);
    expect(upload.uploadedChunks, 0);
  });

  testWidgets('上传中显示进度并禁用上传按钮，成功后刷新列表', (tester) async {
    final adapter = _StubAdapter();
    final originalAdapter = request.dio.httpClientAdapter;
    request.dio.httpClientAdapter = adapter;
    addTearDown(() {
      request.dio.httpClientAdapter = originalAdapter;
    });
    var listCalls = 0;
    var completed = 0;
    Completer<void>? firstChunk;
    adapter.handler = (options) {
      if (options.path == Api.getGroupFileList) {
        listCalls++;
        return Future.value(
          _ok({
            'quotaBytes': 2147483648,
            'usedBytes': 0,
            'folders': [],
            'files': {'pages': 0, 'total': 0, 'hasMore': false, 'list': []},
          }),
        );
      }
      if (options.path == Api.initGroupFileUpload) {
        return Future.value(
          _ok({
            'uploadId': 'u1',
            'chunkSize': 2 * 1024 * 1024,
            'totalChunks': 2,
            'uploadedChunks': 0,
            'expireTime': 1700000000000,
          }),
        );
      }
      if (options.path == Api.uploadGroupFileChunk) {
        final form = options.data as FormData;
        final idx = int.parse(
          form.fields.firstWhere((e) => e.key == 'chunkIndex').value,
        );
        if (idx == 0) {
          firstChunk = Completer<void>();
          return firstChunk!.future.then(
            (_) => _ok({'uploadedChunks': 1, 'totalChunks': 2}),
          );
        }
        return Future.value(_ok({'uploadedChunks': 2, 'totalChunks': 2}));
      }
      if (options.path == Api.completeGroupFileUpload) {
        completed++;
        return Future.value(
          _ok({
            'id': 1,
            'fileId': 30,
            'fileName': 'big.bin',
            'fileSize': 2097153,
            'fileType': 2,
            'uploaderId': 'U1',
            'uploaderName': '我',
            'createTime': 1,
            'updateTime': 1,
            'canManage': true,
          }),
        );
      }
      return Future.value(_ok(null));
    };

    await tester.pumpWidget(
      _app(
        GroupFilePage(
          groupId: 'G1',
          pickFile: () async => GroupFileLocalFile(
            path: 'unused',
            fileName: 'big.bin',
            size: 2 * 1024 * 1024 + 1,
            contentTag: 'fp',
          ),
          readChunk: ({
            required path,
            required chunkIndex,
            required chunkSize,
            required totalChunks,
            required fileSize,
          }) async => List<int>.filled(
            chunkIndex == totalChunks - 1
                ? fileSize - chunkIndex * chunkSize
                : chunkSize,
            1,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(listCalls, 1);

    await tester.tap(find.widgetWithText(FilledButton, '上传'));
    await tester.pump();
    for (var i = 0; i < 100 && firstChunk == null; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(firstChunk, isNotNull);
    expect(find.text('已上传 0 / 2'), findsOneWidget);
    expect(
      tester.widget<FilledButton>(find.widgetWithText(FilledButton, '上传')).onPressed,
      isNull,
    );

    firstChunk!.complete();
    for (var i = 0; i < 200 && (completed == 0 || listCalls < 2); i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    await tester.pump();
    expect(completed, 1);
    expect(listCalls, 2);
    expect(find.textContaining('已上传'), findsNothing);
  });
}
