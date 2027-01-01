import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:zchat/model/chat.dart';
import 'package:zchat/model/common.dart';
import 'package:zchat/model/moments.dart';
import 'package:zchat/pages/chat/rtc_helper.dart';
import 'package:zchat/pages/discover/scan.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('迟到的 callEnd 消息 id 不匹配当前通话时忽略', () {
    expect(isRtcCallEndForMessage({'messageId': 2}, 2), isTrue);
    expect(isRtcCallEndForMessage({'messageId': 1}, 2), isFalse);
    expect(isRtcCallEndForMessage(null, 2), isFalse);
    expect(isRtcCallEndForMessage('bad', 2), isFalse);
  });

  test('ICE 候选发送失败后保留批次并重试', () async {
    final sent = <List<Map<String, dynamic>>>[];
    var fail = true;
    final batcher = IceCandidateBatcher(
      'U1',
      sendSignal: (contactId, signalType, data) async {
        sent.add(List<Map<String, dynamic>>.from(data as List));
        if (fail) {
          fail = false;
          throw Exception('network');
        }
      },
    );

    batcher.add(
      RTCIceCandidate('candidate:1 1 udp 1 1.1.1.1 1 typ host', '0', 0),
    );
    batcher.flush();
    await Future<void>.delayed(const Duration(milliseconds: 550));

    expect(sent, hasLength(2));
    expect(sent[1], sent[0]);
    batcher.cancel();
  });

  test('最新评论回写按时间正序排列', () {
    MomentsCommentItem comment(int id) => MomentsCommentItem(
      id: id,
      postId: 1,
      userId: 'U$id',
      nickname: 'n$id',
      content: 'c$id',
      createTime: '$id',
    );
    final ordered = commentsOldestFirst([comment(3), comment(2), comment(1)]);
    expect(ordered.map((c) => c.id).toList(), [1, 2, 3]);
  });

  test('扫码页只在当前路由且未处理二维码时启动相机', () {
    expect(
      canRunScanner(mounted: true, isCurrentRoute: true, processing: false),
      isTrue,
    );
    expect(
      canRunScanner(mounted: true, isCurrentRoute: false, processing: false),
      isFalse,
    );
    expect(
      canRunScanner(mounted: true, isCurrentRoute: true, processing: true),
      isFalse,
    );
    expect(
      canRunScanner(mounted: false, isCurrentRoute: true, processing: false),
      isFalse,
    );
  });

  test('接听后等待连接超时只在未接通且未挂断时触发', () {
    expect(
      shouldTimeoutAcceptWait(
        mounted: true,
        isManualHangup: false,
        isAgreeing: true,
        isAccept: false,
      ),
      isTrue,
    );
    expect(
      shouldTimeoutAcceptWait(
        mounted: true,
        isManualHangup: false,
        isAgreeing: true,
        isAccept: true,
      ),
      isFalse,
    );
    expect(
      shouldTimeoutAcceptWait(
        mounted: true,
        isManualHangup: true,
        isAgreeing: true,
        isAccept: false,
      ),
      isFalse,
    );
  });

  test('分页响应解析 hasMore 布尔值', () {
    final page = PageRes.fromJson({
      'pages': 1,
      'total': 0,
      'list': [],
      'hasMore': false,
    });
    expect(page.hasMore, isFalse);
    expect(page.pages, 1);
  });
}
