import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import 'package:zchat/common/app_bootstrap.dart';
import 'package:zchat/common/toast.dart';
import 'package:zchat/common/constants.dart';
import 'package:zchat/common/websocket.dart';
import 'package:zchat/pages/chat/chat.dart';
import 'package:zchat/pages/contact/contact.dart';
import 'package:zchat/pages/my/my.dart';
import 'package:zchat/stores/contact.dart';
import 'package:zchat/stores/message.dart';
import 'package:zchat/stores/session.dart';
import 'package:zchat/stores/token.dart';
import 'package:zchat/stores/user.dart';
import 'package:zchat/widgets/adaptive_content.dart';
import 'package:zchat/widgets/badge.dart';
import 'package:zchat/theme/app_theme.dart';

// 主页
class MainPage extends StatefulWidget {
  const MainPage({super.key});

  @override
  State<MainPage> createState() => _MainPageState();
}

class _MainPageState extends State<MainPage> {
  // 底部tab栏
  final List<_Tab> _tabs = [
    _Tab(
      icon: Icons.chat_bubble_outline_rounded,
      activeIcon: Icons.chat_bubble_rounded,
      text: '聊天',
    ),
    _Tab(
      icon: Icons.contacts_outlined,
      activeIcon: Icons.contacts_rounded,
      text: '通讯录',
    ),
    _Tab(
      icon: Icons.person_outline_rounded,
      activeIcon: Icons.person_rounded,
      text: '我的',
    ),
  ];
  // 当前激活的tab栏索引（0 聊天 / 1 通讯录 / 2 我的）
  int _currentTabIndex = 0;
  // 消息store（依赖会话 store，需在 initState 中按顺序注册）
  late final MessageController _messageStore;

  // 获取徽标数量(未读消息数)
  int _getUnreadCount(int index) {
    final tab = _tabs[index].text;
    if (tab == '聊天') {
      return _messageStore.chatUnreadTotal.value;
    } else if (tab == '通讯录') {
      return _messageStore.contactUnreadTotal.value;
    }
    return 0;
  }

  void _selectTab(int index) {
    setState(() => _currentTabIndex = index);
  }

  // 构建底部导航栏项目（Material Icons，跟随主题选中/未选色）
  List<BottomNavigationBarItem> _buildTabItems() {
    return List.generate(_tabs.length, (index) {
      int unreadCount = _getUnreadCount(index);
      return BottomNavigationBarItem(
        icon: UnreadCountBadge(
          count: unreadCount,
          child: Icon(_tabs[index].icon, size: 24.w),
        ),
        activeIcon: UnreadCountBadge(
          count: unreadCount,
          child: Icon(_tabs[index].activeIcon, size: 24.w),
        ),
        label: _tabs[index].text,
      );
    });
  }

  // 宽屏（平板/横屏/分屏）使用左侧 NavigationRail 代替手机底部导航
  List<NavigationRailDestination> _buildRailDestinations() {
    return List.generate(_tabs.length, (index) {
      final unreadCount = _getUnreadCount(index);
      return NavigationRailDestination(
        icon: UnreadCountBadge(
          count: unreadCount,
          child: Icon(_tabs[index].icon),
        ),
        selectedIcon: UnreadCountBadge(
          count: unreadCount,
          child: Icon(_tabs[index].activeIcon),
        ),
        label: Text(_tabs[index].text),
      );
    });
  }

  @override
  void initState() {
    super.initState();
    // 注册全局 store，MessageController 依赖 ChatSessionStore 需最后注册
    Get.put(UserController());
    Get.put(UserContactController());
    Get.put(ChatSessionStore());
    _messageStore = Get.put(MessageController());
    // 初始化toast
    ToastUtils.init();
    _initUser();
  }

  // 初始化用户信息
  Future<void> _initUser() async {
    // 等待首帧后的证书/存储/token 初始化完成，再开始拉取数据与连接 WebSocket
    await appReady.future;
    if (!mounted) return;
    final token = tokenManager.getToken();
    // 如果token为空，跳转到登录页面
    if (token.isEmpty) {
      // 关闭所有页面并跳转到登录页面
      Navigator.pushNamedAndRemoveUntil(
        context,
        RoutePath.login,
        (route) => false,
      );
      return;
    }
    // 拉取用户信息/联系人/群/会话（与 WS 连接成功后的同步共用同一实现）
    syncAppData();
    initWebSocket();
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final isWide = MediaQuery.sizeOf(context).width >= 600;
    return Scaffold(
      backgroundColor: palette.pageBg,
      // 顶部状态栏透明跟随页面，底部导航栏跟随 chrome
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: palette.overlay,
        child: SafeArea(
          bottom: isWide,
          child: Row(
            children: [
              if (isWide)
                NavigationRail(
                  selectedIndex: _currentTabIndex,
                  onDestinationSelected: _selectTab,
                  backgroundColor: palette.chrome,
                  labelType: NavigationRailLabelType.all,
                  selectedIconTheme: IconThemeData(
                    color: palette.link,
                    size: 24.w,
                  ),
                  unselectedIconTheme: IconThemeData(
                    color: palette.textSecondary,
                    size: 24.w,
                  ),
                  selectedLabelTextStyle: Theme.of(context).textTheme.labelMedium!.copyWith(
                    color: palette.link,
                    fontWeight: FontWeight.w600,
                  ),
                  unselectedLabelTextStyle: Theme.of(context).textTheme.labelMedium!.copyWith(
                    color: palette.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                  destinations: _buildRailDestinations(),
                ),
              Expanded(
                child: AdaptiveContent(
                  // 只通过 tab/rail 切换页面，不再支持左右滑动切页
                  child: IndexedStack(
                    index: _currentTabIndex,
                    children: [
                      ChatPage(),
                      ContactPage(),
                      MyPage(),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      // 手机（<600dp）底部导航栏；宽屏由上方 NavigationRail 承担
      bottomNavigationBar: isWide ? null : Container(
        decoration: BoxDecoration(
          color: palette.chrome,
          border: Border(
            top: BorderSide(color: palette.divider, width: 1.w),
          ),
        ),
        child: Theme(
          // 禁用涟漪效果
          data: Theme.of(context).copyWith(
            splashColor: Colors.transparent,
            highlightColor: Colors.transparent,
            splashFactory: NoSplash.splashFactory,
          ),
          child: Obx(
            () => BottomNavigationBar(
              enableFeedback: true,
              type: BottomNavigationBarType.fixed,
              elevation: 0,
              onTap: _selectTab,
              currentIndex: _currentTabIndex,
              items: _buildTabItems(),
              selectedItemColor: palette.link,
              unselectedItemColor: palette.textSecondary,
              selectedFontSize: 11.sp,
              unselectedFontSize: 11.sp,
              selectedLabelStyle: const TextStyle(fontWeight: FontWeight.w600),
              unselectedLabelStyle: const TextStyle(
                fontWeight: FontWeight.w500,
              ),
              backgroundColor: palette.chrome,
            ),
          ),
        ),
      ),
    );
  }

}

// tab数据类
class _Tab {
  final IconData icon; // 正常显示的图标
  final IconData activeIcon; // 激活时的图标
  final String text; // tab标题

  const _Tab({
    required this.icon,
    required this.activeIcon,
    required this.text,
  });
}
