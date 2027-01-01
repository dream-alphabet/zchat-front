import 'package:flutter_test/flutter_test.dart';
import 'package:zchat/pages/discover/moments/publish.dart';

void main() {
  test('朋友圈视频仅支持 MP4，后缀大小写不敏感', () {
    expect(isSupportedMomentVideo('clip.mp4'), isTrue);
    expect(isSupportedMomentVideo('CLIP.MP4'), isTrue);
    expect(isSupportedMomentVideo('clip.mov'), isFalse);
    expect(isSupportedMomentVideo('mp4'), isFalse);
  });

  test('朋友圈视频时长必须大于 0 且不超过 60 秒', () {
    expect(isValidMomentVideoDuration(Duration.zero), isFalse);
    expect(isValidMomentVideoDuration(const Duration(seconds: 1)), isTrue);
    expect(isValidMomentVideoDuration(const Duration(seconds: 60)), isTrue);
    expect(
      isValidMomentVideoDuration(const Duration(seconds: 60, milliseconds: 1)),
      isFalse,
    );
  });

  test('视频占位显示 mm:ss', () {
    expect(formatMomentVideoDuration(const Duration(seconds: 5)), '00:05');
    expect(formatMomentVideoDuration(const Duration(seconds: 65)), '01:05');
  });

  test('朋友圈视频校验覆盖格式、大小和时长边界', () {
    expect(
      momentVideoValidationError(
        fileName: 'clip.mp4',
        size: 100 * 1000 * 1000,
        duration: const Duration(seconds: 60),
      ),
      isNull,
    );
    expect(momentVideoValidationError(fileName: 'clip.mov'), '仅支持 MP4 视频');
    expect(
      momentVideoValidationError(fileName: 'clip.mp4', size: 0),
      '视频文件无效',
    );
    expect(
      momentVideoValidationError(
        fileName: 'clip.mp4',
        size: 100 * 1000 * 1000 + 1,
      ),
      '视频不能大于100MB',
    );
    expect(
      momentVideoValidationError(
        fileName: 'clip.mp4',
        duration: const Duration(seconds: 60, milliseconds: 1),
      ),
      '视频时长不能超过60秒',
    );
    expect(
      momentVideoValidationError(
        fileName: 'clip.mp4',
        duration: Duration.zero,
      ),
      '无法读取视频信息',
    );
  });
}
