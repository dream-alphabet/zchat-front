import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:zchat/common/animation.dart';
import 'package:zchat/pages/auth/login.dart';
import 'package:zchat/pages/auth/register.dart';
import 'package:zchat/pages/chat/message.dart';
import 'package:zchat/pages/chat/video_call.dart';
import 'package:zchat/pages/chat/voice_call.dart';
import 'package:zchat/pages/contact/add_contact.dart';
import 'package:zchat/pages/contact/add_friend.dart';
import 'package:zchat/pages/contact/blacklist.dart';
import 'package:zchat/pages/contact/chat_history.dart';
import 'package:zchat/pages/contact/chat_info.dart';
import 'package:zchat/pages/contact/contact_select.dart';
import 'package:zchat/pages/contact/create_group.dart';
import 'package:zchat/pages/contact/friend/friend_authority.dart';
import 'package:zchat/pages/contact/friend/friend_remark.dart';
import 'package:zchat/pages/contact/friend_setting.dart';
import 'package:zchat/pages/contact/group/group_name.dart';
import 'package:zchat/pages/contact/group/group_nickname.dart';
import 'package:zchat/pages/contact/group/group_notice.dart';
import 'package:zchat/pages/contact/group/group_qrcode.dart';
import 'package:zchat/pages/contact/group/group_remark.dart';
import 'package:zchat/pages/contact/group_chat.dart';
import 'package:zchat/pages/contact/group_file.dart';
import 'package:zchat/pages/contact/group_setting.dart';
import 'package:zchat/pages/contact/new_friend.dart';
import 'package:zchat/pages/contact/search_contact.dart';
import 'package:zchat/pages/contact/contact_info.dart';
import 'package:zchat/pages/contact/moments_user.dart';
import 'package:zchat/pages/contact/verify_apply.dart';
import 'package:zchat/pages/discover/moments.dart';
import 'package:zchat/pages/discover/moments/publish.dart';
import 'package:zchat/pages/discover/scan.dart';
import 'package:zchat/pages/main/main.dart';
import 'package:zchat/common/constants.dart';
import 'package:zchat/theme/app_theme.dart';
import 'package:zchat/widgets/adaptive_content.dart';
import 'package:zchat/widgets/offline_banner.dart';
import 'package:zchat/pages/my/gender.dart';
import 'package:zchat/pages/my/favorite.dart';
import 'package:zchat/pages/my/help_feedback.dart';
import 'package:zchat/pages/my/my.dart';
import 'package:zchat/pages/my/my_qrcode.dart';
import 'package:zchat/pages/my/person_desc.dart';

// 路由配置
final Map<String, WidgetBuilder> routes = {
  RoutePath.main: (ctx) => MainPage(),
  RoutePath.login: (ctx) => LoginPage(),
  RoutePath.register: (ctx) => RegisterPage(),
  RoutePath.newFriend: (ctx) => NewFriendPage(),
  RoutePath.groupChat: (ctx) => GroupChatPage(),
  RoutePath.contactInfo: (ctx) => ContactInfoPage(),
  RoutePath.moments: (ctx) => MomentsPage(),
  RoutePath.scan: (ctx) => ScanPage(),
  RoutePath.addFriend: (ctx) => AddFriendPage(),
  RoutePath.createGroup: (ctx) => CreateGroupPage(),
  RoutePath.searchContact: (ctx) => SearchContactPage(),
  RoutePath.myQRCode: (ctx) => MyQrcodePage(),
  RoutePath.my: (ctx) => MyPage(),
  RoutePath.gender: (ctx) => GenderPage(),
  RoutePath.personDesc: (ctx) => PersonDescPage(),
  RoutePath.helpFeedback: (ctx) => const HelpFeedbackPage(),
  RoutePath.blacklist: (ctx) => const BlacklistPage(),
  RoutePath.favorite: (ctx) => const FavoritePage(),
  RoutePath.friendSetting: (ctx) => FriendSettingPage(),
  RoutePath.chatInfo: (ctx) => ChatInfoPage(),
  RoutePath.addContact: (ctx) => AddContactPage(),
  RoutePath.verifyApply: (ctx) => VerifyApplyPage(),
  RoutePath.chatMessage: (ctx) => ChatMessagePage(),
  RoutePath.groupSetting: (ctx) => GroupSettingPage(),
  RoutePath.groupFile: (ctx) => const GroupFilePage(),
  RoutePath.videoCall: (ctx) => VideoCallPage(),
  RoutePath.voiceCall: (ctx) => VoiceCallPage(),
  RoutePath.contactSelect: (ctx) => ContactSelectPage(),
  RoutePath.groupName: (ctx) => GroupNamePage(),
  RoutePath.groupNotice: (ctx) => GroupNoticePage(),
  RoutePath.groupQrcode: (ctx) => GroupQrcodePage(),
  RoutePath.groupRemark: (ctx) => GroupRemarkPage(),
  RoutePath.friendRemark: (ctx) => FriendRemarkPage(),
  RoutePath.friendAuthority: (ctx) => FriendAuthorityPage(),
  RoutePath.groupNickname: (ctx) => GroupNicknamePage(),
  RoutePath.momentsUser: (ctx) => MomentsUserPage(),
  RoutePath.momentsPublish: (ctx) => MomentsPublishPage(),
  RoutePath.chatHistory: (ctx) => ChatHistoryPage()
};
// 需要slideUp动画的页面
const needSlideUp = [RoutePath.contactSelect, RoutePath.momentsPublish];
// 全屏媒体页不做内容限宽；聊天页/朋友圈页内部已自带 AdaptiveContent
const _fullBleedRoutes = {
  RoutePath.main,
  RoutePath.chatMessage,
  RoutePath.moments,
  RoutePath.momentsUser,
  RoutePath.videoCall,
  RoutePath.voiceCall,
  RoutePath.scan,
};

