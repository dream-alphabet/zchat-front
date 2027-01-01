import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import 'package:zchat/api/contact.dart';
import 'package:zchat/common/constants.dart';
import 'package:zchat/common/event_bus.dart';
import 'package:zchat/common/websocket.dart';
import 'package:zchat/model/contact.dart';
import 'package:zchat/model/enums/contact.dart';
import 'package:zchat/routes/index.dart' show routeObserver;
import 'package:zchat/stores/message.dart';
import 'package:zchat/widgets/chat_blank.dart';
import 'package:zchat/widgets/contact_avatar.dart';
import 'package:zchat/widgets/ink_click.dart';
import 'package:zchat/widgets/page_header.dart';
import 'package:zchat/theme/app_theme.dart';

// 新的朋友
class NewFriendPage extends StatefulWidget {
  const NewFriendPage({super.key});

  @override
  State<NewFriendPage> createState() => _NewFriendPageState();
}

class _NewFriendPageState extends State<NewFriendPage> with RouteAware {
  // 路由订阅状态
  bool _routeSubscribed = false;
  // 申请列表
  List<ContactApplyRes> _applyList = [];

  // 当前页码
  int page = 1;

  // 每页条数
  int pageSize = 10;

  // 是否还有更多
  bool _hasMore = true;
  // 是否正在加载更多
  bool _isLoadingMore = false;
  // 滚动控制器
  final _scrollController = ScrollController();

  // 监听websocket服务器推送的消息
  late StreamSubscription<ServerMsgEvent> _streamSubscription;

  // 消息store
  final _messageStore = Get.find<MessageController>();

