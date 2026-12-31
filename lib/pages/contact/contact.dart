import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import 'package:zchat/common/icon.dart';
import 'package:zchat/common/constants.dart';
import 'package:zchat/common/utils.dart';
import 'package:zchat/model/contact.dart';
import 'package:zchat/stores/contact.dart';
import 'package:zchat/stores/message.dart';
import 'package:zchat/theme/app_theme.dart';
import 'package:zchat/widgets/chat_blank.dart';
import 'package:zchat/widgets/contact_avatar.dart';
import 'package:zchat/widgets/ink_click.dart';
import 'package:zchat/widgets/page_header.dart';
import 'package:zchat/widgets/badge.dart';

// 联系人
class ContactPage extends StatefulWidget {
  const ContactPage({super.key});

  @override
  State<ContactPage> createState() => _ContactPageState();
}

class _ContactPageState extends State<ContactPage>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  // 联系人store
  final _userContactController = Get.find<UserContactController>();
  // 消息store
  final _messageStore = Get.find<MessageController>();

  // 联系人按拼音首字母分组（与选人页一致）
  Map<String, List<UserContactRes>> _group = {};
  List<String> _groupKeys = [];
  // 每个分组在扁平列表中的首行行号
  List<int> _groupRowStart = [];
  Set<int> _headerRowIndexes = {};
  int _rowCount = 0;
  final _scrollController = ScrollController();
  // 头部区块（标题 + 功能入口）key，用于测量分组列表的起始偏移
  final _headerKey = GlobalKey();
  // 索引栏 key，用于计算触摸位置
  final _indexBarKey = GlobalKey();
  String? _lastTouchLetter;
  // 上次分组的联系人 id 列表指纹，避免每次 build 都重算拼音
  String _groupSignature = '';
  // 分组表头与联系人行固定高度，索引栏按偏移跳转，不依赖懒加载列表里的 GlobalKey
  double get _groupHeaderHeight => 28.h;
  double get _contactRowHeight => 60.h;

  // 功能列表数据
  final _functionList = [
    ListItemData(
      leftIcon: MyIcon.newFriend,
      rightName: '新的朋友',
      path: RoutePath.newFriend,
    ),
    ListItemData(
      leftIcon: MyIcon.groupChat,
      rightName: '群聊',
      path: RoutePath.groupChat,
    ),
  ];

  void _rebuildGroups(List<UserContactRes> contacts) {
    final signature = contacts.map((c) => '${c.contactId}:${c.contactName}').join(',');
    if (signature == _groupSignature &&
        _groupKeys.isNotEmpty &&
        _groupRowStart.length == _groupKeys.length &&
        _rowCount > 0) {
      return;
    }
    _groupSignature = signature;
    _group = getGroupedContacts(contacts);
    _groupKeys = _group.keys.toList();
    _groupRowStart = [];
    _headerRowIndexes = {};
    var row = 0;
    for (final key in _groupKeys) {
      _groupRowStart.add(row);
      _headerRowIndexes.add(row);
      row += 1 + _group[key]!.length;
    }
    _rowCount = row;
  }

  // 功能列表图标
  Widget _buildFunctionIcon(ListItemData data) {
    return data.path == RoutePath.newFriend
        ? Obx(
            () => UnreadCountBadge(
              count:
                  _messageStore.otherUnreadCount[UnreadType.contactApply] ?? 0,
              child: Builder(
                builder: (context) {
                  final palette = AppPalette.of(context);
                  return Container(
                    width: 40.w,
                    height: 40.w,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(AppRadius.md.w),
                      color: palette.iconBg,
                    ),
                    child: Icon(data.leftIcon, color: AppColors.primary, size: 24.w),
                  );
                },
              ),
            ),
          )
        : Builder(
            builder: (context) {
              final palette = AppPalette.of(context);
              return Container(
                width: 40.w,
                height: 40.w,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(AppRadius.md.w),
                  color: palette.iconBg,
                ),
                child: Icon(data.leftIcon, color: AppColors.primary, size: 24.w),
              );
            },
          );
  }

  // 列表项
  Widget _buildListItem(ListItemData data, bool showBorder) {
    return Semantics(
      button: true,
      label: data.rightName,
      child: Builder(builder: (context) {
        final palette = AppPalette.of(context);
        return SizedBox(
          height: _contactRowHeight,
          child: InkClick(
            backgroundColor: palette.surface,
            onTap: () {
              Navigator.pushNamed(
                context,
                data.path,
                arguments: {'contactId': data.userId},
              );
            },
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 16.w),
              child: Row(
                spacing: 12.w,
                children: [
                  // 如果是功能列表项显示图标，联系人就显示头像
                  data.isFunction
                      ? _buildFunctionIcon(data)
                      : ContactAvatar(contactId: data.userId ?? '-1', size: 44),
                  Expanded(
                    child: Container(
                      height: _contactRowHeight,
                      alignment: Alignment.centerLeft,
                      decoration: BoxDecoration(
                        border: Border(
                          bottom: showBorder
                              ? BorderSide(color: palette.divider, width: 0.5)
                              : BorderSide.none,
                        ),
                      ),
                      child: Text(
                        data.rightName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: 15.sp,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }),
    );
  }

  // 构建功能列表
  Widget _buildFunctionList() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: List.generate(
        _functionList.length,
        (index) => _buildListItem(
          _functionList[index],
          index < _functionList.length - 1,
        ),
      ),
    );
  }

  // 滚动到指定字母分组
  void _scrollToKey(String letter, {bool animate = true}) {
    final groupIndex = _groupKeys.indexOf(letter);
    if (groupIndex < 0 || !_scrollController.hasClients) return;
    // 分组行位于头部区块之后：之前有 groupIndex 个表头和若干联系人行
    final base = _headerKey.currentContext?.size?.height ?? 0.0;
    final rowsBefore = _groupRowStart[groupIndex];
    final offset =
        base +
        groupIndex * _groupHeaderHeight +
        (rowsBefore - groupIndex) * _contactRowHeight;
    final target = offset
        .clamp(0.0, _scrollController.position.maxScrollExtent)
        .toDouble();
    if (animate) {
      _scrollController.animateTo(
        target,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    } else {
      _scrollController.jumpTo(target);
    }
  }

  void _handleIndexBarDrag(double localDy) {
    final box =
        _indexBarKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || box.size.height <= 0) return;
    const letterCount = 27;
    final itemHeight = box.size.height / letterCount;
    var index = (localDy / itemHeight).floor();
    if (index < 0) index = 0;
    if (index >= letterCount) index = letterCount - 1;
    final letter =
        index < 26 ? String.fromCharCode('A'.codeUnitAt(0) + index) : '#';
    if (_lastTouchLetter != letter) {
      _lastTouchLetter = letter;
      // 只做去重与跳转，不 setState，避免拖动时整表重建
      _scrollToKey(letter, animate: false);
    }
  }

  // A-Z 索引栏
  Widget _buildIndexBar() {
    final letters = [
      for (var i = 0; i < 26; i++) String.fromCharCode('A'.codeUnitAt(0) + i),
      '#',
    ];
    return GestureDetector(
      key: _indexBarKey,
      behavior: HitTestBehavior.opaque,
      onVerticalDragStart: (d) => _handleIndexBarDrag(d.localPosition.dy),
      onVerticalDragUpdate: (d) => _handleIndexBarDrag(d.localPosition.dy),
      onVerticalDragEnd: (_) => _lastTouchLetter = null,
      child: Container(
        padding: EdgeInsets.only(right: 6.w),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: .center,
          children: letters.map((letter) {
            final exists = _group.containsKey(letter);
            return GestureDetector(
              onTap: exists ? () => _scrollToKey(letter) : null,
              child: Container(
                padding: EdgeInsets.symmetric(vertical: 1.w),
                child: Text(
                  letter,
                  style: TextStyle(
                    fontSize: 11.sp,
                    color: exists
                        ? AppPalette.of(context).textPrimary
                        : AppPalette.of(context).textHint,
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }

  // 空列表/加载中状态
  Widget _buildEmptyContactState() {
    if (_userContactController.userLoading.value) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: 40.h),
        child: const Center(child: CircularProgressIndicator()),
      );
    }
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 30.h),
      child: ChatBlank(
        msg: '还没有好友\n添加朋友，聊起来吧',
        actionText: '添加朋友',
        onAction: () {
          Navigator.pushNamed(context, RoutePath.addFriend);
        },
      ),
    );
  }

  // 扁平列表行：分组表头或联系人（懒加载）
  Widget _buildContactRow(int index) {
    var g = 0;
    while (g + 1 < _groupRowStart.length && _groupRowStart[g + 1] <= index) {
      g++;
    }
    final key = _groupKeys[g];
    final items = _group[key]!;
    final rowInGroup = index - _groupRowStart[g];
    if (rowInGroup == 0) return _buildGroupHeader(key);
    final contact = items[rowInGroup - 1];
    // 分隔线按展示顺序算：只有最后一个分组的最后一行不画
    final showBorder = !(g == _groupKeys.length - 1 && rowInGroup == items.length);
    return _buildListItem(
      ListItemData(
        userId: contact.contactId,
        isFunction: false,
        rightName: contact.contactName,
        path: RoutePath.contactInfo,
      ),
      showBorder,
    );
  }

  Widget _buildGroupHeader(String key) {
    final palette = AppPalette.of(context);
    return Container(
      width: double.infinity,
      height: _groupHeaderHeight,
      padding: EdgeInsets.symmetric(horizontal: 16.w),
      alignment: Alignment.centerLeft,
      decoration: BoxDecoration(
        color: palette.sectionBg,
        border: Border(bottom: BorderSide(color: palette.divider, width: 0.5)),
      ),
      child: Text(
        key,
        style: TextStyle(
          fontSize: 12.sp,
          color: palette.textHint,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final palette = AppPalette.of(context);
    return Scaffold(
      backgroundColor: palette.surface,
      body: Obx(() {
        final contacts = _userContactController.userList;
        _rebuildGroups(contacts);
        return Stack(
          children: [
            CustomScrollView(
              controller: _scrollController,
              slivers: [
                SliverToBoxAdapter(
                  child: Column(
                    key: _headerKey,
                    children: [
                      PageHeader(
                        title: '通讯录',
                        large: true,
                        showBorder: false,
                      ),
                      _buildFunctionList(),
                      Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: 15.w,
                          vertical: 10.h,
                        ),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            '联系人',
                            style: TextStyle(
                              color: palette.textHint,
                              fontSize: 12.sp,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.4.sp,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (_rowCount == 0)
                  SliverToBoxAdapter(child: _buildEmptyContactState())
                else
                  SliverVariedExtentList(
                    delegate: SliverChildBuilderDelegate(
                      (context, index) => _buildContactRow(index),
                      childCount: _rowCount,
                    ),
                    itemExtentBuilder: (index, _) {
                      if (index >= _rowCount) return null;
                      return _headerRowIndexes.contains(index)
                          ? _groupHeaderHeight
                          : _contactRowHeight;
                    },
                  ),
                SliverToBoxAdapter(child: SizedBox(height: 40.h)),
              ],
            ),
            if (contacts.isNotEmpty && _groupKeys.isNotEmpty)
              Positioned(
                right: 0,
                top: 120.h,
                bottom: 20.h,
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: _buildIndexBar(),
                  ),
                ),
              ),
          ],
        );
      }),
    );
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }
}

// 列表项数据
class ListItemData {
  final String rightName;
  final IconData? leftIcon;
  final String? userId;
  final String path;
  final bool isFunction;

  ListItemData({
    this.leftIcon,
    this.userId,
    required this.rightName,
    required this.path,
    this.isFunction = true,
  });
}
