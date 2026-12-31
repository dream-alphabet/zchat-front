import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import 'package:zchat/common/toast.dart';
import 'package:zchat/common/constants.dart';
import 'package:zchat/common/websocket.dart';
import 'package:zchat/pages/chat/chat.dart';
import 'package:zchat/pages/contact/contact.dart';
import 'package:zchat/pages/discover/discover.dart';
import 'package:zchat/pages/my/my.dart';
import 'package:zchat/stores/contact.dart';
import 'package:zchat/stores/message.dart';
import 'package:zchat/stores/session.dart';
import 'package:zchat/stores/token.dart';
import 'package:zchat/stores/user.dart';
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
      icon: 'lib/assets/icon/chat.png',
      activeIcon: 'lib/assets/icon/chat_active.png',
      text: '聊天',
    ),
    _Tab(
      icon: 'lib/assets/icon/contact.png',
      activeIcon: 'lib/assets/icon/contact_active.png',
      text: '通讯录',
    ),
    _Tab(
      icon: 'lib/assets/icon/discover.png',
      activeIcon: 'lib/assets/icon/discover_active.png',
      text: '发现',
    ),
    _Tab(
      icon: 'lib/assets/icon/me.png',
      activeIcon: 'lib/assets/icon/me_active.png',
      text: '我的',
    ),
  ];
  // 当前激活的tab栏索引（0 聊天 / 1 通讯录 / 2 发现 / 3 我的）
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
    } else if (tab == '发现') {
      return _messageStore.discoverUnreadTotal.value;
    }
    return 0;
  }

  // 构建底部导航栏项目
  // 图标 PNG 的笔画是固定的黑/灰，用 ColorFiltered 按选中态重着色：
  // 选中 = 主色蓝，未选 = 次要灰；深浅色模式都成立
  Widget _tabIcon(String asset, {required bool active}) {
    return ColorFiltered(
      colorFilter: ColorFilter.mode(
        active ? AppColors.primary : AppPalette.of(context).textSecondary,
        BlendMode.srcIn,
      ),
      child: Image.asset(asset, width: 22.w, height: 22.w),
    );
  }

  List<BottomNavigationBarItem> _buildTabItems() {
    return List.generate(_tabs.length, (index) {
      int unreadCount = _getUnreadCount(index);
      return BottomNavigationBarItem(
        icon: UnreadCountBadge(
          count: unreadCount,
          child: _tabIcon(_tabs[index].icon, active: false),
        ),
        activeIcon: UnreadCountBadge(
          count: unreadCount,
          child: _tabIcon(_tabs[index].activeIcon, active: true),
        ),
        label: _tabs[index].text,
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
    // 初始化token管理器
    await tokenManager.init();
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
    return Scaffold(
      backgroundColor: palette.pageBg,
      // 顶部状态栏透明跟随页面，底部导航栏跟随 chrome
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: palette.overlay,
        child: SafeArea(
          bottom: false,
          // 只通过底部 tab 切换页面，不再支持左右滑动切页
          child: IndexedStack(
            index: _currentTabIndex,
            children: [
              ChatPage(),
              ContactPage(),
              DiscoverPage(),
              MyPage(),
            ],
          ),
        ),
      ),
      // 底部导航栏（四个 tab 常驻）
      bottomNavigationBar: Container(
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
              onTap: (index) {
                // 更新index
                setState(() {
                  _currentTabIndex = index;
                });
              },
              currentIndex: _currentTabIndex,
              items: _buildTabItems(),
              selectedItemColor: AppColors.primary,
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
  final String icon; // 正常显示的图标
  final String activeIcon; // 激活时的图标
  final String text; // tab标题

  const _Tab({
    required this.icon,
    required this.activeIcon,
    required this.text,
  });
}
