---
name: zchat Front
description: Mobile IM client (Flutter/GetX) — clean standard IM: white surfaces, cool-grey shell, one blue accent
colors:
  primary: "#1486ED"
  primary-fill: "#0B6AC9"
  link-light: "#0B6AC9"
  link-dark: "#4DA3F5"
  primary-soft: "rgba(20,134,237,0.10)"
  page-bg: "#F5F6F8"
  surface: "#FFFFFF"
  chrome: "#FFFFFF"
  input-bg: "#F1F3F6"
  bubble-other: "#F1F3F6"
  pinned-row: "#F3F5F8"
  divider: "#E5E7EB"
  text-primary: "#0E1116"
  text-secondary: "#5F6672"
  text-hint: "#5F6672"
  danger: "#EF4444"
  danger-fill: "#B42318"
  danger-text: "#B42318"
  danger-text-dark: "#F87171"
  disabled-bg: "#F1F3F6"
  arrow-right: "#858A93"
  page-bg-dark: "#0B0D10"
  surface-dark: "#14171C"
  menu-bg-dark: "#232830"
  switch-off: "#8A8F98"
  switch-off-dark: "#5F6672"
  input-bg-dark: "#20242B"
  bubble-other-dark: "#20242B"
  divider-dark: "#262A31"
  text-primary-dark: "#F3F4F6"
  text-secondary-dark: "#9CA3AF"
  text-hint-dark: "#8C929C"
typography:
  large-title:
    fontFamily: "MyInter, MyEmoji, sans-serif"
    fontSize: "20sp"
    fontWeight: 700
  title:
    fontFamily: "MyInter, MyEmoji, sans-serif"
    fontSize: "16sp"
    fontWeight: 600
  list-name:
    fontFamily: "MyInter, MyEmoji, sans-serif"
    fontSize: "15sp"
    fontWeight: 600
  body:
    fontFamily: "MyInter, MyEmoji, sans-serif"
    fontSize: "16sp"
    fontWeight: 400
    lineHeight: 1.35
  preview:
    fontFamily: "MyInter, MyEmoji, sans-serif"
    fontSize: "13sp"
    fontWeight: 400
  caption:
    fontFamily: "MyInter, MyEmoji, sans-serif"
    fontSize: "12sp"
    fontWeight: 400
  micro:
    fontFamily: "MyInter, MyEmoji, sans-serif"
    fontSize: "11sp"
    fontWeight: 400
rounded:
  sm: "4px"
  md: "8px"
  lg: "12px"
  bubble: "16px"
  pill: "24px"
spacing:
  xs: "4px"
  sm: "8px"
  md: "12px"
  lg: "16px"
  xl: "20px"
  xxl: "24px"
components:
  primary-button:
    backgroundColor: "{colors.primary-fill}"
    textColor: "{colors.surface}"
    rounded: "{rounded.pill}"
    height: "48px"
  chat-bubble-self:
    backgroundColor: "{colors.primary-fill}"
    textColor: "{colors.surface}"
    rounded: "{rounded.bubble}"
    padding: "9px 12px"
  chat-bubble-other:
    backgroundColor: "{colors.bubble-other}"
    textColor: "{colors.text-primary}"
    rounded: "{rounded.bubble}"
    padding: "9px 12px"
  input-field:
    backgroundColor: "{colors.input-bg}"
    textColor: "{colors.text-primary}"
    rounded: "{rounded.lg}"
    height: "40px"
  page-header:
    backgroundColor: "{colors.chrome}"
    textColor: "{colors.text-primary}"
    height: "50px"
  bottom-nav:
    backgroundColor: "{colors.chrome}"
    textColor: "{colors.text-secondary}"
    activeTextColor: "{colors.primary}"
    height: "56px"
  session-row:
    backgroundColor: "{colors.surface}"
    textColor: "{colors.text-primary}"
    previewColor: "{colors.text-secondary}"
    height: "72px"
  unread-badge:
    backgroundColor: "{colors.danger-fill}"
    textColor: "{colors.surface}"
    rounded: "{rounded.pill}"
  send-button:
    backgroundColor: "{colors.primary}"
    iconColor: "{colors.surface}"
    rounded: "{rounded.pill}"
    size: "48px"
---

# Design System: zchat Front

## Overview
**Creative North Star: "常规做法的工艺" (The category standard, executed impeccably)**

zchat 是一部移动端即时通讯客户端，视觉方向取**常规做法（微信 / Telegram 的布局习惯）**，但把**工艺水平**对齐微信/Telegram 与 Notion/Linear：白色内容面、浅冷灰壳层、一个蓝色主色，靠排版、间距和层级取胜，不靠装饰。没有阴影堆叠、没有渐变、没有装饰图形；界面克制、清晰、可预期。

