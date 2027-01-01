import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import 'package:zchat/api/contact.dart';
import 'package:zchat/api/group.dart';
import 'package:zchat/common/toast.dart';
import 'package:zchat/common/utils.dart';
import 'package:zchat/model/contact.dart';
import 'package:zchat/model/enums/contact.dart';
import 'package:zchat/stores/contact.dart';
import 'package:zchat/widgets/contact_avatar.dart';
import 'package:zchat/widgets/contact_index_rail.dart';
import 'package:zchat/widgets/highlight_text.dart';
import 'package:zchat/widgets/ink_click.dart';
import 'package:zchat/widgets/page_header.dart';
import 'package:zchat/theme/app_theme.dart';

// 联系人选择
class ContactSelectPage extends StatefulWidget {
  // 选中联系人事件
  final Future<bool> Function(UserContactRes contact)? onSelect;

  const ContactSelectPage({super.key, this.onSelect});

  @override
  State<ContactSelectPage> createState() => _ContactSelectPageState();
}

class _ContactSelectPageState extends State<ContactSelectPage> {
  // 要搜索的内容
  String _searchText = '';
  // 搜索结果
  List<UserContactRes> _searchResult = [];
  // 要查找的联系人类型(默认为好友)
  int? _contactType = UserContactTypeEnum.user;
  // 搜索框控制器
  final _searchController = TextEditingController();
  // 联系人store
  final _contactStore = Get.find<UserContactController>();
  // 联系人分组数据
  Map<String, List<UserContactRes>> _group = {};
  // 排序后的分组 Key 列表
  List<String> _groupKeys = [];
  // 分组表头与联系人行固定高度，索引栏按偏移跳转，不依赖懒加载列表里的 GlobalKey
  double get _groupHeaderHeight => 28.h;
  double get _contactRowHeight => 60.h;
  final _scrollController = ScrollController();
  // 防抖工具类
  final _debouncer = Debouncer(timeout: Duration(milliseconds: 300));
  // 是否是查询群聊成员
  bool _isSearchGroupMember = false;
  // 群聊id
  String _groupId = '';
  // 是否是多选模式
  bool _multiSelect = false;
  // 多选模式中已选中的联系人ID集合
  final Set<String> _selectedIds = {};

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      List<UserContactRes> contactList = [..._contactStore.userList];
      if (ModalRoute.of(context) != null) {
        final params =
            ModalRoute.of(context)!.settings.arguments as Map<String, dynamic>?;
        // 如果是查找群成员
        if (params != null && params['groupId'] != null) {
          contactList = params['contactList'];
          _groupId = params['groupId'];
          _isSearchGroupMember = true;
        }
        // 如果是查找所有
        if (params != null && params['searchAll'] == true) {
          _contactType = null;
          // 拼接群聊列表
          contactList.addAll(_contactStore.groupList);
        }
        // 多选模式
        if (params != null && params['multiSelect'] == true) {
          _multiSelect = true;
          final preSelected = params['selectedIds'] as List<String>?;
          if (preSelected != null) {
            _selectedIds.addAll(preSelected);
          }
        }
      }
      // 初始化
      _group = getGroupedContacts(contactList);
      _groupKeys = _group.keys.toList();
      setState(() {});
    });
  }

  // 搜索请求序号，防止旧请求返回后覆盖新关键字结果
  int _searchSeq = 0;

  // 搜索联系人
  void _searchContact() async {
    // 关键词不能为空
    if (_searchText.trim().isEmpty) {
      return ToastUtils.showGlobalToast(msg: '搜索内容不能为空');
    }
    // 搜索关键词
    final keywords = _searchText.trim();
    final seq = ++_searchSeq;
    try {
      List<UserContactRes> result;
      if (_isSearchGroupMember) {
        // 搜索群成员
        result = await searchGroupMemberApi(_groupId, keywords);
      } else {
        result = await searchContactApi(
          SearchContactReq(keywords: keywords, contactType: _contactType),
        );
      }
      if (!mounted || seq != _searchSeq || keywords != _searchText.trim()) {
        return;
      }
      setState(() => _searchResult = result);
    } catch (_) {
      // request.dart 已弹提示
    }
  }

  // 构建搜索框（胶囊搜索框，跟随明暗主题）
  Widget _buildSearch(AppPalette palette) {
    return Padding(
      padding: EdgeInsets.only(bottom: 10.h, left: 16.w, right: 16.w, top: 4.h),
      child: Container(
        height: 48.h,
        decoration: BoxDecoration(
          color: palette.inputBg,
          borderRadius: BorderRadius.circular(24.r),
        ),
        child: TextField(
        onChanged: (value) {
          setState(() => _searchText = value);
          // 使用防抖来调用工具方法
          _debouncer.run(() {
            if (_searchText.trim().isNotEmpty) {
              _searchContact();
            } else {
              // 清空搜索结果
              setState(() {
                _searchResult = [];
              });
            }
          });
        },
        onSubmitted: (value) {
          _searchContact();
        },
        autofocus: false,
        controller: _searchController,
        textInputAction: TextInputAction.search,
        style: Theme.of(context).textTheme.bodyMedium!.copyWith(
          color: palette.textPrimary,
        ),
        decoration: InputDecoration(
          isDense: true,
          border: InputBorder.none,
          filled: false,
          prefixIcon: Icon(
            Icons.search_outlined,
            size: 20.w,
            color: palette.textHint,
          ),
          prefixIconConstraints: BoxConstraints(minWidth: 48.w, minHeight: 48.h),
          suffixIcon: _searchText.isNotEmpty
              ? Semantics(
                  button: true,
                  label: '清空搜索',
                  excludeSemantics: true,
                  onTap: _clearSearch,
                  child: InkWell(
                    onTap: _clearSearch,
                    child: SizedBox(
                      width: 48.w,
                      height: 48.h,
                      child: Icon(
                        Icons.cancel,
                        size: 18.w,
                        color: palette.textHint,
                      ),
                    ),
                  ),
                )
              : null,
          suffixIconConstraints: BoxConstraints(minWidth: 48.w, minHeight: 48.h),
          contentPadding: EdgeInsets.symmetric(horizontal: 4.w, vertical: 12.h),
          hintText: '搜索联系人',
          hintStyle: Theme.of(context).textTheme.bodyMedium!.copyWith(
            color: palette.textHint,
          ),
        ),
        ),
      ),
    );
  }

  void _clearSearch() {
    setState(() {
      _searchText = '';
      _searchSeq++;
      _searchController.clear();
      _searchResult.clear();
    });
  }

  // 构建联系人显示名称(搜索高亮用)
  // 备注非空时显示"备注(原始名称)"，备注与原始名称相同(机器人等)时只显示一个
  String _buildContactDisplayName(UserContactRes data) {
    final originName = data.originName;
    if (data.remark == null || data.remark!.isEmpty) {
      return originName ?? '';
    }
    if (originName == null || originName.isEmpty || originName == data.remark) {
      return data.remark!;
    }
    return '$data.remark($originName)';
  }

  // 联系人展示/选择用 id：群成员记录里 userId 是成员 id，contactId 是群 id
  String _contactKey(UserContactRes data) =>
      _isSearchGroupMember ? data.userId : data.contactId;

  // 构建联系人列表项
  Widget _buildContactItem(
    UserContactRes data, {
    List<HighlightRange>? highlightRanges,
    bool showCheckbox = false,
  }) {
    final key = _contactKey(data);
    final isSelected = _selectedIds.contains(key);
    final palette = AppPalette.of(context);
    final displayName = _buildContactDisplayName(data);

    Future<void> handleTap() async {
      if (showCheckbox) {
        // 多选模式：切换选中状态
        setState(() {
          if (isSelected) {
            _selectedIds.remove(key);
          } else {
            _selectedIds.add(key);
          }
        });
        return;
      }
      // 单选模式：保持原有逻辑
      if (widget.onSelect != null) {
        final shouldPop = await widget.onSelect!(data);
        if (shouldPop) {
          Navigator.pop(context, key);
        }
      } else {
        Navigator.pop(context, data);
      }
    }

    return Semantics(
      button: true,
      selected: showCheckbox ? isSelected : null,
      label: displayName,
      excludeSemantics: true,
      onTap: handleTap,
      child: InkClick(
        backgroundColor: palette.surface,
        onTap: handleTap,
        child: Padding(
        // 右侧给 A–Z 索引留出空间，复选框与文字不被轨道压住
        padding: EdgeInsets.only(left: 16.w, right: 48.w),
        child: Row(
          spacing: 12.w,
          children: [
            ContactAvatar(contactId: key, size: 44),
            Expanded(
              child: Container(
                height: 60.h,
                alignment: Alignment.centerLeft,
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(
                      color: palette.divider,
                      width: 0.5,
                    ),
                  ),
                ),
                child: highlightRanges != null && highlightRanges.isNotEmpty
                    ? HighlightText(
                        text: displayName,
                        normalStyle: Theme.of(context).textTheme.bodyMedium!.copyWith(
                          color: palette.textPrimary,
                          fontWeight: FontWeight.w500,
                        ),
                        highlightStyle: Theme.of(context).textTheme.titleSmall!.copyWith(
                          color: palette.link,
                        ),
                        ranges: highlightRanges,
                      )
                    : Text(
                        data.contactName,
                        style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                          color: palette.textPrimary,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
              ),
            ),
            // 多选模式显示复选框
            if (showCheckbox)
              Padding(
                padding: EdgeInsets.only(right: 16.w),
                child: Icon(
                  isSelected
                      ? Icons.check_circle
                      : Icons.radio_button_unchecked,
                  color: isSelected ? AppColors.primary : palette.arrowRight,
                  size: 22.w,
                ),
              ),
          ],
        ),
        ),
      ),
    );
  }

  // 构建分组表头
  Widget _buildGroupHeader(String key) {
    final palette = AppPalette.of(context);
    return Container(
      height: _groupHeaderHeight,
      width: double.infinity,
      color: palette.sectionBg,
      padding: EdgeInsets.symmetric(horizontal: 16.w),
      alignment: Alignment.centerLeft,
      child: Text(
        key,
        style: Theme.of(context).textTheme.labelMedium!.copyWith(
          color: palette.textHint,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  // 构建联系人列表
  Widget _buildContactList() {
    final entries = <Object>[];
    for (final key in _groupKeys) {
      entries.add(key);
      entries.addAll(_group[key]!);
    }
    return CustomScrollView(
      controller: _scrollController,
      slivers: [
        SliverList.builder(
          itemCount: entries.length,
          itemBuilder: (context, index) {
            final entry = entries[index];
            if (entry is String) return _buildGroupHeader(entry);
            return _buildContactItem(
              entry as UserContactRes,
              showCheckbox: _multiSelect,
            );
          },
        ),
        SliverToBoxAdapter(child: SizedBox(height: 24.h)),
      ],
    );
  }

  // 滚动到指定字母的位置
  void _scrollToKey(String letter) {
    final groupIndex = _groupKeys.indexOf(letter);
    if (groupIndex < 0 || !_scrollController.hasClients) return;
    var rowsBefore = 0;
    for (var i = 0; i < groupIndex; i++) {
      rowsBefore += _group[_groupKeys[i]]!.length;
    }
    final offset =
        groupIndex * _groupHeaderHeight + rowsBefore * _contactRowHeight;
    final target = offset
        .clamp(0.0, _scrollController.position.maxScrollExtent)
        .toDouble();
    _scrollController.animateTo(
      target,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
    );
  }

  // 构建搜索结果区域
  Widget _buildSearchResults() {
    final keyword = _searchText.trim();
    return ListView.builder(
      itemCount: _searchResult.length,
      itemBuilder: (context, index) {
        final item = _searchResult[index];
        final ranges = HighlightHelper.computeHighlightRanges(
          _buildContactDisplayName(item),
          keyword,
        );
        return _buildContactItem(
          item,
          highlightRanges: ranges,
          showCheckbox: _multiSelect,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return Scaffold(
      resizeToAvoidBottomInset: true,
      backgroundColor: palette.surface,
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: palette.overlay,
        child: SafeArea(
          child: Column(
            children: [
              PageHeader(
                title: '选择联系人',
                showRightIcon: _multiSelect,
                showLeftBackIcon: true,
                showBorder: true,
                rightIconList: _multiSelect
                    ? [
                        Semantics(
                          button: _selectedIds.isNotEmpty,
                          label: '完成',
                          excludeSemantics: true,
                          onTap: _selectedIds.isEmpty
                              ? null
                              : () =>
                                    Navigator.pop(context, _selectedIds.toList()),
                          child: TextButton(
                            onPressed: _selectedIds.isEmpty
                                ? null
                                : () => Navigator.pop(context, _selectedIds.toList()),
                            style: TextButton.styleFrom(
                              minimumSize: Size(48.w, 48.h),
                              padding: EdgeInsets.symmetric(horizontal: 10.w),
                              foregroundColor: palette.link,
                              disabledForegroundColor: palette.textHint,
                            ),
                            child: Text(
                              '完成${_selectedIds.isNotEmpty ? '(${_selectedIds.length})' : ''}',
                            ),
                          ),
                        ),
                      ]
                    : [],
              ),
              _buildSearch(palette),
              Expanded(
                child: _searchText.trim().isEmpty
                    ? Stack(
                        children: [
                          _buildContactList(),
                          Positioned(
                            right: 0,
                            top: 0,
                            bottom: 0,
                            child: Center(
                              child: ContactIndexRail(
                                letters: _groupKeys,
                                onSelect: _scrollToKey,
                              ),
                            ),
                          ),
                        ],
                      )
                    : _buildSearchResults(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _debouncer.dispose();
    _scrollController.dispose();
    super.dispose();
  }
}