WidgetBuilder _adaptiveBuilder(WidgetBuilder builder) {
  return (context) => ColoredBox(
        color: Theme.of(context).scaffoldBackgroundColor,
        child: AdaptiveContent(child: Builder(builder: builder)),
      );
}

// 全局Context
final GlobalKey<NavigatorState> globalNavigatorKey = GlobalKey();
// 全局 SnackBar 宿主（ToastUtils 通过它显示 Material SnackBar）
final GlobalKey<ScaffoldMessengerState> globalScaffoldMessengerKey =
    GlobalKey<ScaffoldMessengerState>();
// 观察者实例
final RouteObserver<PageRoute> routeObserver = RouteObserver<PageRoute>();

// 根组件
Widget getRootWidget() => const _AdaptiveApp();

// 让 ScreenUtil 以当前窗口逻辑尺寸作为设计尺寸：缩放恒为 1，
// 横屏/平板/分屏/折叠屏只改变可用空间，不会按 360×640 设计稿分别放大/压扁。
class _AdaptiveApp extends StatefulWidget {
  const _AdaptiveApp();

  @override
  State<_AdaptiveApp> createState() => _AdaptiveAppState();
}

class _AdaptiveAppState extends State<_AdaptiveApp>
    with WidgetsBindingObserver {
  Size _designSize = const Size(360, 640);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _designSize = _currentWindowSize();
  }

  Size _currentWindowSize() {
    final view = WidgetsBinding.instance.platformDispatcher.views.first;
    final size = view.physicalSize / view.devicePixelRatio;
    return (size.width <= 0 || size.height <= 0)
        ? const Size(360, 640)
        : size;
  }

  @override
  void didChangeMetrics() {
    final size = _currentWindowSize();
    if (size != _designSize && mounted) {
      setState(() => _designSize = size);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ScreenUtilInit(
      designSize: _designSize,
      builder: (context, child) {
        return MaterialApp(
        // 隐藏调试时右上角显示的debug banner
        debugShowCheckedModeBanner: false,
        navigatorObservers: [routeObserver],
        title: 'zchat',
        // 主题 token 统一在 lib/theme/app_theme.dart（见 DESIGN.md）
        theme: buildLightTheme(),
        darkTheme: buildDarkTheme(),
        themeMode: ThemeMode.system,
        navigatorKey: globalNavigatorKey,
        scaffoldMessengerKey: globalScaffoldMessengerKey,
        // 全局离线横幅；系统开启“移除动画”时关闭 Hero 共享元素动画
        builder: (context, child) => HeroMode(
          enabled: !MediaQuery.disableAnimationsOf(context),
          child: OfflineBannerShell(
            onHelpTap: () {
              globalNavigatorKey.currentState?.pushNamed(RoutePath.helpFeedback);
            },
            child: child ?? const SizedBox.shrink(),
          ),
        ),
        initialRoute: RoutePath.main,
        onGenerateRoute: (settings) {
          // 根据路由名获取对应的 WidgetBuilder
          final builder = routes[settings.name];
          if (builder == null) {
            return null;
          }
          final pageBuilder = _fullBleedRoutes.contains(settings.name)
              ? builder
              : _adaptiveBuilder(builder);
          // 判断哪些页面需要slideUp动画
          if (needSlideUp.contains(settings.name)) {
            return RouteUtils.slideUp(pageBuilder, settings: settings);
          }
          return MaterialPageRoute(builder: pageBuilder, settings: settings);
        },
        // 语言设置
        locale: Locale('zh'),
        localizationsDelegates: [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        // 支持的语言
        supportedLocales: [
          //此处设置
          Locale('zh', 'CH'),
          Locale('en', 'US'),
        ],
        );
      },
    );
  }
}
