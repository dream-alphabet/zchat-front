import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:zchat/api/chat.dart';
import 'package:zchat/common/toast.dart';
import 'package:zchat/common/utils.dart';
import 'package:zchat/model/chat.dart';
import 'package:zchat/pages/chat/widgets/chat_message.dart';
import 'package:zchat/theme/app_theme.dart';
import 'package:zchat/widgets/page_header.dart';

// 收藏列表
class FavoritePage extends StatefulWidget {
  const FavoritePage({super.key});

  @override
  State<FavoritePage> createState() => _FavoritePageState();
}

class _FavoritePageState extends State<FavoritePage> {
  final _scrollController = ScrollController();
  List<ChatFavoriteRes> _list = [];
  int _page = 1;
  bool _loading = true;
  bool _loadingMore = false;
  bool _loadMoreFailed = false;
  bool _hasMore = false;
  bool _failed = false;
  // 只接受最新一次列表请求的响应，避免连点取消/重试时旧列表覆盖新结果
  int _loadSeq = 0;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(() {
      if (_scrollController.position.extentAfter < 200) {
        _load();
      }
    });
    Future.microtask(() => _load(reset: true));
  }

  Future<void> _load({bool reset = false}) async {
    if (reset) {
      setState(() {
        _loading = true;
        _failed = false;
        _loadMoreFailed = false;
      });
    } else {
      if (_loading || _loadingMore || !_hasMore || _loadMoreFailed) return;
      setState(() => _loadingMore = true);
    }
    final seq = ++_loadSeq;
    final page = reset ? 1 : _page + 1;
    try {
      final res = await getFavoriteListApi(page: page);
      if (!mounted || seq != _loadSeq) return;
      final items = res.list
          .map((e) => ChatFavoriteRes.fromJson(e as Map<String, dynamic>))
          .toList();
      setState(() {
        if (reset) {
          _list = items;
          _page = 1;
        } else {
          _list.addAll(items);
          _page = page;
        }
        _hasMore = _page < res.pages;
        _loading = false;
        _loadingMore = false;
      });
    } catch (_) {
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _loading = false;
        _loadingMore = false;
        if (reset) {
          _failed = true;
        } else {
          _loadMoreFailed = true;
        }
      });
    }
  }

  Future<void> _remove(ChatFavoriteRes favorite) async {
    try {
      await removeFavoriteApi(favorite.id);
      if (!mounted) return;
      ToastUtils.showGlobalToast(msg: '已取消收藏');
      // 取消后服务端分页会前移，重拉第一页避免后续翻页漏项
      await _load(reset: true);
    } catch (_) {
      // request.dart 已弹提示
    }
  }

  Widget _buildItem(ChatFavoriteRes favorite) {
    final palette = AppPalette.of(context);
    return Padding(
      padding: EdgeInsets.only(top: 8.h, bottom: 4.h),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 16.w),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    formatTimestamp(favorite.createTime),
                    style: Theme.of(context).textTheme.labelMedium!.copyWith(
                      color: palette.textHint,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => _remove(favorite),
                  style: TextButton.styleFrom(
                    minimumSize: Size(48.w, 48.h),
                    foregroundColor: palette.link,
                  ),
                  child: const Text('取消收藏'),
                ),
              ],
            ),
          ),
          if (favorite.invalid == 1)
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 8.h),
              child: Text(
                '消息已失效',
                style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                  color: palette.textHint,
                ),
              ),
            )
          else
            ChatMessage(
              message: favorite.toMessage(),
              onShareMessage: (_, _) {},
              onVideoOrVoiceCall: (_) {},
              showMenu: false,
            ),
        ],
      ),
    );
  }

  Widget _buildFooter() {
    if (_loadMoreFailed) {
      return Center(
        child: TextButton(
          onPressed: () {
            setState(() => _loadMoreFailed = false);
            _load();
          },
          child: const Text('加载失败，点击重试'),
        ),
      );
    }
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 12.h),
      child: const Center(child: CircularProgressIndicator()),
    );
  }

  Widget _buildBody() {
    final palette = AppPalette.of(context);
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_failed) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '收藏加载失败',
              style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                color: palette.textSecondary,
              ),
            ),
            SizedBox(height: 8.h),
            TextButton(
              onPressed: () => _load(reset: true),
              child: const Text('重试'),
            ),
          ],
        ),
      );
    }
    if (_list.isEmpty) {
      return Center(
        child: Text(
          '暂无收藏',
          style: Theme.of(context).textTheme.bodyMedium!.copyWith(
            color: palette.textHint,
          ),
        ),
      );
    }
    return ListView.separated(
      controller: _scrollController,
      padding: EdgeInsets.only(bottom: 8.h),
      itemCount: _list.length + (_hasMore ? 1 : 0),
      separatorBuilder: (context, index) => Divider(
        height: 1,
        color: palette.divider,
      ),
      itemBuilder: (context, index) {
        if (index == _list.length) return _buildFooter();
        return _buildItem(_list[index]);
      },
    );
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return Scaffold(
      backgroundColor: palette.sectionBg,
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: palette.overlay,
        child: SafeArea(
          child: Column(
            children: [
              PageHeader(
                title: '收藏',
                showLeftBackIcon: true,
                showRightIcon: false,
                showBorder: true,
              ),
              Expanded(child: _buildBody()),
            ],
          ),
        ),
      ),
    );
  }
}
