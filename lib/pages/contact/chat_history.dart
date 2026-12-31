import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import 'package:zchat/api/chat.dart';
import 'package:zchat/common/constants.dart';
import 'package:zchat/common/icon.dart';
import 'package:zchat/common/utils.dart';
import 'package:zchat/model/chat.dart';
import 'package:zchat/model/enums/chat.dart';
import 'package:zchat/model/enums/contact.dart';
import 'package:zchat/stores/user.dart';
import 'package:zchat/widgets/highlight_text.dart';
import 'package:zchat/theme/app_theme.dart';

// 查找聊天记录页面
class ChatHistoryPage extends StatefulWidget {
  const ChatHistoryPage({super.key});

  @override
  State<ChatHistoryPage> createState() => _ChatHistoryPageState();
}

class _ChatHistoryPageState extends State<ChatHistoryPage> {
  // 用户store
  final _userController = Get.find<UserController>();

  // 联系人id
  String _contactId = '';

  // 搜索输入框控制器
  final _searchController = TextEditingController();

  // 滚动控制器
  final _scrollController = ScrollController();

  // 搜索结果列表
  final List<ChatMessageRes> _msgList = [];

  // 当前关键字
  String _keyword = '';
  // 当前页码
  int _page = 1;
  // 是否正在搜索（用于空状态显示）
  bool _isSearching = false;
  // 是否正在加载更多（防并发）
  bool _isLoadingMore = false;
  // 是否还有更多
  bool _hasMore = true;
  // 是否已经搜索过（用于显示空状态）
  bool _isSearched = false;
  // 搜索请求序号，防止旧请求返回后覆盖/污染新关键字
  int _searchSeq = 0;

