import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import 'package:photo_view/photo_view.dart';
import 'package:photo_view/photo_view_gallery.dart';
import 'package:zchat/api/moments.dart';
import 'package:zchat/common/constants.dart';
import 'package:zchat/common/toast.dart';
import 'package:zchat/model/moments.dart';
import 'package:zchat/stores/contact.dart';
import 'package:zchat/stores/token.dart';
import 'package:zchat/stores/user.dart';
import 'package:zchat/pages/chat/widgets/video_preview.dart';
import 'package:zchat/widgets/app_menu.dart';
import 'package:zchat/widgets/contact_avatar.dart';
import 'package:zchat/widgets/dialog.dart';
import 'package:zchat/theme/app_theme.dart';

// 朋友圈动态卡片（首页和个人动态页共用）
class MomentsPostCard extends StatefulWidget {
  final MomentsPostItem post;

  const MomentsPostCard({super.key, required this.post});

  @override
  State<MomentsPostCard> createState() => _MomentsPostCardState();
}

class _MomentsPostCardState extends State<MomentsPostCard> {
  // 用户store
  final _userController = Get.find<UserController>();
  // 联系人store
  final _userContactController = Get.find<UserContactController>();
  // 点赞列表是否展开
  bool _likesExpanded = false;
  // 评论列表是否展开
  bool _commentsExpanded = false;
  // 是否正在提交点赞/取消点赞
  bool _isLiking = false;
  // 是否正在加载更多评论
  bool _isLoadingComments = false;
  // 评论请求序号：删除后重拉会使在途的加载更多响应失效
  int _commentRequestSeq = 0;
  // 评论分页页码（时间线默认已带最新一页）
  int _commentPage = 1;
  // SelectableText焦点控制器
  final _textFocusNode = FocusNode();
  final _commentController = TextEditingController();
  // 上下文菜单悬浮覆盖层
  OverlayEntry? _contextMenuOverlay;
  // 媒体缩略图失败后的重试计数（key 为 media.sortOrder）
  final Map<int, int> _mediaRetryTicks = {};

  MomentsPostItem get post => widget.post;

  // 格式化时间
  String _formatTime(String timeStr) {
    try {
      final time = DateTime.parse(timeStr);
      final diff = DateTime.now().difference(time);
      if (diff.inSeconds < 60) return '刚刚';
      if (diff.inMinutes < 60) return '${diff.inMinutes}分钟前';
      if (diff.inHours < 24) return '${diff.inHours}小时前';
      if (diff.inDays < 7) return '${diff.inDays}天前';
      return '${time.month}-${time.day} ${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
    } catch (_) {
      return timeStr;
    }
  }

  // 点赞/取消点赞
  Future<void> _toggleLike() async {
    if (_isLiking) return;
    _isLiking = true;
    try {
      // 用服务端返回的最终状态覆盖本地状态，双击并发时不会和数据库相反
      final liked = await toggleLikeApi(post.postId);
      if (!mounted || liked == post.liked) return;
      setState(() {
        post.liked = liked;
        if (liked) {
          post.likeCount += 1;
          post.likeList.add(
            MomentsLikeItem(
              userId: _userController.userInfo.value?.userId ?? '',
              nickname: _userController.userInfo.value?.nickname ?? '',
            ),
          );
        } else {
          if (post.likeCount > 0) post.likeCount -= 1;
          post.likeList.removeWhere(
            (like) => like.userId == _userController.userInfo.value?.userId,
          );
        }
      });
    } catch (_) {
      // request.dart 已弹提示
    } finally {
      _isLiking = false;
    }
  }

