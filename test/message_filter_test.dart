import 'package:flutter_test/flutter_test.dart';
import 'package:zchat/model/chat.dart';
import 'package:zchat/model/moments.dart';

ChatMessageRes message({int messageType = 0, String? sendUserId = 'U1', String sessionId = 's1'}) {
  return ChatMessageRes(
    messageId: 1,
    sessionId: sessionId,
    messageType: messageType,
    messageContent: 'hi',
    sendUserId: sendUserId,
    sendUserNickname: 'u1',
    sendTime: 1,
    contactId: 'U2',
    contactName: '',
    contactType: 0,
    fileId: null,
    fileName: null,
    fileType: null,
    fileSize: null,
    status: 1,
    data: null,
  );
}

void main() {
  test('聊天页只接收当前会话消息', () {
    expect(isMessageInSession(message(sessionId: 's1'), 's1'), isTrue);
    expect(isMessageInSession(message(sessionId: 's2'), 's1'), isFalse);
  });

  test('通话页只接收当前对端发来的 RTC 信令', () {
    // 4 是 RTC_SIGNAL 类型
    expect(isRtcSignalFromPeer(message(messageType: 4, sendUserId: 'U2'), 'U2'), isTrue);
    expect(isRtcSignalFromPeer(message(messageType: 4, sendUserId: 'U3'), 'U2'), isFalse);
    expect(isRtcSignalFromPeer(message(messageType: 0, sendUserId: 'U2'), 'U2'), isFalse);
  });

  test('撤回旧消息不更新会话预览', () {
    final older = message();
    final latest = message()..messageId = 2;
    expect(isLatestMessage(older, [latest, older]), isFalse);
    expect(isLatestMessage(latest, [latest, older]), isTrue);
    expect(isLatestMessage(older, []), isTrue);
  });

  test('清空备注后会话名回退到原始名称', () {
    ChatSessionRes session({String? remark}) => ChatSessionRes(
      sessionId: 's1',
      contactId: 'U1',
      contactType: 0,
      remark: remark,
      originName: '张三',
      lastMessage: '',
      lastReceiveTime: 1,
    );
    expect(session(remark: '').contactName, '张三');
    expect(session(remark: null).contactName, '张三');
    expect(session(remark: '老张').contactName, '老张');
  });

  test('朋友圈视频封面地址', () {
    final media = MomentsMediaItem(
      mediaType: 2,
      fileId: 7,
      fileName: 'clip.mp4',
      sortOrder: 0,
    );
    expect(media.coverUrl, endsWith('/files/moments/7_cover.jpg'));
  });
}
