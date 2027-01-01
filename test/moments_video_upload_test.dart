import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart' hide FormData;
// ignore: depend_on_referenced_packages
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:zchat/api/request.dart';
import 'package:zchat/common/constants.dart';
import 'package:zchat/pages/discover/moments/publish.dart';
import 'package:zchat/routes/index.dart' show globalScaffoldMessengerKey;
import 'package:zchat/stores/contact.dart';
import 'package:zchat/theme/app_theme.dart';

class _StubAdapter implements HttpClientAdapter {
  Future<ResponseBody> Function(RequestOptions options)? handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (requestStream != null) {
      await requestStream.drain<void>();
    }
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

class _FakeImagePicker extends ImagePickerPlatform {
  XFile? video;

  @override
  Future<XFile?> getVideo({
    required ImageSource source,
    CameraDevice preferredCameraDevice = CameraDevice.rear,
    Duration? maxDuration,
  }) async {
    return video;
  }
}

class _PublishHost extends StatelessWidget {
  const _PublishHost();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: TextButton(
          onPressed: () {
            Navigator.pushNamed(context, RoutePath.momentsPublish);
          },
          child: const Text('打开发布'),
        ),
      ),
    );
  }
}

Widget _app(Duration duration) {
  return ScreenUtilInit(
    designSize: const Size(360, 640),
    builder: (context, _) => MaterialApp(
      theme: buildLightTheme(),
      scaffoldMessengerKey: globalScaffoldMessengerKey,
      routes: {
        RoutePath.momentsPublish: (_) => MomentsPublishPage(
          durationReader: (_) async => duration,
        ),
      },
      home: const _PublishHost(),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late File videoFile;
  late ImagePickerPlatform originalPicker;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('moment_video_test_');
    videoFile = File('${tempDir.path}${Platform.pathSeparator}clip.mp4')
      ..writeAsBytesSync([1, 2, 3]);
    originalPicker = ImagePickerPlatform.instance;
  });

  tearDown(() {
    ImagePickerPlatform.instance = originalPicker;
    tempDir.deleteSync(recursive: true);
    Get.reset();
  });

  Future<void> openVideoPicker(
    WidgetTester tester,
    XFile video,
    Duration duration,
  ) async {
    Get.testMode = true;
    Get.put(UserContactController());
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    ImagePickerPlatform.instance = _FakeImagePicker()..video = video;
    await tester.pumpWidget(_app(duration));
    await tester.tap(find.text('打开发布'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('__upload__')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('从相册中选择视频'));
    await tester.pump();
    await tester.pumpAndSettle();
  }

  XFile testVideo() {
    return XFile.fromData(
      Uint8List.fromList([1, 2, 3]),
      path: videoFile.path,
    );
  }

  testWidgets('朋友圈发布视频时只上传该视频', (tester) async {
    final adapter = _StubAdapter();
    final originalAdapter = request.dio.httpClientAdapter;
    request.dio.httpClientAdapter = adapter;
    addTearDown(() => request.dio.httpClientAdapter = originalAdapter);
    var uploadedFiles = <String>[];
    adapter.handler = (options) async {
      final data = options.data;
      if (data is FormData) {
        uploadedFiles = data.files
            .map((entry) => entry.value.filename ?? '')
            .toList();
      }
      return _ok('success');
    };

    await openVideoPicker(tester, testVideo(), const Duration(seconds: 5));

    expect(find.text('00:05'), findsOneWidget);
    await tester.runAsync(() async {
      await tester.tap(find.text('发表'));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pumpAndSettle();
    expect(uploadedFiles, ['clip.mp4']);
  });

  testWidgets('超过60秒的视频在选择阶段被拒绝', (tester) async {
    await openVideoPicker(
      tester,
      testVideo(),
      const Duration(seconds: 61),
    );

    expect(find.text('01:01'), findsNothing);
    expect(find.byKey(const ValueKey('__upload__')), findsOneWidget);
  });
}
