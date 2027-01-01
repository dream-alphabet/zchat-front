# zchat 前端（Flutter）

微信风格的即时通讯 App 前端，配合 [zchat 后端](https://github.com/dream-alphabet/zchat-backend) 使用。

## 项目简介

使用 Flutter 开发的聊天应用，覆盖主流 IM 功能：

- **单聊 / 群聊**：文字、图片、视频、文件、语音消息，合并转发，多选消息，消息搜索定位
- **实时通信**：WebSocket 消息实时推送、会话未读计数、输入中状态（机器人）
- **朋友圈**：图文发布、点赞评论、背景图、个人主页
- **音视频通话**：基于 WebRTC 的一对一视频/语音通话（需自建 TURN 服务器）
- **AI 机器人**：内置机器人（zchat机器人），支持多模态（文字/图片），markdown 渲染回复
- **社交**：好友申请/验证、备注、仅聊天、群管理（改名/公告/二维码/退群解散）
- **工具**：扫一扫（二维码）、我的二维码、搜索（用户/群聊/聊天记录）

## 技术栈

| 分类 | 技术 |
|------|------|
| 框架 | Flutter / Dart |
| 状态管理 | GetX |
| 网络 | dio、web_socket_channel |
| 音视频 | flutter_webrtc（通话）、video_player（播放）、record（语音消息）、audioplayers（铃声） |
| 媒体 | image_picker、image_cropper、gal（保存相册）、photo_view（预览） |
| 其他 | permission_handler、mobile_scanner、flutter_markdown、flutter_screenutil、get_storage、shared_preferences |

## 环境要求

- Flutter 3.44+（Dart 3.12+）
- Android：minSdk 24（Flutter 默认），targetSdk 跟随 Flutter 版本
- iOS：部署目标 13.0
- 需要先启动后端服务（见 [zchat-backend](https://github.com/your-username/zchat-backend) 仓库说明）

## Quick Start

```bash
# 1. 后端地址通过 dart-define 覆盖（默认 192.168.1.151，默认 HTTPS/WSS）
#    flutter run --dart-define=ZCHAT_HOST=192.168.x.x
#    本地临时用 HTTP 调试需后端无证书且显式放行：
#    flutter run --dart-define=ZCHAT_HOST=192.168.x.x --dart-define=ZCHAT_SCHEME=http --dart-define=ZCHAT_WS_SCHEME=ws

# 2. 拉取依赖
flutter pub get

# 3. 运行（Android 真机/模拟器）
flutter run --dart-define=ZCHAT_HOST=192.168.x.x
```

首次使用请在 App 内注册账号（邮箱 + 昵称 + 密码，含图形验证码），注册需后端在线。

## 功能模块

```
lib/
├── api/           # 接口封装（dio）
├── common/        # 常量、工具、websocket 客户端、全局事件
├── model/         # 数据模型与枚举
├── pages/
│   ├── auth/      # 登录/注册
│   ├── main/      # 主页（会话/联系人/发现/我的）
│   ├── chat/      # 聊天页、通话页、聊天记录
│   ├── contact/   # 联系人、群管理、好友设置
│   ├── discover/  # 朋友圈、扫一扫
│   └── my/        # 个人资料、二维码
├── stores/        # GetX 状态（用户/会话/token）
└── widgets/       # 通用组件（头像、朋友圈卡片等）
```

## 注意事项

- **iOS 未经过真机测试**：当前只在 Android 真机上验证过。iOS 构建需 macOS + Xcode + CocoaPods，`Info.plist` 的权限描述（相机/麦克风/相册）已配置，但未经真机验证，如遇问题请提 issue。
- **应用包名**：`code.dream.zchat`（Android applicationId / iOS bundle id）
- **发布签名**：Android release 构建从 `android/key.properties`（已忽略、不入库）读取 `storeFile`、`storePassword`、`keyAlias`、`keyPassword`；缺失时 release 构建会直接失败，debug 构建不受影响。
- **网络**：默认使用 HTTPS/WSS，Android 禁止明文流量；自签证书 CA 已内置在 `lib/assets/certs/zchat_ca.pem`，后端证书 SAN 必须包含所用 IP/域名，否则需重新签发并同步该文件与 `android/app/src/main/res/raw/zchat_ca.crt`。
- **音视频通话**：需要可公网访问的 TURN 服务器（见后端部署说明），否则仅局域网内可通话。
- **图片内存**：消息列表图片按显示尺寸解码（cacheWidth），避免大图全分辨率加载。
