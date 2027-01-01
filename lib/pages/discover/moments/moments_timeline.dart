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
import 'package:zchat/stores/token.dart';
import 'package:zchat/stores/user.dart';
import 'package:zchat/widgets/chat_blank.dart';
import 'package:zchat/widgets/adaptive_content.dart';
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
  // 首次加载失败 / 加载更多失败（用于错误态与重试，不再伪装成空或一直转圈）
  bool _loadFailed = false;
  bool _loadMoreFailed = false;

  // 是否已上传过朋友圈背景
  bool _hasBackground = false;
  // 是否正在上传朋友圈背景
  bool _isUpdatingBackground = false;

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
      _isTopVisible ? AppColors.onMedia : AppPalette.of(context).textPrimary;

  // 顶部状态栏背景颜色
  Color get _topColor => _isTopVisible
      ? AppColors.mediaPlaceholder
      : AppPalette.of(context).surface;

  // 查看的是否是自己
  bool get _isSelf => widget.userId == _userController.userInfo.value?.userId;

  // 是否允许修改背景（首页或自己的朋友圈）
  bool get _canEditBackground => widget.isMain || _isSelf;

  String get _targetUserId => widget.userId.isEmpty
      ? (_userController.userInfo.value?.userId ?? '-1')
      : widget.userId;

  @override
  void initState() {
    super.initState();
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
      _loadMoreFailed = false;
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
      _loadFailed = false;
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
        _hasMore = res.hasMore ?? (_page < res.pages);
        _loadFailed = false;
        _loadMoreFailed = false;
      });
    } catch (_) {
      // request.dart handles toast
      if (mounted && _requestSeq.isCurrent(seq)) {
        setState(() => _loadFailed = true);
      }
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
    setState(() {
      _isLoadingMore = true;
      _loadMoreFailed = false;
    });
    try {
      final res = widget.isMain
          ? await getTimelineApi(page: _page + 1)
          : await getUserTimelineApi(userId: _targetUserId, page: _page + 1);
      if (!mounted || !_requestSeq.isCurrent(seq)) return;
      setState(() {
        // 刷新期间有新动态时 offset 分页会整体下移，追加时按 postId 去重
        final existingIds = _posts.map((post) => post.postId).toSet();
        _posts.addAll(
          List<MomentsPostItem>.from(
            res.list,
          ).where((post) => !existingIds.contains(post.postId)),
        );
        _page++;
        _hasMore = res.hasMore ?? (_page < res.pages);
      });
    } catch (_) {
      // request.dart handles toast
      if (mounted && _requestSeq.isCurrent(seq)) {
        setState(() => _loadMoreFailed = true);
      }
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
    final topInset = MediaQuery.paddingOf(context).top;
    final VoidCallback? onCoverTap = _isUpdatingBackground
        ? null
        : (_hasBackground
              ? _previewBackground
              : (_canEditBackground ? _showBackgroundSheet : null));
    final VoidCallback? onCoverLongPress =
        _canEditBackground && !_isUpdatingBackground
        ? _showBackgroundSheet
        : null;
    return Stack(
      clipBehavior: .none,
      children: [
        Semantics(
          button: _hasBackground || _canEditBackground,
          label: _hasBackground
              ? (_canEditBackground ? '朋友圈背景，长按更换背景' : '朋友圈背景')
              : (_canEditBackground ? '更换朋友圈背景' : '朋友圈背景'),
          excludeSemantics: true,
          onTap: onCoverTap,
          onLongPress: onCoverLongPress,
          child: GestureDetector(
            onTap: onCoverTap,
            onLongPress: onCoverLongPress,
            child: SizedBox(
              width: double.infinity,
              // 封面延伸到状态栏下方；高度加上状态栏内边距，封面底部位置保持不变
              height: _topHeight + topInset,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ValueListenableBuilder<int>(
                    valueListenable: _bgVersionNotifier,
                    builder: (context, version, _) => MomentsBackground(
                      userId: _targetUserId,
                      // 提示只在还没有封面时出现，有封面后不再遮挡内容
                      hintText: _canEditBackground && !_hasBackground
                          ? '轻触更换背景'
                          : null,
                      version: version,
                      heroTag: 'moments_bg_$_targetUserId',
                      onStateChanged: (has) {
                        if (has != _hasBackground) {
                          setState(() => _hasBackground = has);
                        }
                      },
                    ),
                  ),
                  if (_isUpdatingBackground)
                    const ColoredBox(
                      color: AppColors.shadowSoft,
                      child: Center(
                        child: SizedBox(
                          width: 28,
                          height: 28,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: AppColors.onMedia,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        // 头像 + 昵称整体落在封面右下角：头像不再被下一条动态裁切，
        // 主朋友圈页点整块（含头像）进入「我的朋友圈」，不再只认昵称文字
        Positioned(right: 10.w, bottom: 8.h, child: _buildCoverIdentity()),
      ],
    );
  }

  // 封面右下角的头像 + 昵称
  Widget _buildCoverIdentity() {
    final identity = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ConstrainedBox(
          constraints: BoxConstraints(maxWidth: 160.w),
          child: _buildCoverNickname(),
        ),
        SizedBox(width: 8.w),
        ContactAvatar(contactId: _targetUserId, size: 60, shape: .rectangle),
      ],
    );
    if (!widget.isMain) return identity;
    return Semantics(
      button: true,
      label: '我的朋友圈',
      excludeSemantics: true,
      onTap: _openMyMoments,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _openMyMoments,
        child: identity,
      ),
    );
  }

  // 封面右下角昵称
  Widget _buildCoverNickname() {
    return Text(
      widget.nickname,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: Theme.of(context).textTheme.titleLarge!.copyWith(
        color: AppColors.onMedia,
        shadows: const [
          Shadow(
            color: AppColors.shadowStrong,
            offset: Offset(0, 1),
            blurRadius: 4,
          ),
        ],
      ),
    );
  }

  // 预览背景图片
  void _previewBackground() {
    final userId = _targetUserId;
    final version = MomentsBackgroundVersion.getNotifier(userId).value;
    Navigator.push(
      context,
      PageRouteBuilder(
        pageBuilder: (ctx, animation, secondaryAnimation) => Scaffold(
          backgroundColor: AppColors.mediaBlack,
          body: Stack(
            children: [
              Positioned.fill(
                child: GestureDetector(
                  onTap: () => Navigator.pop(ctx),
                  child: Center(
                    child: PhotoView(
                      imageProvider: NetworkImage(
                        '${GlobalConstants.momentsBackgroundUrl}/$userId.jpg?v=$version',
                        headers: tokenManager.authHeaders,
                      ),
                      errorBuilder: (_, _, _) => Center(
                        child: Text(
                          '图片加载失败，点击返回',
                          style: Theme.of(context).textTheme.bodySmall!
                              .copyWith(color: AppColors.onMedia),
                        ),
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
              // 已有封面后换背景的显式入口（原来只能靠长按）
              if (_canEditBackground)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: SafeArea(
                    child: Padding(
                      padding: EdgeInsets.all(20.w),
                      child: Center(
                        child: PrimaryButton(
                          text: '更换封面',
                          width: 160.w,
                          height: 48,
                          onPressed: () {
                            Navigator.pop(ctx);
                            _showBackgroundSheet();
                          },
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  // 修改朋友圈背景
  Future<void> _updateBackground(ImageSource source) async {
    if (_isUpdatingBackground) return;
    final XFile? image;
    try {
      image = await ImagePicker().pickImage(source: source);
    } catch (_) {
      ToastUtils.showGlobalToast(msg: '选择图片失败');
      return;
    }
    if (image == null || !mounted) return;
    setState(() => _isUpdatingBackground = true);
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
      ToastUtils.showGlobalToast(msg: '背景已更新');
    } catch (_) {
      // request.dart 已弹提示
    } finally {
      if (mounted) setState(() => _isUpdatingBackground = false);
    }
  }

  // 显示修改背景sheet
  void _showBackgroundSheet() {
    if (_isUpdatingBackground) return;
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
              Semantics(
                button: true,
                label: '发布动态',
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () async {
                    await Navigator.pushNamed(
                      context,
                      RoutePath.momentsPublish,
                    );
                    if (mounted) _loadData();
                  },
                  child: SizedBox(
                    width: 48.w,
                    height: 48.w,
                    child: Center(
                      child: Icon(
                        Icons.camera_alt_outlined,
                        size: 24.sp,
                        color: _topIconColor,
                      ),
                    ),
                  ),
                ),
              ),
            ]
          : const [],
    );
  }

  // 回到顶部按钮
  Widget _buildBackTopButton() {
    final palette = AppPalette.of(context);
    return Semantics(
      button: true,
      label: '回到顶部',
      child: GestureDetector(
        onTap: () {
          _scrollController.animateTo(
            0,
            duration: Duration(milliseconds: 300),
            curve: Curves.easeOut,
          );
        },
        child: Container(
          width: 48.w,
          height: 48.w,
          decoration: BoxDecoration(
            shape: .circle,
            color: palette.surface,
            border: Border.all(color: palette.divider, width: 1),
            boxShadow: const [
              BoxShadow(
                color: AppColors.shadowSoft,
                blurRadius: 6,
                offset: Offset(0, 2),
              ),
            ],
          ),
          alignment: .center,
          child: Icon(
            Icons.keyboard_double_arrow_up,
            color: palette.textPrimary,
            size: 22.w,
          ),
        ),
      ),
    );
  }

  // 构建悬浮按钮（回到顶部）
  Widget _buildFloatButtons() {
    if (_isTopVisible) {
      return const SizedBox.shrink();
    }
    return Positioned(
      right: 15.w,
      bottom:
          (widget.isMain ? 40.w : 80.w) + MediaQuery.paddingOf(context).bottom,
      child: _buildBackTopButton(),
    );
  }

  void _openMyMoments() {
    Navigator.pushNamed(
      context,
      RoutePath.momentsUser,
      arguments: {
        'userId': _userController.userInfo.value?.userId ?? '',
        'nickname': _userController.userInfo.value?.nickname ?? '',
      },
    );
  }

  // 构建底部加载指示器
  Widget _buildLoadMoreIndicator() {
    if (_posts.isEmpty) return const SizedBox.shrink();
    if (_isLoadingMore) {
      return Container(
        width: double.infinity,
        padding: EdgeInsets.symmetric(vertical: 20.w),
        alignment: .center,
        child: SizedBox(
          width: 18.w,
          height: 18.w,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: AppPalette.of(context).textHint,
          ),
        ),
      );
    }
    if (_loadMoreFailed) {
      return InkWell(
        onTap: () {
          _loadMore();
        },
        child: Container(
          width: double.infinity,
          padding: EdgeInsets.symmetric(vertical: 20.w),
          alignment: .center,
          child: Text(
            '加载失败，点击重试',
            style: Theme.of(
              context,
            ).textTheme.bodySmall!.copyWith(color: AppPalette.of(context).link),
          ),
        ),
      );
    }
    if (_hasMore) return SizedBox(height: 20.h);
    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(vertical: 20.w),
      alignment: .center,
      child: Text(
        '没有更多了',
        style: Theme.of(context).textTheme.labelMedium!.copyWith(
          color: AppPalette.of(context).textHint,
        ),
      ),
    );
  }

  // 首页没有动态且加载失败：给出可重试的错误态，而不是"还没有动态"
  Widget _buildLoadErrorContent() {
    return Padding(
      padding: EdgeInsets.only(top: 50.h),
      child: ChatBlank(
        msg: '网络不可用，无法加载动态\n请检查网络后重试',
        actionText: '重试',
        onAction: () {
          _loadData();
        },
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
          Icon(
            Icons.photo_camera,
            size: 60.w,
            color: AppPalette.of(context).textSecondary,
          ),
          Text(
            emptyText,
            style: Theme.of(context).textTheme.bodySmall!.copyWith(
              color: AppPalette.of(context).textSecondary,
            ),
          ),
          if (widget.isMain)
            PrimaryButton(
              text: '发布第一条动态',
              width: 160.w,
              height: 48,
              onPressed: () {
                Navigator.pushNamed(context, RoutePath.momentsPublish).then((
                  _,
                ) {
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
        // 给底部悬浮按钮留空间，避免遮挡最后一条动态和"没有更多了"
        padding: EdgeInsets.only(
          bottom: 96.h + MediaQuery.paddingOf(context).bottom,
        ),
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
          if (_posts.isEmpty && _loadFailed && !_isRefreshing) {
            return _buildLoadErrorContent();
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
    // 封面在顶部时状态栏透明+白字，封面延伸到状态栏下方；滚离封面后恢复主题状态栏
    final overlay = _isTopVisible
        ? palette.overlay.copyWith(
            statusBarColor: Colors.transparent,
            statusBarBrightness: Brightness.dark,
            statusBarIconBrightness: Brightness.light,
          )
        : palette.overlay;
    return Scaffold(
      backgroundColor: palette.surface,
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: overlay,
        child: AdaptiveContent(
          child: Stack(
            children: [
              _buildMain(),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: SafeArea(bottom: false, child: _buildPageHeader()),
              ),
              _buildFloatButtons(),
            ],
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