本轮是"替换视觉世界"之后的第一块落地画面：会话列表（`ChatPage`）与聊天消息页（`ChatMessagePage`）。其余页面沿用同一套 token 与组件，逐步迁移。

**Key Characteristics:**
- 白色内容面 + 浅冷灰壳层：列表/消息区 `#FFFFFF`，页面壳、顶栏、输入栏 `#F5F6F8`，输入框/搜索框 `#F1F3F6`。
- 单蓝强调：`#1486ED` 用于图标、描边与选中态；承载白字的填充用 `#0B6AC9`；蓝色文字用 `link`（浅色 `#0B6AC9` / 深色 `#4DA3F5`）。红色只用于未读徽标与危险操作。
- 平面层级：内容面与壳层用底色区分，列表行内缩细分隔线 `#E5E7EB`；只有 SnackBar、录音面板、弹出菜单允许 elevation。
- 圆角阶梯：气泡 16px、输入条/卡片 12px、列表头像与列表图标 8px、胶囊 20–24px。
- 固定字号阶梯：20/18/16/15/13/12/11sp，全部由 `Theme.of(context).textTheme` 角色提供，页面不写内联 `fontSize`（仅媒体覆盖层可保留特例）；字号一律 `.sp`，列表时间用等宽数字（tabular figures）。

## Colors
颜色全部从 `lib/theme/app_theme.dart` 的 `AppColors` token 取；页面按当前明暗取 `AppPalette.of(context)`（浅色/深色各一套）。

### Primary
- **Brand Blue** (`#1486ED`): 图标、发送按钮、未读与选中态及 10% 高亮背景（`AppColors.primary.withValues(alpha: 0.10)`）；不用于承载白字的填充面或浅色面上的小字。
- **Primary Fill** (`#0B6AC9`): 承载白字的填充面（自己气泡、`PrimaryButton`、验证按钮），白字对比 5.36:1。
- **Link**（浅色 `#0B6AC9` / 深色 `#4DA3F5`）: 蓝色文字与链接（昵称、评论名、文字按钮、底部导航选中文字），各自表面 ≥4.5:1。
- **Danger** (`#EF4444`): 仅非文字强调（图标、收藏心形、挂断底色）。**Danger Text**（浅色 `#B42318` / 深色 `#F87171`）用于错误提示、破坏性操作文字与确认按钮；**Danger Fill** (`#B42318`) 用于未读徽标底色，白字对比 6.57:1。

### Neutral（浅色）
- **Surface** (`#FFFFFF`): 会话列表行、聊天消息区、顶栏、底部导航。
- **Page / Shell** (`#F5F6F8`): 页面壳层、输入栏背景。
- **Input** (`#F1F3F6`): 搜索框、输入框、对方气泡（`bubbleOther`）。
- **Pinned Row** (`#F3F5F8`) / **Section** (`#F5F6F8`): 置顶分组头与列表分组头底色（`sectionBg`）。
- **Icon Tile** (`#E8F1FC`): 联系人功能图标底色（`iconBg`），图标用 `#1486ED`。
- **Divider** (`#E5E7EB`): 列表行内缩分隔线、输入栏上下边线、文件/引用卡片描边。
- **Text Primary** (`#0E1116`): 标题、名称、正文。
- **Text Secondary / Hint** (`#5F6672`): 预览、时间、说明、占位符（浅底 ≥5.2:1）。箭头用 `arrowRight` (`#858A93`，白底 3.47:1)。
- **On Primary / On Media** (`Colors.white`): 主色填充上的白字用 `onPrimary`；媒体/相机/封面覆盖层用 `onMedia`、`onMediaSecondary`、`onMediaDivider`。
- **媒体覆盖层**：`mediaScrim`(60% 黑)、`mediaControlBg`(40% 黑)、`mediaMenuBg`(`#4B4B4B`)、`mediaPlaceholder`(`#575757`)、`recordingPanelBg`(深色录音面板)；二维码固定用 `qrBackground` 纯白。
- **阴影**：`shadowSoft`(`black26`)、`shadowMedium`(`black38`)、`shadowStrong`(`black54`)；页面不直接写黑色透明度。

### Neutral（深色，`ThemeMode.system` 跟随系统）
- Page `#0B0D10`、Surface/Chrome `#14171C`、Input/Bubble `#20242B`、Pinned `#181B21`、Divider `#262A31`。
- Text Primary `#F3F4F6`、Secondary `#9CA3AF`、Hint `#8C929C`。

