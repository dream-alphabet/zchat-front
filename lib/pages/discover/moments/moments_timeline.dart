import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart' hide MultipartFile;
import 'package:image_picker/image_picker.dart';
import 'package:photo_view/photo_view.dart';
import 'package:zchat/api/moments.dart';
import 'package:zchat/common/constants.dart';
import 'package:zchat/common/request_seq.dart';
import 'package:zchat/common/toast.dart';
import 'package:zchat/model/moments.dart';
import 'package:zchat/stores/message.dart';
import 'package:zchat/stores/token.dart';
import 'package:zchat/stores/user.dart';
import 'package:zchat/widgets/contact_avatar.dart';
import 'package:zchat/widgets/modal.dart';
import 'package:zchat/widgets/moments_background.dart';
import 'package:zchat/widgets/moments_post_card.dart';
import 'package:zchat/widgets/page_header.dart';
import 'package:zchat/theme/app_theme.dart';

// 朋友圈时间线共用页面：首页动态流和指定用户的朋友圈共用一套刷新/分页/背景逻辑
class MomentsTimelinePage extends StatefulWidget {
  // 目标用户id
  final String userId;
  // 目标用户昵称
  final String nickname;
  // 是否是朋友圈首页（首页有发布入口、我的动态入口和未读清零）
  final bool isMain;

  const MomentsTimelinePage({
    super.key,
    required this.userId,
    required this.nickname,
    this.isMain = false,
  });

  @override
  State<MomentsTimelinePage> createState() => _MomentsTimelinePageState();
}

class _MomentsTimelinePageState extends State<MomentsTimelinePage> {
  // 用户store
  final _userController = Get.find<UserController>();

  // 滚动控制器
  final _scrollController = ScrollController();

  // 顶部是否可见
  bool _isTopVisible = true;

  // 顶部区域高度
  final _topHeight = 300.w;

  // 动态列表
  final List<MomentsPostItem> _posts = [];

  // 是否已上传过朋友圈背景
  bool _hasBackground = false;

  // 是否正在刷新
  bool _isRefreshing = false;
  // 是否正在加载更多
  bool _isLoadingMore = false;
  // 是否还有更多
  bool _hasMore = true;
  // 当前页码
  int _page = 1;
  // 请求序号：刷新时递增，丢弃刷新前发起的旧响应
  final _requestSeq = RequestSeq();

  // 背景版本号全局 notifier（跨页面/离线重连保持版本递增）
  ValueNotifier<int> get _bgVersionNotifier =>
      MomentsBackgroundVersion.getNotifier(_targetUserId);

  // 顶部状态栏和header的图标颜色
  Color get _topIconColor =>
      _isTopVisible ? Colors.white : AppPalette.of(context).textPrimary;

  // 顶部状态栏背景颜色
  Color get _topColor => _isTopVisible
      ? const Color.fromRGBO(87, 87, 87, 1)
      : AppPalette.of(context).surface;

  // 查看的是否是自己
  bool get _isSelf => widget.userId == _userController.userInfo.value?.userId;

  // 是否允许修改背景（首页或自己的朋友圈）
  bool get _canEditBackground => widget.isMain || _isSelf;

  String get _targetUserId =>
      widget.userId.isEmpty ? (_userController.userInfo.value?.userId ?? '-1') : widget.userId;

