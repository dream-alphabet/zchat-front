import 'dart:async';
import 'dart:convert';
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

Map<String, dynamic> _folderJson({
  int id = 1,
  String name = '资料',
  bool canManage = true,
}) => {
  'id': id,
  'folderName': name,
  'creatorId': 'U1',
  'creatorName': '我',
  'createTime': 1700000000000,
  'updateTime': 1700000000000,
  'canManage': canManage,
};

Map<String, dynamic> _fileJson({
  required int id,
  required String name,
  int fileId = 30,
  bool canManage = true,
  int fileType = 2,
}) => {
  'id': id,
  'folderId': null,
  'folderName': null,
  'fileId': fileId,
  'fileName': name,
  'fileSize': 1048576,
  'fileType': fileType,
  'uploaderId': canManage ? 'U1' : 'U2',
  'uploaderName': canManage ? '我' : '小明',
  'createTime': 1700000000000,
  'updateTime': 1700000000000,
  'canManage': canManage,
};

Map<String, dynamic> _listJson(
  List<Map<String, dynamic>> files, {
  List<Map<String, dynamic>> folders = const [],
}) => {
  'quotaBytes': 2 * 1024 * 1024 * 1024,
  'usedBytes': 1024 * 1024,
  'folders': folders,
  'files': {
    'pages': 1,
    'total': files.length,
    'hasMore': false,
    'list': files,
  },
};