  // 每页条数
  static const _pageSize = 20;

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (ModalRoute.of(context) != null) {
        // 接收路由参数
        final params =
            ModalRoute.of(context)!.settings.arguments as Map<String, dynamic>;
        _contactId = params['contactId'];
      }
    });
    _scrollController.addListener(_onScroll);
  }

  // 滚动触底加载更多
  void _onScroll() {
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 100.w) {
      _loadMore();
    }
  }

  // 搜索
  Future<void> _search() async {
    final keyword = _searchController.text.trim();
    if (keyword.isEmpty) {
      return;
    }
    // 收起键盘
    FocusScope.of(context).unfocus();
    final seq = ++_searchSeq;
    setState(() {
      _keyword = keyword;
      _page = 1;
      _hasMore = true;
      _isSearched = true;
      _isSearching = true;
      _msgList.clear();
    });
    try {
      // 新搜索不等待上一次的 _isLoadingMore，旧请求返回后会被序号丢弃
      await _loadMore(seq: seq);
    } catch (_) {
      // request.dart 已弹提示，避免搜索状态一直卡住
    } finally {
      if (mounted && seq == _searchSeq) {
        setState(() => _isSearching = false);
      }
    }
  }

  // 加载更多（seq 不为空表示新搜索发起，允许跳过旧的加载中状态）
  Future<void> _loadMore({int? seq}) async {
    if (_keyword.isEmpty) {
      return;
    }
    if (seq == null) {
      if (_isLoadingMore || !_hasMore) {
        return;
      }
    } else if (!_hasMore) {
      return;
    }
    final requestSeq = seq ?? _searchSeq;
    if (requestSeq != _searchSeq) {
      return;
    }
    final requestKeyword = _keyword;
    final requestPage = _page;
    _isLoadingMore = true;
    try {
      final res = await searchChatMessageApi(
        SearchMsgReq(
          keyword: requestKeyword,
          contactId: _contactId,
          page: requestPage,
          pageSize: _pageSize,
        ),
      );
      if (!mounted || requestSeq != _searchSeq || requestKeyword != _keyword) {
        return;
      }
      final list = res.list.map((m) => ChatMessageRes.fromJson(m)).toList();
      if (list.isEmpty) {
        _hasMore = false;
        return;
      }
      setState(() {
        _msgList.addAll(list);
        _page = requestPage + 1;
        _hasMore = _page <= res.pages;
      });
    } catch (_) {
      // request.dart 已弹提示
    } finally {
      if (requestSeq == _searchSeq) {
        _isLoadingMore = false;
      }
    }
  }

  // 构建搜索结果项
  Widget _buildResultItem(ChatMessageRes msg) {
    // 是否普通文件消息
    final isFile = msg.messageType == MessageTypeEnum.file.type;
    // 要展示并高亮的内容（文本消息显示内容，文件消息显示文件名）
    final content = isFile ? msg.fileName ?? '' : msg.messageContent;
    // 计算关键字高亮范围
    final ranges = HighlightHelper.computeHighlightRanges(content, _keyword);
    return GestureDetector(
      onTap: () {
        // 计算会话对端id：
        // 群聊contact_id恒为群id；私聊时消息的contact_id可能是自己（对方发的消息），
        // 此时对端是sendUserId
        final String contactId;
        if (msg.contactType == UserContactTypeEnum.user &&
            msg.sendUserId != _userController.userInfo.value?.userId) {
          contactId = msg.sendUserId ?? msg.contactId;
        } else {
          contactId = msg.contactId;
        }
        // 跳转到消息页面并定位到该消息
        Navigator.pushNamed(
          context,
          RoutePath.chatMessage,
          arguments: {
            'contactId': contactId,
            'contactType': msg.contactType,
            'sessionId': msg.sessionId,
            'targetMessageId': msg.messageId,
          },
        );
      },
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 12.h),
        decoration: BoxDecoration(
          color: AppPalette.of(context).surface,
          border: Border(
            bottom: BorderSide(
              color: AppPalette.of(context).divider,
              width: 0.5,
            ),
          ),
        ),
        child: Row(
          spacing: 10.w,
          children: [
            if (isFile)
              Icon(
                MyIcon.fileMsg,
                size: 36.w,
                color: AppPalette.of(context).textHint,
              ),
            Expanded(
              child: Column(
                crossAxisAlignment: .start,
                spacing: 4.h,
                children: [
                  // 发送者昵称
                  Text(
                    msg.sendUserNickname ?? '',
                    style: TextStyle(
                      fontSize: 12.sp,
                      color: AppPalette.of(context).textHint,
                    ),
                  ),
                  // 内容/文件名（关键字高亮，最多两行）
                  HighlightText(
                    text: content,
                    ranges: ranges,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    normalStyle: TextStyle(
                      fontSize: 15.sp,
                      color: AppPalette.of(context).textPrimary,
                      height: 1.35,
                    ),
                    highlightStyle: TextStyle(
                      fontSize: 15.sp,
                      color: AppColors.primary,
                      fontWeight: FontWeight.w600,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
            Text(
              formatTimestamp(msg.sendTime),
              style: TextStyle(
                fontSize: 12.sp,
                color: AppPalette.of(context).textHint,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // 构建搜索结果列表
  Widget _buildResultList() {
    // 搜索过但无结果
    if (_isSearched && _msgList.isEmpty && !_isSearching) {
      return Center(
        child: Text(
          '无相关聊天记录',
          style: TextStyle(
            fontSize: 14.sp,
            color: AppPalette.of(context).textSecondary,
          ),
        ),
      );
    }
    if (_msgList.isEmpty) {
      return const SizedBox.shrink();
    }
    return ListView.builder(
      controller: _scrollController,
      itemCount: _msgList.length + 1,
      itemBuilder: (ctx, index) {
        if (index == _msgList.length) {
          return Container(
            padding: EdgeInsets.symmetric(vertical: 20.h),
            alignment: .center,
            child: _hasMore
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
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
        return _buildResultItem(_msgList[index]);
      },
    );
  }

  // 构建搜索栏
  Widget _buildSearchBar() {
    final palette = AppPalette.of(context);
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(8.w, 6.h, 12.w, 8.h),
      decoration: BoxDecoration(
        color: palette.chrome,
        border: Border(
          bottom: BorderSide(color: palette.divider, width: 1.w),
        ),
      ),
      child: Row(
        spacing: 8.w,
        children: [
          Semantics(
            button: true,
            label: '返回',
            child: InkResponse(
              onTap: () => Navigator.pop(context),
              radius: 22.w,
              child: SizedBox(
                width: 44.w,
                height: 44.w,
                child: Center(
                  child: Icon(
                    Icons.arrow_back_ios_new_rounded,
                    size: 20.sp,
                    color: palette.textPrimary,
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: Container(
              height: 40.h,
              padding: EdgeInsets.symmetric(horizontal: 12.w),
              decoration: BoxDecoration(
                color: palette.inputBg,
                borderRadius: BorderRadius.circular(20.r),
              ),
              child: Row(
                spacing: 6.w,
                children: [
                  Icon(MyIcon.search, size: 18.w, color: palette.textHint),
                  Expanded(
                    child: TextField(
                      controller: _searchController,
                      autofocus: true,
                      textInputAction: .search,
                      onSubmitted: (_) => _search(),
                      style: TextStyle(
                        fontSize: 14.sp,
                        color: palette.textPrimary,
                      ),
                      decoration: InputDecoration(
                        hintText: '搜索聊天记录',
                        hintStyle: TextStyle(
                          fontSize: 14.sp,
                          color: palette.textHint,
                        ),
                        border: InputBorder.none,
                        isDense: true,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          TextButton(
            onPressed: _search,
            style: TextButton.styleFrom(
              minimumSize: Size(44.w, 44.h),
              padding: EdgeInsets.symmetric(horizontal: 6.w),
              foregroundColor: AppColors.primary,
            ),
            child: Text(
              '搜索',
              style: TextStyle(fontSize: 15.sp, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return Scaffold(
      backgroundColor: palette.surface,
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: palette.overlay,
        child: SafeArea(
          child: Column(
            children: [
              _buildSearchBar(),
              Expanded(child: _buildResultList()),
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
    _searchController.dispose();
    super.dispose();
  }
}