  @override
  void initState() {
    super.initState();
    // 设置活跃会话为contact_apply
    setActiveSession(UnreadType.contactApply);
    // 监听推送消息
    _streamSubscription = eventBus.on<ServerMsgEvent<ContactApplyRes>>().listen(
      (event) {
        // 消息类型不是联系人申请
        if (event.type != ServerMsgType.contactApply) {
          return;
        }
        // 申请数据
        final apply = event.msg;
        final index = _applyList.indexWhere(
          (item) => item.applyId == apply.applyId,
        );
        if (index >= 0) {
          // 更新
          _applyList[index] = apply;
        } else {
          // 新增
          // 插入到列表中
          _applyList.insert(0, apply);
        }
        setState(() {});
      },
    );
    // 延迟到帧结束再修改
    // 不能在build之前清空因为Obx在build之前重构会有问题
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // 清空联系人未读消息数量
      _messageStore.clearUnreadCount(UnreadType.contactApply);
    });
    _scrollController.addListener(_onScroll);
    _getApplyList();
  }

  // 滚动触底加载更多
  void _onScroll() {
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 100.w) {
      _loadMore();
    }
  }

  // 获取联系人申请列表（第一页）
  Future<void> _getApplyList() async {
    try {
      final res = await getContactApplyListApi(
        ApplyListReq(page: page, pageSize: pageSize),
      );
      if (!mounted) return;
      setState(() {
        _applyList = res.list
            .map((item) => ContactApplyRes.fromJson(item))
            .toList();
        _hasMore = page < res.pages;
      });
    } catch (_) {
      // request.dart 已弹提示
    }
  }

  // 加载更多申请
  Future<void> _loadMore() async {
    if (_isLoadingMore || !_hasMore) return;
    _isLoadingMore = true;
    try {
      final nextPage = page + 1;
      final res = await getContactApplyListApi(
        ApplyListReq(page: nextPage, pageSize: pageSize),
      );
      if (!mounted) return;
      setState(() {
        page = nextPage;
        _applyList.addAll(
          res.list.map((item) => ContactApplyRes.fromJson(item)).toList(),
        );
        _hasMore = page < res.pages;
      });
    } catch (_) {
      // request.dart 已弹提示
    } finally {
      _isLoadingMore = false;
    }
  }

  // 空白内容
  Widget _buildEmpty() {
    return SliverToBoxAdapter(
      child: Padding(
        padding: EdgeInsetsGeometry.only(top: 60.w),
        child: ChatBlank(msg: '还没有新的朋友申请'),
      ),
    );
  }

  // 申请列表项右侧处理按钮或状态文本
  Widget _buildItemRight(ContactApplyRes apply) {
    return apply.status == ContactApplyStatusEnum.waitHandle
        ? GestureDetector(
            onTap: () async {
              // 跳转到验证好友申请页面, 并等待结果
              final status = await Navigator.pushNamed(
                context,
                RoutePath.verifyApply,
                arguments: {
                  "applyId": apply.applyId,
                  "contactType": apply.contactType,
                },
              );
              // 如果处理了申请
              if (status != null && status is int) {
                setState(() {
                  apply.status = status;
                });
              }
            },
            child: Container(
              decoration: BoxDecoration(
                color: AppColors.primaryFill,
                borderRadius: BorderRadius.circular(AppRadius.pill.r),
              ),
              padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 8.h),
              child: Text(
                '验证',
                style: Theme.of(context).textTheme.bodySmall!.copyWith(
                  color: AppColors.onPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          )
        : Text(
            ContactApplyStatusEnum.getStatusText(apply.status),
            style: Theme.of(context).textTheme.bodySmall!.copyWith(
              color: AppPalette.of(context).textSecondary,
            ),
          );
  }

  // 申请列表项
  Widget _buildApplyListItem(ContactApplyRes apply, bool showBorder) {
    final palette = AppPalette.of(context);
    return Container(
      width: double.infinity,
      color: palette.surface,
      padding: EdgeInsets.only(left: 16.w),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        spacing: 12.w,
        children: [
          // 头像
          ContactAvatar(contactId: apply.applyUserId, size: 44),
          Expanded(
            child: Container(
              padding: EdgeInsets.symmetric(vertical: 12.h),
              decoration: BoxDecoration(
                border: Border(
                  bottom: showBorder
                      ? BorderSide(
                          color: palette.divider,
                          width: 0.5,
                        )
                      : BorderSide.none,
                ),
              ),
              child: Row(
                crossAxisAlignment:
                    apply.status == ContactApplyStatusEnum.waitHandle
                    ? CrossAxisAlignment.center
                    : CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    spacing: 4.h,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // 如果是群聊，额外显示群聊名称
                      if (apply.contactType == UserContactTypeEnum.group)
                        Text(
                          apply.groupName ?? '',
                          style: Theme.of(context).textTheme.bodySmall!.copyWith(
                            color: palette.link,
                          ),
                        ),
                      Text(
                        apply.contactName,
                        style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                          color: palette.textPrimary,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      Text(
                        apply.applyInfo,
                        style: Theme.of(context).textTheme.bodySmall!.copyWith(
                          color: palette.textSecondary,
                        ),
                      ),
                    ],
                  ),
                  Padding(
                    padding: EdgeInsetsGeometry.only(right: 15.w),
                    child: _buildItemRight(apply),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // 申请列表
  Widget _buildApplyList() {
    return SliverList.builder(
      itemCount: _applyList.length,
      itemBuilder: (ctx, index) => InkClick(
        onTap: () {
          // 跳转到联系人详情页面
          Navigator.pushNamed(
            context,
            RoutePath.contactInfo,
            arguments: {'contactId': _applyList[index].applyUserId},
          );
        },
        child: _buildApplyListItem(
          _applyList[index],
          index < _applyList.length - 1,
        ),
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
          child: CustomScrollView(
            controller: _scrollController,
            slivers: [
              SliverToBoxAdapter(
                child: PageHeader(
                  title: '新的朋友',
                  showLeftBackIcon: true,
                  showRightIcon: false,
                ),
              ),
              _applyList.isEmpty ? _buildEmpty() : _buildApplyList(),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_routeSubscribed) {
      final route = ModalRoute.of(context);
      if (route is PageRoute) {
        routeObserver.subscribe(this, route);
        _routeSubscribed = true;
      }
    }
  }

  @override
  void didPopNext() {
    if (mounted) {
      setActiveSession(UnreadType.contactApply);
    }
  }

  @override
  void dispose() {
    if (_routeSubscribed) {
      routeObserver.unsubscribe(this);
    }
    // 仅当仍是当前活跃会话时才清空
    if (activeSessionId == UnreadType.contactApply) {
      removeActiveSession();
    }
    // 移除ws监听
    _streamSubscription.cancel();
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }
}
