import 'package:dio/dio.dart';
import 'package:zchat/api/request.dart';
import 'package:zchat/common/constants.dart';
import 'package:zchat/model/user.dart';

// 获取图形验证码
Future<CaptchaRes> getCaptchaApi() async {
  return CaptchaRes.fromJson((await request.get(Api.getCaptcha)));
}

// 登录接口
Future<LoginRes> loginApi(LoginReq data) async {
  return LoginRes.fromJson(
    (await request.post(Api.login, data: data.toJson())),
  );
}

// 退出登录接口
Future<void> logoutApi() async {
  await request.get(Api.logout);
}

// 注册接口
Future<void> registerApi(RegisterReq data) async {
  await request.post(Api.register, data: data.toJson());
}

// 获取当前用户信息
Future<UserInfo> getUserInfoApi() async {
  return UserInfo.fromJson((await request.get(Api.getUserInfo)));
}

// 更新用户头像（带图片，走 5 分钟上传超时）
Future<void> updateUserAvatarApi(UpdateAvatarReq data) async {
  await request.upload(
    Api.updateUserAvatar,
    FormData.fromMap(data.toJson()),
    timeout: const Duration(seconds: 60),
  );
}

// 更新用户信息(性别/个性签名/添加类型)
Future<UserInfo> updateUserInfoApi(UpdateUserInfoReq data) async {
  return UserInfo.fromJson((await request.post(Api.updateUserInfo, data: data.toJson())));
}

// 获取 TURN 短期凭证（用于音视频通话中继鉴权）
Future<Map<String, dynamic>> getTurnCredentialsApi() async {
  final data = await request.get(Api.turnCredentials);
  return Map<String, dynamic>.from(data as Map);
}
