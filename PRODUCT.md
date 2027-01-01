# Product

<!-- impeccable:product-schema 1 -->

## Platform

adaptive

## Users

面向公众的 IM 产品，主要用户是普通手机用户（Flutter 构建，Android 已验证，iOS 未验证）。他们在日常聊天、群聊、朋友圈和一对一音视频通话中与好友保持联系；首次使用通过邮箱 + 昵称 + 密码与图形验证码注册，之后通过联系人、群聊、二维码和搜索找到彼此。

## Product Purpose

zchat 是一个自建服务端的即时通讯客户端：单聊与群聊（文字、图片、视频、文件、语音、合并转发、多选与搜索定位）、实时 WebSocket 推送、联系人关系（好友申请、备注、仅聊天）、朋友圈（图文、点赞评论、背景图）、基于 WebRTC 的一对一语音/视频通话，以及内置 AI 机器人。产品用于向普通用户提供完整、可控的聊天体验，后端自部署、数据自有。

## Positioning

自建服务端的完整 IM 客户端：聊天、联系人、朋友圈、通话和 AI 机器人都由同一套自有后端提供，可私有化部署，不依赖第三方消息云。

## Operating Context

- 客户端通过 `--dart-define=ZCHAT_HOST` 指定后端，默认 HTTPS/WSS，自签证书 CA 随包内置（`lib/assets/certs/zchat_ca.pem`）。
- 需要后端在线并配置 TURN 服务器才能进行跨网络音视频通话。
- 开发者为同一人维护前后端两个仓库，需求与设计记录在仓库根目录 `docs/superpowers/specs/` 与 `docs/superpowers/plans/`。
- UI 参考图在根目录 `参考页面/`（微信真机截图：朋友圈、通讯录、聊天、添加好友），设计稿基准 360×640。
- 目标设备以 Android 手机为主（竖屏为主，兼容横屏与宽屏窗口）；平板与折叠屏尚未列为明确目标，宽屏按 720dp 居中单栏兼容，list-detail 留作后续评估。

## Capabilities and Constraints

- 已实现：登录/注册（邮箱+验证码）、会话列表、聊天页（文本/图片/视频/文件/语音/名片/聊天记录/合并转发）、多选与转发、消息撤回（5 分钟）、联系人搜索与申请、群聊与群管理（名称/公告/成员/二维码/解散）、朋友圈发布与互动、扫一扫与我的二维码、一对一语音/视频通话、AI 机器人（多模态、Markdown 回复、10 条/分钟限流）。
- 技术约束：Flutter + GetX + dio + web_socket_channel + flutter_screenutil；Android minSdk 24，iOS 部署目标 13.0；Android release 从 `android/key.properties` 读取正式签名配置，缺失时构建失败。
- 协议耦合：前端 `lib/model/enums/` 与后端 `entity/enums/` 必须同步；`test/smoke_test.dart` 有枚举一致性断言。
- iOS 未在真机验证；仅 Android 真机验证过。
- 待决：是否补齐 iOS 真机验证、是否发布到应用商店。

## Brand Commitments

- 应用名 zchat。
- 视觉方向：克制、清晰的常规聊天工具方向（标准做法，并肩微信/Telegram 与 Notion/Linear）：白色内容面、浅冷灰壳层、保留蓝色主色 #1486ED 作唯一强调；详见 `DESIGN.md`。
- 用户可见文案为简体中文。

## Evidence on Hand

- `参考页面/`：微信真机截图 8 张（朋友圈、通讯录、聊天页面、添加好友）。
- `docs/superpowers/specs/`、`docs/superpowers/plans/`：历史需求与实现计划。
- `.impeccable/critique/2026-12-30T11-50-24Z__front.md`：首次设计批评（19/40）。
- `DESIGN.md`：由现有代码生成的当前设计系统。

## Product Principles

1. **聊天是核心**：任何改动不能让"发消息、收消息、看历史"变慢或不可用。
2. **隐私与数据自有**：消息与文件留在自有后端，文件鉴权必须在服务端完成。
3. **克制而一致**：视觉服从微信式克制，蓝色强调只服务关键操作，不做装饰性选择。
4. **状态必须可见**：发送、失败、加载、空态和错误都要给用户明确反馈和下一步。

## Accessibility & Inclusion

- Android 系统字号缩放应被尊重（字号使用 `.sp` 并避免固定宽度截断）。
- 交互热区不低于 48×48dp，并提供屏幕阅读器可读的名称（`Semantics`/`tooltip`）。
- 正文对比度不低于 WCAG AA（4.5:1）。