  // 显示评论输入弹窗
  void _showCommentInput({
    int? parentId,
    String? replyToUserId,
    String? replyToNickname,
  }) {
    _commentController.clear();
    // 由 StatefulBuilder 驱动重建，提交期间按钮显示加载并禁用
    bool submitting = false;
    final hintText = replyToNickname != null ? '回复 $replyToNickname' : '评论';
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppPalette.of(context).surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16.r)),
      ),
      builder: (ctx) {
        final palette = AppPalette.of(ctx);
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return SafeArea(
              child: Padding(
                padding: EdgeInsets.only(
                  bottom: MediaQuery.of(ctx).viewInsets.bottom,
                  left: 16.w,
                  right: 16.w,
                  top: 16.w,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: _commentController,
                      autofocus: true,
                      maxLines: 3,
                      minLines: 1,
                      style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                        color: palette.textPrimary,
                      ),
                      decoration: InputDecoration(
                        filled: true,
                        fillColor: palette.inputBg,
                        hintText: hintText,
                        hintStyle: Theme.of(context).textTheme.bodyMedium!
                            .copyWith(color: palette.textHint),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(AppRadius.lg.r),
                          borderSide: BorderSide.none,
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(AppRadius.lg.r),
                          borderSide: BorderSide(
                            color: AppColors.primary,
                            width: 1.w,
                          ),
                        ),
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 12.w,
                          vertical: 10.w,
                        ),
                      ),
                    ),
                    SizedBox(height: 12.w),
                    SizedBox(
                      width: double.infinity,
                      child: PrimaryButton(
                        text: '发送',
                        busy: submitting,
                        onPressed: () async {
                          if (submitting) return;
                          final content = _commentController.text.trim();
                          if (content.isEmpty) {
                            ToastUtils.showGlobalToast(msg: '评论内容不能为空');
                            return;
                          }
                          setSheetState(() => submitting = true);
                          try {
                            final comment = await addCommentApi(
                              postId: post.postId,
                              content: content,
                              parentId: parentId,
                              replyToUserId: replyToUserId,
                            );
                            if (!mounted) return;
                            setState(() {
                              // 新评论落地后旧重拉响应不能再替换列表，否则会把刚发的评论覆盖掉
                              _commentRequestSeq++;
                              _isLoadingComments = false;
                              post.commentList.add(comment);
                              post.commentCount += 1;
                            });
                            // 弹层已关闭时评论仍已提交成功，回写卡片但不再 pop
                            if (ctx.mounted) Navigator.pop(ctx);
                          } catch (_) {
                            // request.dart 已弹提示
                          } finally {
                            if (ctx.mounted) {
                              setSheetState(() => submitting = false);
                            }
                          }
                        },
                      ),
                    ),
                    SizedBox(height: 16.w),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  // 删除评论
  Future<void> _deleteComment(MomentsCommentItem comment) async {
    try {
      final serverRemoved = await deleteCommentApi(comment.id);
      if (!mounted) return;
      setState(() {
        // 删除改变了列表，所有在途的评论重拉/加载更多结果都不能再覆盖本地
        _commentRequestSeq++;
        _isLoadingComments = false;
        final ids = collectCommentSubtreeIds(post.commentList, comment.id);
        final before = post.commentList.length;
        post.commentList.removeWhere((c) => ids.contains(c.id));
        final localRemoved = before - post.commentList.length;
        // 后端会级联删除未加载的子回复，优先按服务端返回的实际删除条数扣减
        final removed = serverRemoved > 0 ? serverRemoved : localRemoved;
        post.commentCount = post.commentCount > removed
            ? post.commentCount - removed
            : 0;
      });
      // 删除评论会让后面的评论前移；超过一页或本地少于总数时重拉最新一页，避免漏评论/分页跳项
      if (post.commentCount > 50 ||
          post.commentList.length < post.commentCount) {
        // 重拉失败时“查看更多评论”从第 1 页重试，不能直接请求可能为空的第 2 页
        _commentPage = 0;
        await _reloadLatestComments();
      }
    } catch (_) {
      // request.dart 已弹提示
    }
  }

  Future<void> _reloadLatestComments() async {
    final seq = ++_commentRequestSeq;
    setState(() => _isLoadingComments = true);
    try {
      final res = await getMomentsCommentsApi(
        postId: post.postId,
        page: 1,
        pageSize: 50,
      );
      if (!mounted || seq != _commentRequestSeq) return;
      setState(() {
        final ordered = commentsOldestFirst(
          List<MomentsCommentItem>.from(res.list),
        );
        post.commentList
          ..clear()
          ..addAll(ordered);
        post.commentCount = res.total;
        _commentPage = 1;
      });
    } catch (_) {
      // request.dart 已弹提示
    } finally {
      if (mounted && seq == _commentRequestSeq) {
        setState(() => _isLoadingComments = false);
      }
    }
  }

  // 显示删除评论确认弹窗（自定义 AppDialog）
  void _showDeleteCommentDialog(MomentsCommentItem comment) {
    showPromptDialog(
      context,
      '确定要删除这条评论吗？',
      showCancel: true,
      confirmText: '删除',
      destructive: true,
      onConfirm: () => _deleteComment(comment),
    );
  }

  // 打开中的自定义操作菜单关闭回调，dispose 时兜底关闭避免透明遮罩残留
  VoidCallback? _closeAppMenu;

  // 显示操作菜单（点赞/评论）：自定义 showAppMenu（替代 showMenu）
  void _showActionMenu(Offset position) {
    _closeAppMenu?.call();
    _closeAppMenu = showAppMenu(context, position, [
      AppMenuItem(
        label: post.liked ? '取消点赞' : '点赞',
        icon: post.liked ? Icons.favorite : Icons.favorite_border,
        iconColor: post.liked
            ? AppColors.danger
            : AppPalette.of(context).textPrimary,
        onTap: _toggleLike,
      ),
      AppMenuItem(
        label: '评论',
        icon: Icons.comment_outlined,
        iconColor: AppPalette.of(context).textPrimary,
        onTap: _showCommentInput,
      ),
    ], width: 190);
  }

  // 生成唯一Hero tag
  String _heroTag(int postId, int sortOrder) => 'moments_${postId}_$sortOrder';

  // 预览视频
  void _previewVideo(MomentsMediaItem media) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (ctx) => VideoPreview(
          videoUrl: media.fileUrl,
          messageId: post.postId * 100 + media.sortOrder,
        ),
      ),
    );
  }

  // 预览图片
  void _previewImages(List<MomentsMediaItem> mediaList, int initialIndex) {
    final controller = PageController(initialPage: initialIndex);
    Navigator.push(
      context,
      PageRouteBuilder(
        pageBuilder: (context, animation, secondaryAnimation) => Scaffold(
          backgroundColor: AppColors.mediaBlack,
          body: GestureDetector(
            onTap: () => Navigator.pop(context),
            child: PhotoViewGallery.builder(
              pageController: controller,
              scrollPhysics: const BouncingScrollPhysics(),
              builder: (BuildContext context, int index) {
                final media = mediaList[index];
                return PhotoViewGalleryPageOptions(
                  imageProvider: NetworkImage(
                    media.fileUrl,
                    headers: tokenManager.authHeaders,
                  ),
                  errorBuilder: (context, error, stackTrace) => Center(
                    child: Text(
                      '图片加载失败，点击返回',
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall!.copyWith(color: AppColors.onMedia),
                    ),
                  ),
                  minScale: PhotoViewComputedScale.contained,
                  maxScale: PhotoViewComputedScale.covered * 2,
                  heroAttributes: PhotoViewHeroAttributes(
                    tag: _heroTag(post.postId, media.sortOrder),
                  ),
                );
              },
              itemCount: mediaList.length,
            ),
          ),
        ),
      ),
    ).then((_) => controller.dispose());
  }

  // 构建图片网格
  Widget _buildImageGrid() {
    final mediaList = post.mediaList;
    if (mediaList.isEmpty) return const SizedBox.shrink();
    final count = mediaList.length;
    int crossAxisCount;
    double imgSize;
    if (count == 1) {
      crossAxisCount = 1;
      imgSize = 180.w;
    } else if (count == 2 || count == 4) {
      crossAxisCount = 2;
      imgSize = 120.w;
    } else {
      crossAxisCount = 3;
      imgSize = 80.w;
    }
    // 限制解码尺寸(显示尺寸对应的物理像素), 避免朋友圈图片全分辨率解码
    final cacheSize = (imgSize * MediaQuery.devicePixelRatioOf(context))
        .round();
    final imageList = mediaList.where((m) => m.mediaType != 2).toList();

    return SizedBox(
      width: crossAxisCount == 1
          ? imgSize
          : (imgSize + 4.w) * crossAxisCount - 4.w,
      child: Wrap(
        spacing: 4.w,
        runSpacing: 4.w,
        children: List.generate(mediaList.length, (index) {
          final media = mediaList[index];
          final isVideo = media.mediaType == 2;
          final retry = _mediaRetryTicks[media.sortOrder] ?? 0;
          final thumbnail = ClipRRect(
            borderRadius: BorderRadius.circular(4.r),
            child: Image.network(
              isVideo ? media.coverUrl : media.fileUrl,
              key: ValueKey('moment_${post.postId}_${media.sortOrder}_$retry'),
              headers: tokenManager.authHeaders,
              width: imgSize,
              height: imgSize,
              fit: BoxFit.cover,
              cacheWidth: cacheSize,
              cacheHeight: cacheSize,
              errorBuilder: (ctx, _, _) => Semantics(
                button: true,
                label: '加载失败，点击重试',
                excludeSemantics: true,
                onTap: () => setState(() {
                  _mediaRetryTicks[media.sortOrder] = retry + 1;
                }),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() {
                    _mediaRetryTicks[media.sortOrder] = retry + 1;
                  }),
                  child: Container(
                    width: imgSize,
                    height: imgSize,
                    color: AppPalette.of(ctx).inputBg,
                    alignment: Alignment.center,
                    padding: EdgeInsets.all(4.w),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 2.h,
                      children: [
                        Icon(
                          Icons.broken_image_outlined,
                          size: imgSize * 0.3,
                          color: AppPalette.of(ctx).textHint,
                        ),
                        Text(
                          '加载失败，点击重试',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.labelSmall!
                              .copyWith(
                                color: AppPalette.of(ctx).textSecondary,
                              ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
          return Semantics(
            image: true,
            label: isVideo ? '视频' : '图片',
            child: GestureDetector(
              onTap: isVideo
                  ? () => _previewVideo(media)
                  : () => _previewImages(imageList, imageList.indexOf(media)),
              child: isVideo
                  ? Stack(
                      alignment: Alignment.center,
                      children: [
                        thumbnail,
                        Icon(
                          Icons.play_circle_outline_rounded,
                          color: AppColors.onMedia,
                          size: imgSize * 0.4,
                        ),
                      ],
                    )
                  : Hero(
                      tag: _heroTag(post.postId, media.sortOrder),
                      child: thumbnail,
                    ),
            ),
          );
        }),
      ),
    );
  }

  // 构建点赞列表
  Widget _buildLikeList() {
    final likeList = post.likeList;
    if (likeList.isEmpty) return const SizedBox.shrink();
    final totalCount = post.likeCount > likeList.length
        ? post.likeCount
        : likeList.length;
    final displayList = (totalCount > 5 && !_likesExpanded)
        ? likeList.sublist(0, likeList.length > 5 ? 5 : likeList.length)
        : likeList;
    final hasMore = totalCount > 5;

    final palette = AppPalette.of(context);
    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 8.h),
      decoration: BoxDecoration(
        color: palette.inputBg,
        borderRadius: BorderRadius.circular(AppRadius.md.r),
      ),
      child: Wrap(
        spacing: 4.w,
        runSpacing: 4.w,
        crossAxisAlignment: .center,
        children: [
          Icon(Icons.favorite, size: 16.w, color: AppColors.danger),
          ...displayList.map((like) {
            final contact = _userContactController.getUserContact(like.userId);
            final name = contact?.contactName ?? like.nickname;
            return Text(
              name,
              style: Theme.of(
                context,
              ).textTheme.bodySmall!.copyWith(color: palette.link),
            );
          }),
          if (hasMore)
            Semantics(
              button: true,
              label: _likesExpanded ? '收起点赞名单' : '展开全部点赞',
              excludeSemantics: true,
              onTap: () => setState(() {
                _likesExpanded = !_likesExpanded;
              }),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => setState(() {
                  _likesExpanded = !_likesExpanded;
                }),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: 48.h),
                  child: Center(
                    child: Text(
                      _likesExpanded ? '收起' : '...等$totalCount人',
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall!.copyWith(color: palette.textHint),
                    ),
                  ),
                ),
              ),
            ),
          if (_likesExpanded && totalCount > likeList.length)
            Text(
              '仅显示最新${likeList.length}人',
              style: Theme.of(
                context,
              ).textTheme.bodySmall!.copyWith(color: palette.textHint),
            ),
        ],
      ),
    );
  }

  // 构建评论列表
  Widget _buildCommentList() {
    final commentList = post.commentList;
    if (commentList.isEmpty) return const SizedBox.shrink();
    final isMyPost = post.userId == _userController.userInfo.value?.userId;
    final totalComments = post.commentCount > commentList.length
        ? post.commentCount
        : commentList.length;
    // 评论列表按时间正序保存，折叠时展示最新的 3 条
    final displayList = (totalComments > 3 && !_commentsExpanded)
        ? commentList.sublist(
            commentList.length > 3 ? commentList.length - 3 : 0,
          )
        : commentList;
    final hasMore = totalComments > 3;

    final palette = AppPalette.of(context);
    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 8.h),
      decoration: BoxDecoration(
        color: palette.inputBg,
        borderRadius: BorderRadius.circular(AppRadius.md.r),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ...displayList.map((comment) {
            final contact = _userContactController.getUserContact(
              comment.userId,
            );
            final commenterName = contact?.contactName ?? comment.nickname;
            final replyToName =
                comment.replyToNickname == null || comment.replyToUserId == null
                ? null
                : (_userContactController
                          .getUserContact(comment.replyToUserId!)
                          ?.contactName ??
                      comment.replyToNickname);
            final replyLabel =
                '$commenterName${replyToName == null ? '' : ' 回复 $replyToName'}: ${comment.content}，点击回复${isMyPost ? '，长按删除' : ''}';
            return Semantics(
              button: true,
              label: replyLabel,
              excludeSemantics: true,
              onTap: () => _showCommentInput(
                parentId: comment.id,
                replyToUserId: comment.userId,
                replyToNickname: commenterName,
              ),
              onLongPress: isMyPost
                  ? () => _showDeleteCommentDialog(comment)
                  : null,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onLongPress: isMyPost
                    ? () => _showDeleteCommentDialog(comment)
                    : null,
                onTap: () => _showCommentInput(
                  parentId: comment.id,
                  replyToUserId: comment.userId,
                  replyToNickname: commenterName,
                ),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: 48.h),
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 4.h),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: RichText(
                        text: TextSpan(
                          children: [
                            TextSpan(
                              text: commenterName,
                              style: Theme.of(context).textTheme.bodySmall!
                                  .copyWith(
                                    color: palette.link,
                                    fontWeight: FontWeight.w500,
                                  ),
                            ),
                            if (replyToName != null) ...[
                              TextSpan(
                                text: ' 回复 ',
                                style: Theme.of(context).textTheme.bodySmall!
                                    .copyWith(color: palette.textSecondary),
                              ),
                              TextSpan(
                                text: replyToName,
                                style: Theme.of(context).textTheme.bodySmall!
                                    .copyWith(
                                      color: palette.link,
                                      fontWeight: FontWeight.w500,
                                    ),
                              ),
                            ],
                            TextSpan(
                              text: ': ${comment.content}',
                              style: Theme.of(context).textTheme.bodySmall!
                                  .copyWith(color: palette.textPrimary),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          }),
          if (hasMore)
            Semantics(
              button: true,
              label: _commentsExpanded ? '收起评论' : '展开全部$totalComments条评论',
              excludeSemantics: true,
              onTap: () => setState(() {
                _commentsExpanded = !_commentsExpanded;
              }),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => setState(() {
                  _commentsExpanded = !_commentsExpanded;
                }),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: 48.h),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      _commentsExpanded ? '收起' : '展开全部$totalComments条评论',
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall!.copyWith(color: palette.textHint),
                    ),
                  ),
                ),
              ),
            ),
          if (_commentsExpanded && commentList.length < totalComments)
            Semantics(
              button: true,
              label: '查看更多评论',
              enabled: !_isLoadingComments,
              excludeSemantics: true,
              onTap: _isLoadingComments ? null : _loadMoreComments,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _isLoadingComments ? null : _loadMoreComments,
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: 48.h),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      _isLoadingComments ? '加载中...' : '查看更多评论',
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall!.copyWith(color: palette.link),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  // 加载更早的评论（后端按时间倒序分页，插入到列表头部保持正序展示）
  Future<void> _loadMoreComments() async {
    if (_isLoadingComments || post.commentList.length >= post.commentCount) {
      return;
    }
    final seq = ++_commentRequestSeq;
    setState(() => _isLoadingComments = true);
    try {
      final page = _commentPage + 1;
      final res = await getMomentsCommentsApi(
        postId: post.postId,
        page: page,
        pageSize: 50,
      );
      if (!mounted || seq != _commentRequestSeq) return;
      final existingIds = post.commentList.map((c) => c.id).toSet();
      final older = List<MomentsCommentItem>.from(
        res.list,
      ).where((c) => !existingIds.contains(c.id)).toList();
      setState(() {
        _commentPage = page;
        post.commentCount = res.total;
        post.commentList.insertAll(0, older.reversed.toList());
      });
    } catch (_) {
      // request.dart 已弹提示
    } finally {
      if (mounted && seq == _commentRequestSeq) {
        setState(() => _isLoadingComments = false);
      }
    }
  }

  // 跳转到发布者的联系人信息页面
  void _goToContactInfo() {
    Navigator.pushNamed(
      context,
      RoutePath.contactInfo,
      arguments: {'contactId': post.userId},
    );
  }

  // 关闭上下文菜单并清除选区
  void _hideContextMenu() {
    _contextMenuOverlay?.remove();
    _contextMenuOverlay = null;
    _textFocusNode.unfocus();
  }

  // 显示文本上下文菜单（长按选中后弹出）
  void _showContextMenu() {
    // 防止重复弹出
    if (_contextMenuOverlay != null) {
      return;
    }

    _contextMenuOverlay = OverlayEntry(
      builder: (context) {
        // 全屏透明点击区，点击外部关闭菜单并清除选区
        return GestureDetector(
          onTap: _hideContextMenu,
          behavior: .opaque,
          child: Container(
            width: double.infinity,
            height: double.infinity,
            color: Colors.transparent,
          ),
        );
      },
    );
    // 插入覆盖层
    Overlay.of(context).insert(_contextMenuOverlay!);
  }

  @override
  Widget build(BuildContext context) {
    String contactName = post.nickname;
    final contact = _userContactController.getUserContact(post.userId);
    if (contact != null) {
      contactName = contact.contactName;
    }
    final palette = AppPalette.of(context);
    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 14.h),
      decoration: BoxDecoration(
        color: palette.surface,
        border: Border(bottom: BorderSide(color: palette.divider, width: 0.5)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 头像（点击跳转联系人信息）
          Semantics(
            button: true,
            label: '查看$contactName的资料',
            excludeSemantics: true,
            onTap: _goToContactInfo,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _goToContactInfo,
              child: SizedBox(
                width: 48.w,
                height: 48.w,
                child: Center(
                  child: ContactAvatar(contactId: post.userId, size: 40),
                ),
              ),
            ),
          ),
          SizedBox(width: 12.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 6.w,
              children: [
                // 昵称（点击跳转联系人信息）
                Semantics(
                  button: true,
                  label: '查看$contactName的资料',
                  excludeSemantics: true,
                  onTap: _goToContactInfo,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _goToContactInfo,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minHeight: 48.h),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          contactName,
                          style: Theme.of(
                            context,
                          ).textTheme.titleSmall!.copyWith(color: palette.link),
                        ),
                      ),
                    ),
                  ),
                ),
                if (post.content != null && post.content!.isNotEmpty)
                  SelectableText(
                    post.content!,
                    focusNode: _textFocusNode,
                    onSelectionChanged: (selection, cause) {
                      // 没有选中文本就强行关闭overlay
                      if (selection.start == selection.end) {
                        _hideContextMenu();
                      }
                      // 长按选中时弹出上下文菜单
                      if (cause == SelectionChangedCause.longPress) {
                        _showContextMenu();
                      }
                    },
                    style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                      height: 1.45,
                      color: palette.textPrimary,
                    ),
                  ),
                if (post.mediaList.isNotEmpty) _buildImageGrid(),
                Row(
                  spacing: 15.w,
                  children: [
                    Text(
                      _formatTime(post.createTime),
                      style: Theme.of(context).textTheme.labelMedium!.copyWith(
                        color: palette.textHint,
                      ),
                    ),
                    const Spacer(),
                    Builder(
                      builder: (btnContext) {
                        void openMenu() {
                          final box =
                              btnContext.findRenderObject() as RenderBox?;
                          if (box == null) return;
                          final offset = box.localToGlobal(Offset.zero);
                          _showActionMenu(
                            Offset(offset.dx, offset.dy + box.size.height),
                          );
                        }

                        return Semantics(
                          button: true,
                          label: '点赞或评论',
                          excludeSemantics: true,
                          onTap: openMenu,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(8.r),
                            onTap: openMenu,
                            child: SizedBox(
                              height: 48.h,
                              child: Padding(
                                padding: EdgeInsets.symmetric(horizontal: 8.w),
                                child: Center(
                                  child: Text(
                                    '赞 · 评论',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall!
                                        .copyWith(color: palette.link),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                ),
                if (post.likeList.isNotEmpty) _buildLikeList(),
                if (post.commentList.isNotEmpty) _buildCommentList(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _closeAppMenu?.call();
    _closeAppMenu = null;
    _contextMenuOverlay?.remove();
    _contextMenuOverlay = null;
    _textFocusNode.dispose();
    _commentController.dispose();
    super.dispose();
  }
}