### Named Rules
**The One Accent Rule.** 一屏只出现一个强调色 `#1486ED`。红色只做未读、错误与危险操作。蓝色不铺大面积背景，只落在气泡、按钮、选中态和小徽标上。

**The No-Tail Rule.** 气泡不带小三角尾巴，圆角 16px 统一四面；靠头像方向和左右对齐表达sender。

## Typography
**Body Font:** `MyInter`（Inter 18pt Medium）配 `MyEmoji`（NotoColorEmoji）回退，中文落系统无衬线。**图标规范：** 产品功能图标（会话/通讯录/功能入口）用 `MyIcon`（`lib/assets/fonts/iconfont.ttf`），尺寸 20dp（列表/按钮）或 24dp（顶栏/底栏）；通用操作与系统图标用 Material Icons，同尺寸两档（行内箭头/复选/徽标等嵌入式小图标除外）；同一控件不混用两套；双轨分工已确认，暂不整体迁移到 Material Symbols；禁用态用 `palette.textHint`，次要态用 `palette.textSecondary`；界面不新增 PNG 图标（仅默认头像与空态插画保留图片资源）。

- **Large Title** (20sp, w700): 一级页面（会话列表）左对齐大标题。
- **Cover Title** (18sp, w600): 封面昵称、群二维码标题等次级大标题。
- **Title** (16sp, w600): 顶栏标题、弹窗标题。
- **List Name** (15sp, w600): 会话名称。
- **Body** (16sp / 15sp): 聊天气泡与输入框正文 16sp（行高 1.35），列表正文/说明 15sp。
- **Preview** (13sp): 会话最后一条消息、系统通知。
- **Caption** (12sp): 时间、分隔时间戳、分组标签（等宽数字）。
- **Micro** (11sp): 徽标数字、辅助说明。

## Layout
- 设计稿基准 `Size(360, 640)`；纵向用 `.h`，横向 `.w`，字号 `.sp`，圆角 `.r`。
- 会话列表：顶栏（大标题 + 右侧 48×48 搜索/更多）→ 48 高胶囊搜索框 → 置顶分组头与置顶行 → 其余会话行（行高约 72，左侧 16 内边距，头像 48，行内分隔线缩进 76）。
- 聊天页：顶栏（返回 + 居中会话名 + 多选/更多）→ 消息反转列表（底部留 12）→ 底部输入栏（语音、输入胶囊、表情、更多/发送，左右 8 内边距，上下 8，顶部 1px 分隔线）。
- 宽屏（≥600dp）：左侧 NavigationRail 替代底栏；除全屏媒体页（通话/扫一扫/聊天页/朋友圈页）外，命名路由统一经 `AdaptiveContent` 限制在 720dp 内居中，手机与横屏 ≤720dp 原样铺满。PRODUCT.md 明确目标设备以 Android 手机为主、平板/折叠屏暂非目标；已评估 ≥1200dp 聊天 list-detail（聊天页依赖路由参数与活跃会话状态，双栏需共享选中会话与新页面生命周期），本次保持单栏 720dp 居中，list-detail 留作后续大改。
- 间距节奏 4/8/12/16/20/24。

## Elevation & Depth
**原则：平面。** 页面、列表、气泡不用阴影；层级靠 `#FFFFFF` 内容面与 `#F5F6F8` 壳层、1px `#E5E7EB` 分隔线区分。仅弹层允许 elevation：底部弹层圆角 16 顶部、弹出菜单 elevation 8、录音面板与"回到最新消息"用 Material elevation 3–6、SnackBar 用主题默认反色面。

## Shapes
- 头像 48 圆形（会话列表）、44 圆形（通讯录/选择器列表）、40 圆形（消息页）。
- 气泡 16px 圆角；文件/聊天记录卡片 12px；头像/列表图标 8px；表格用 4px。
- 胶囊：搜索框（24px）、输入框（20px）、主按钮（24px）、"回到最新消息"（24px）。
- 录音面板 12px 圆角、深色底。