  @override
  void initState() {
    super.initState();
    if (widget.isMain) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (Get.isRegistered<MessageController>()) {
          Get.find<MessageController>().clearUnreadCount(UnreadType.share);
        }
      });
    }
    _scrollController.addListener(_onScroll);
    _loadData();
  }

  @override
  void didUpdateWidget(covariant MomentsTimelinePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 用户信息晚于页面加载完成时，目标用户从空/-1 变为真实用户，需要重置并重新加载
    if (oldWidget.userId != widget.userId) {
      _requestSeq.invalidate();
      _isRefreshing = false;
      _isLoadingMore = false;
      _page = 1;
      _hasMore = true;
      _posts.clear();
      _loadData();
    }
  }

  // 加载数据（刷新）
  Future<void> _loadData() async {
    if (_isRefreshing) return;
    final seq = _requestSeq.next();
    setState(() {
      _isRefreshing = true;
      _isLoadingMore = false;
    });
    try {
      final res = widget.isMain
          ? await getTimelineApi(page: 1)
          : await getUserTimelineApi(userId: _targetUserId, page: 1);
      if (!mounted || !_requestSeq.isCurrent(seq)) return;
      setState(() {
        _posts.clear();
        _posts.addAll(List<MomentsPostItem>.from(res.list));
        _page = 1;
        _hasMore = _page < res.pages;
      });
    } catch (_) {
      // request.dart handles toast
    } finally {
      if (mounted && _requestSeq.isCurrent(seq)) {
        setState(() => _isRefreshing = false);
      }
    }
  }

  // 加载更多
  Future<void> _loadMore() async {
    if (_isLoadingMore || !_hasMore || _isRefreshing) return;
    final seq = _requestSeq.current;
    setState(() => _isLoadingMore = true);
    try {
      final res = widget.isMain
          ? await getTimelineApi(page: _page + 1)
          : await getUserTimelineApi(userId: _targetUserId, page: _page + 1);
      if (!mounted || !_requestSeq.isCurrent(seq)) return;
      setState(() {
        _posts.addAll(List<MomentsPostItem>.from(res.list));
        _page++;
        _hasMore = _page < res.pages;
      });
    } catch (_) {
      // request.dart handles toast
    } finally {
      if (mounted && _requestSeq.isCurrent(seq)) {
        setState(() => _isLoadingMore = false);
      }
    }
  }

  // 滚动事件：监听触底 + 顶部可见性
  void _onScroll() {
    final bool visible = _scrollController.offset < _topHeight;
    if (visible != _isTopVisible) {
      setState(() {
        _isTopVisible = visible;
      });
    }
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 100.w) {
      _loadMore();
    }
  }

  // 构建顶部区域
  Widget _buildTop() {
    return Stack(
      clipBehavior: .none,
      children: [
        GestureDetector(
          onTap: _hasBackground
              ? _previewBackground
              : (_canEditBackground ? _showBackgroundSheet : null),
          onLongPress: _canEditBackground ? _showBackgroundSheet : null,
          child: SizedBox(
            width: double.infinity,
            height: _topHeight,
            child: ValueListenableBuilder<int>(
              valueListenable: _bgVersionNotifier,
              builder: (context, version, _) => MomentsBackground(
                userId: _targetUserId,
                hintText: _canEditBackground ? '轻触更换背景' : null,
                version: version,
                heroTag: 'moments_bg_$_targetUserId',
                onStateChanged: (has) {
                  if (has != _hasBackground) {
                    setState(() => _hasBackground = has);
                  }
                },
              ),
            ),
          ),
        ),
        Positioned(
          right: 10.w + 60.w + 8.w,
          bottom: 8.h,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: 160.w),
            child: Text(
              widget.nickname,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 18.sp,
                color: Colors.white,
                fontWeight: FontWeight.w600,
                shadows: const [
                  Shadow(
                    color: Colors.black54,
                    offset: Offset(0, 1),
                    blurRadius: 4,
                  ),
                ],
              ),
            ),
          ),
        ),
        Positioned(
          right: 10.w,
          bottom: -20.h,
          child: ContactAvatar(
            contactId: _targetUserId,
            size: 60,
            shape: .rectangle,
          ),
        ),
      ],
    );
  }

  // 预览背景图片
  void _previewBackground() {
    final userId = _targetUserId;
    final version = MomentsBackgroundVersion.getNotifier(userId).value;
    Navigator.push(
      context,
      PageRouteBuilder(
        pageBuilder: (context, animation, secondaryAnimation) => Scaffold(
          backgroundColor: Colors.black,
          body: GestureDetector(
            onTap: () => Navigator.pop(context),
            child: Center(
              child: PhotoView(
                imageProvider: NetworkImage(
                  '${GlobalConstants.momentsBackgroundUrl}/$userId.jpg?v=$version',
                  headers: tokenManager.authHeaders,
                ),
                minScale: PhotoViewComputedScale.contained,
                maxScale: PhotoViewComputedScale.covered * 2,
                heroAttributes: PhotoViewHeroAttributes(
                  tag: 'moments_bg_$userId',
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // 修改朋友圈背景
  Future<void> _updateBackground(ImageSource source) async {
    final XFile? image;
    try {
      image = await ImagePicker().pickImage(source: source);
    } catch (_) {
      ToastUtils.showGlobalToast(msg: '选择图片失败');
      return;
    }
    if (image == null || !mounted) return;
    try {
      final fileSize = await image.length();
      if (fileSize > GlobalConstants.avatarMaxSize) {
        ToastUtils.showGlobalToast(
          msg: '背景图片不能大于${GlobalConstants.avatarMaxMB}MB',
        );
        return;
      }
      final file = await MultipartFile.fromFile(image.path);
      await updateMomentsBackgroundApi(file);
      if (!mounted) return;
      MomentsBackgroundVersion.refresh(_targetUserId);
    } catch (_) {
      // request.dart 已弹提示
    }
  }

  // 显示修改背景sheet
  void _showBackgroundSheet() {
    showImageSourceSheet(context, _updateBackground);
  }

  // 构建页面头部
  Widget _buildPageHeader() {
    return PageHeader(
      title: _isTopVisible ? '' : (widget.isMain ? '朋友圈' : widget.nickname),
      showLeftBackIcon: true,
      showRightIcon: widget.isMain,
      backgroundColor: _isTopVisible ? Colors.transparent : _topColor,
      showBorder: false,
      iconColor: _topIconColor,
      rightIconList: widget.isMain
          ? [
              GestureDetector(
                onTap: () async {
                  await Navigator.pushNamed(context, RoutePath.momentsPublish);
                  if (mounted) _loadData();
                },
                child: Icon(
                  Icons.camera_alt_outlined,
                  size: 22.sp,
                  color: _topIconColor,
                ),
              ),
            ]
          : const [],
    );
  }

  // 回到顶部按钮
  Widget _buildBackTopButton() {
    return GestureDetector(
      onTap: () {
        _scrollController.animateTo(
          0,
          duration: Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      },
      child: Container(
        width: 40.w,
        height: 40.w,
        decoration: BoxDecoration(
          shape: .circle,
          color: Colors.black.withValues(alpha: 0.4),
        ),
        alignment: .center,
        child: Icon(
          Icons.keyboard_double_arrow_up,
          color: Colors.white,
          size: 22.w,
        ),
      ),
    );
  }

  // 构建悬浮按钮（回到顶部 + 首页的我的动态）
  Widget _buildFloatButtons() {
    if (!widget.isMain && _isTopVisible) {
      return const SizedBox.shrink();
    }
    return Positioned(
      right: 15.w,
      bottom: widget.isMain ? 40.w : 80.w,
      child: Column(
        spacing: 12.w,
        children: [
          if (!_isTopVisible) _buildBackTopButton(),
          if (widget.isMain)
            Semantics(
              button: true,
              label: '我的朋友圈',
              child: GestureDetector(
                onTap: () {
                  Navigator.pushNamed(
                    context,
                    RoutePath.momentsUser,
                    arguments: {
                      'userId': _userController.userInfo.value?.userId ?? '',
                      'nickname': _userController.userInfo.value?.nickname ?? '',
                    },
                  );
                },
                child: Container(
                  width: 44.w,
                  height: 44.w,
                  decoration: BoxDecoration(
                    shape: .circle,
                    color: Colors.black.withValues(alpha: 0.4),
                  ),
                  alignment: .center,
                  child: Icon(
                    Icons.person_outline,
                    color: Colors.white,
                    size: 22.w,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  // 构建底部加载指示器
  Widget _buildLoadMoreIndicator() {
    if (_posts.isEmpty) return const SizedBox.shrink();
    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(vertical: 20.w),
      alignment: .center,
      child: _hasMore
          ? SizedBox(
              width: 18.w,
              height: 18.w,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppPalette.of(context).textHint,
              ),
            )
          : Text(
              '没有更多了',
              style: TextStyle(
                fontSize: 12.sp,
                color: AppPalette.of(context).textHint,
              ),
            ),
    );
  }

  // 构建空状态（内嵌在 ListView 中，避免阻挡下拉刷新）
  Widget _buildEmptyContent() {
    final emptyText = widget.isMain
        ? '还没有动态'
        : (_isSelf ? '你还没有发布过动态' : 'TA还没有发布过动态');
    return Container(
      width: double.infinity,
      padding: EdgeInsets.only(top: 50.h),
      child: Column(
        spacing: 12.h,
        children: [
          Icon(Icons.photo_camera, size: 60.w, color: AppPalette.of(context).textSecondary),
          Text(
            emptyText,
            style: TextStyle(fontSize: 14.sp, color: AppPalette.of(context).textSecondary),
          ),
          if (widget.isMain)
            PrimaryButton(
              text: '发布第一条动态',
              width: 160.w,
              height: 44,
              onPressed: () {
                Navigator.pushNamed(context, RoutePath.momentsPublish).then((_) {
                  if (mounted) _loadData();
                });
              },
            ),
        ],
      ),
    );
  }

  // 主要内容
  Widget _buildMain() {
    return RefreshIndicator(
      onRefresh: _loadData,
      color: AppColors.primary,
      child: ListView.builder(
        controller: _scrollController,
        physics: AlwaysScrollableScrollPhysics(),
        itemCount: _posts.length + 2,
        itemBuilder: (ctx, index) {
          if (index == 0) {
            return _buildTop();
          }
          final postIndex = index - 1;
          if (postIndex < _posts.length) {
            return RepaintBoundary(
              // 按帖子 id 绑定 State，刷新后不会把上一条帖子的评论分页状态带到新帖子上
              key: ValueKey(_posts[postIndex].postId),
              child: MomentsPostCard(post: _posts[postIndex]),
            );
          }
          // 首次加载中显示转圈，而不是直接显示"还没有动态"
          if (_posts.isEmpty && _isRefreshing) {
            return Padding(
              padding: EdgeInsets.symmetric(vertical: 40.h),
              child: const Center(child: CircularProgressIndicator()),
            );
          }
          return Column(
            children: [
              _buildLoadMoreIndicator(),
              if (_posts.isEmpty) _buildEmptyContent(),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return Scaffold(
      backgroundColor: palette.surface,
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: palette.overlay.copyWith(
          statusBarColor: _topColor,
          statusBarBrightness: _isTopVisible
              ? Brightness.dark
              : palette.brightness,
          statusBarIconBrightness: _isTopVisible
              ? Brightness.light
              : (palette.isDark ? Brightness.light : Brightness.dark),
        ),
        child: SafeArea(
          child: Stack(
            children: [_buildMain(), _buildPageHeader(), _buildFloatButtons()],
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }
}
