import 'package:flutter_test/flutter_test.dart';
import 'package:zchat/common/constants.dart';
import 'package:zchat/model/enums/chat.dart';
import 'package:zchat/model/user.dart';

void main() {
  test('UserInfo 不再依赖 password 字段', () {
    final info = UserInfo.fromJson({
      'userId': 'U1',
      'email': 'a@b.com',
      'nickname': 'nick',
      'joinType': 1,
      'gender': 0,
      'personDesc': '',
      'createTime': 1,
      'lastLoginTime': null,
      'lastOffTime': null,
    });
    expect(info.userId, 'U1');
    expect(info.toJson().containsKey('password'), isFalse);
  });

  test('host 可通过 dart-define 覆盖', () {
    // 未传 ZCHAT_HOST 时使用默认值
    expect(GlobalConstants.host, isNotEmpty);
    // 默认走 HTTPS/WSS，避免明文传输登录态与聊天内容
    expect(GlobalConstants.baseUrl, startsWith('https://'));
    expect(GlobalConstants.fileUrl, startsWith('https://'));
    expect(GlobalConstants.wsUrl, startsWith('wss://'));
  });

  test('消息类型常量与后端一致', () {
    expect(MessageTypeEnum.text.type, 0);
    expect(MessageTypeEnum.file.type, 1);
    expect(MessageTypeEnum.rtcSignal.type, 4);
    expect(MessageTypeEnum.systemNotice.type, 5);
    expect(MessageTypeEnum.voice.type, 7);
    expect(MessageTypeEnum.chatRecord.type, 8);
  });
}