## Components
- **PageHeader** — 高 50：`large` 时标题 20sp 粗体左对齐，非 large 时标题居中 16sp w600；左侧返回与右侧搜索/更多都是 48×48 热区 + 语义标签；更多菜单基于 Material `showMenu`，surface 底、圆角 12、elevation 8，每项 48 高。
- **Session Row** — 48 圆形头像 + 未读徽标；第一行名称 15sp w600 与右对齐时间 12sp 等宽数字；第二行 13sp 预览单行省略；置顶行用 `pinnedRow` 底并带"置顶"分组标签。长按弹出圆角 16 置顶菜单。
- **Chat Bubble** — 自己：`primaryFill` 填充白字；对方：`bubbleOther` 底深色字；16px 圆角无尾巴，内边距 12×9；系统通知 13sp 居中 `textHint`；时间戳 12sp 居中。
- **Composer** — 底部输入栏：语音按钮（48×48，图标 28）、输入胶囊（48 高，`#F1F3F6`，提示"说点什么…"）、表情按钮、更多（加号）或发送（48 圆形主色、白色向上箭头）。按下语音/表情/更多切换为键盘按钮。语音按钮按下即显示"正在准备录音…"并常驻"按住说话，上滑取消发送"提示。
- **Primary Button** — `PrimaryButton`：胶囊、`primaryFill`、白字 w600、最小高 48；禁用用 `disabledBg` + `textHint`；`busy` 转圈。用于登录/注册、发送确认、创建群、评论提交、合并转发。
- **Input Field** — 填充 `inputBg`，无边框，圆角 8（搜索框为胶囊 24），hint `textHint`；登录/注册带行内错误与标签。
- **Unread Badge** — Material `Badge`，红色胶囊白字，超过 99 显示 `99+`；免打扰显示 10px 红点。
- **Toast** — Material `SnackBar`（floating）经 `globalScaffoldMessengerKey` 全局展示，默认 1.5 秒，由 `ScaffoldMessenger` 排队并支持读屏播报。
- **Moments Post Card** — 白底、9 宫格 1:1、`#F5F5F5` 操作区、评论按钮为 `PrimaryButton`。
- **Bottom Nav** — 窄屏 `BottomNavigationBar`：`#FFFFFF`（深色 `#14171C`）背景，上边 1px 分隔线；24px Material 图标、11sp 标签，选中主色，未选中 `textSecondary`，无涟漪；≥600dp 宽屏改用左侧 `NavigationRail`。
- **AppDialog** — `lib/widgets/dialog.dart` 的 `showAppDialog` 包装 Material `AlertDialog`。surface 底、圆角 16、标题 `titleMedium` 16sp w600 `textPrimary`、正文 `bodyMedium` 15sp `textSecondary`（限高 360 可滚动）、底部 Material `TextButton` 最小 48 高（取消次要色、确认主色 `link`、危险操作 `palette.dangerText`）。`showPromptDialog`/`showContentDialog` 返回 `Future<bool?>`/`Future<void>`，调用方无需改。
- **AppMenu** — `lib/widgets/app_menu.dart` 的 `showAppMenu(context, offset, items)` 基于 Material `showMenu` + `PopupMenuItem`。surface 底 + elevation 8 + 圆角 12 + 1px 分隔线，每项 48 高（图标 20、文字 `labelLarge` 15sp w600），点外部关闭并返回关闭回调；`PageHeader` 的「更多」与朋友圈操作菜单共用。


## Do's and Don'ts
### Do:
- **Do** 内容面用 `surface` 白，壳层用 `pageBg` 浅冷灰，输入/气泡用 `inputBg`/`bubbleOther`；深色一律走 `AppPalette.of(context)`。
- **Do** 主色统一 `#1486ED`：填充/图标/选中态用 `primary`，承载白字的填充用 `primaryFill`，蓝色文字用 `AppPalette.of(context).link`。
- **Do** 气泡 16 圆角无尾巴，内边距 12×9；自己气泡用 `primaryFill`，发送按钮用 48 圆形主色。
- **Do** 所有可点控件至少 48×48 热区并加 `Semantics` 标签；字号用 `.sp`，纵向用 `.h`。
- **Do** 宽屏单栏内容用 `AdaptiveContent` 限宽 720dp 居中；产品图标用 `MyIcon`、系统/通用图标用 Material Icons，同控件不混用，20/24dp 两档。
- **Do** 破坏性操作（退出登录、撤回、删除）用 `palette.dangerText` 文字并在确认按钮上写明动作；未读徽标底用 `AppColors.dangerFill`。

### Don't:
- **Don't** 新增 `#005FFF` 或其他第二主蓝；不要给页面或列表加阴影/渐变/装饰图形。
- **Don't** 用低于 `#5F6672` 的灰做 12–14sp 文字（对比度不足）；深色模式不要写死 `Colors.white`/`Colors.black`。
- **Don't** 用 `.w` 写纵向 `height`/`padding.top`/`bottom`；不要新写 `fontSize: xx.w`。
- **Don't** 新写裸 `GestureDetector(child: Icon(...))` 当按钮：用 `InkClick`/`InkWell`/`InkResponse` 或 48×48 热区 + `Semantics`。
- **Don't** 在页面里硬编码新颜色；新值先进入 `AppColors`/`AppPalette` token 类再引用。