Widget _app(Widget home) => ScreenUtilInit(
  designSize: const Size(360, 640),
  builder: (context, _) => MaterialApp(
    theme: buildLightTheme(),
    scaffoldMessengerKey: globalScaffoldMessengerKey,
    navigatorObservers: [routeObserver],
    home: home,
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('群文件模型解析容错与字段映射', () {
    final res = GroupFileListRes.fromJson({
      'quotaBytes': 2147483648,
      'usedBytes': 1024,
      'folders': null,
      'files': null,
    });
    expect(res.quotaBytes, 2147483648);
    expect(res.usedBytes, 1024);
    expect(res.folders, isEmpty);
    expect(res.fileItems, isEmpty);

    final list = GroupFileListRes.fromJson(
      _listJson([_fileJson(id: 2, name: 'a.pdf')], folders: [_folderJson()]),
    );
    expect(list.folders.single.folderName, '资料');
    expect(list.folders.single.canManage, isTrue);
    expect(list.fileItems.single.fileName, 'a.pdf');
    expect(list.fileItems.single.folderId, isNull);

    final session = GroupFileUploadSession.fromJson({
      'uploadId': 'up-1',
      'chunkSize': 2097152,
      'totalChunks': 48,
      'uploadedChunks': 3,
      'expireTime': 1700000000000,
    });
    expect(session.uploadId, 'up-1');
    expect(session.totalChunks, 48);
    expect(session.uploadedChunks, 3);
  });

  testWidgets('群文件列表显示配额、文件夹、文件与按权限管理', (tester) async {
    final adapter = _StubAdapter();
    final originalAdapter = request.dio.httpClientAdapter;
    request.dio.httpClientAdapter = adapter;
    addTearDown(() {
      request.dio.httpClientAdapter = originalAdapter;
    });
    var listCalls = 0;
    String? renamePath;
    Object? renameBody;
    String? deletePath;
    adapter.handler = (options) {
      if (options.path == Api.getGroupFileList) {
        listCalls++;
        return Future.value(
          _ok(
            _listJson(
              [
                _fileJson(id: 1, name: 'report.pdf'),
                _fileJson(id: 2, name: 'other.txt', canManage: false),
              ],
              folders: [_folderJson()],
            ),
          ),
        );
      }
      if (options.path == '${Api.renameGroupFile}1') {
        renamePath = options.path;
        renameBody = options.data;
        return Future.value(_ok(_fileJson(id: 1, name: 'new.pdf')));
      }
      if (options.path == '${Api.deleteGroupFile}1') {
        deletePath = options.path;
        return Future.value(_ok('success'));
      }
      return Future.value(_ok(null));
    };

    await tester.pumpWidget(_app(const GroupFilePage(groupId: 'G1')));
    await tester.pumpAndSettle();

    expect(find.text('已用 1.0 MB / 2.0 GB'), findsOneWidget);
    expect(find.text('资料'), findsOneWidget);
    expect(find.text('report.pdf'), findsOneWidget);
    expect(find.text('other.txt'), findsOneWidget);
    expect(find.text('小明'), findsOneWidget);

    // 无管理权限的文件菜单只有保存项
    await tester.tap(find.byKey(const Key('group-file-more-2')));
    await tester.pumpAndSettle();
    expect(find.text('重命名'), findsNothing);
    expect(find.text('删除'), findsNothing);
    expect(find.text('保存到本地'), findsOneWidget);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();

    // 有管理权限的文件可重命名（只改主文件名并保留扩展名）
    await tester.tap(find.byKey(const Key('group-file-more-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('重命名'));
    await tester.pumpAndSettle();
    expect(find.text('编辑文件名'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('group-rename-input')), 'new');
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    expect(renamePath, '${Api.renameGroupFile}1');
    expect((renameBody as Map)['fileName'], 'new.pdf');
    expect(listCalls, 2);

    // 删除后重拉第一页
    await tester.tap(find.byKey(const Key('group-file-more-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    expect(find.text('确定删除该文件吗？'), findsOneWidget);
    await tester.tap(find.text('删除').last);
    await tester.pumpAndSettle();
    expect(deletePath, '${Api.deleteGroupFile}1');
    expect(listCalls, 3);
  });

  testWidgets('搜索、排序、进入文件夹传参正确且旧响应不覆盖新列表', (tester) async {
    final adapter = _StubAdapter();
    final originalAdapter = request.dio.httpClientAdapter;
    request.dio.httpClientAdapter = adapter;
    addTearDown(() {
      request.dio.httpClientAdapter = originalAdapter;
    });
    final requests = <RequestOptions>[];
    final deferred = <(RequestOptions, Completer<void>)>[];
    var listCalls = 0;
    adapter.handler = (options) {
      if (options.path == Api.getGroupFileList) {
        listCalls++;
        requests.add(options);
        if (listCalls == 1) {
          return Future.value(
            _ok(_listJson([_fileJson(id: 1, name: 'first.txt')])),
          );
        }
        final completer = Completer<void>();
        deferred.add((options, completer));
        final snapshot = _listJson(
          [_fileJson(id: listCalls, name: 'item-$listCalls.txt')],
          folders: [_folderJson()],
        );
        return completer.future.then(
          (_) => _ok(snapshot),
        );
      }
      return Future.value(_ok(null));
    };

    await tester.pumpWidget(_app(const GroupFilePage(groupId: 'G1')));
    await tester.pumpAndSettle();
    expect(find.text('first.txt'), findsOneWidget);

    // 排序切换
    await tester.tap(find.byKey(const Key('group-file-sort')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('文件名'));
    await tester.pumpAndSettle();
    expect(requests.last.queryParameters['sort'], 'name_asc');
    deferred.last.$2.complete();
    await tester.pumpAndSettle();

    // 连续两次搜索：旧请求晚到不能覆盖新结果
    await tester.enterText(find.byKey(const Key('group-file-search')), 'a');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    await tester.enterText(find.byKey(const Key('group-file-search')), 'b');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    for (var i = 0; i < 20 && deferred.length < 3; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(requests.last.queryParameters['keyword'], 'b');
    expect(deferred, hasLength(3));
    deferred[2].$2.complete();
    await tester.pumpAndSettle();
    expect(find.text('item-4.txt'), findsOneWidget);
    deferred[1].$2.complete();
    await tester.pumpAndSettle();
    expect(find.text('item-4.txt'), findsOneWidget);
    expect(find.text('item-3.txt'), findsNothing);

    // 清空搜索回到根目录，再进入文件夹
    await tester.enterText(find.byKey(const Key('group-file-search')), '');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    for (var i = 0; i < 20 && deferred.length < 4; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(deferred, hasLength(4));
    deferred[3].$2.complete();
    await tester.pumpAndSettle();

    // 进入文件夹：带 folderId 请求
    await tester.tap(find.byKey(const Key('group-folder-1')));
    for (var i = 0; i < 20 && deferred.length < 5; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(deferred, hasLength(5));
    expect(requests.last.queryParameters['folderId'], '1');
    deferred.last.$2.complete();
    await tester.pumpAndSettle();
  });
}
