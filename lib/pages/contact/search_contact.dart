import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:zchat/api/contact.dart';
import 'package:zchat/common/constants.dart';
import 'package:zchat/common/icon.dart';
import 'package:zchat/common/toast.dart';
import 'package:zchat/widgets/ink_click.dart';
import 'package:zchat/theme/app_theme.dart';

// 搜索好友(用户/群聊)
class SearchContactPage extends StatefulWidget {
  const SearchContactPage({super.key});

  @override
  State<SearchContactPage> createState() => _SearchContactPageState();
}

class _SearchContactPageState extends State<SearchContactPage> {
  // 要搜索的内容
  String _searchText = '';
  // 搜索框控制器
  final _searchController = TextEditingController();

  // 搜索
  Future<void> _search() async {
    // 搜索内容不能为空
    if (_searchText.isEmpty) {
      return ToastUtils.showGlobalToast(msg: '搜索内容不能为空');
    }
    try {
      // 搜索
      final exists = await searchContactExistApi(_searchText);
      if (!mounted) return;
      if (!exists) {
        return ToastUtils.showGlobalToast(msg: '用户/群组不存在');
      }
      Navigator.pushNamed(
        context,
        RoutePath.contactInfo,
        arguments: {'contactId': _searchText},
      );
    } catch (_) {
      // request.dart 已弹提示
    }
  }

  // 搜索框
  Widget _buildSearch(AppPalette palette) {
    return Padding(
      padding: EdgeInsetsGeometry.symmetric(horizontal: 12.w),
      child: Row(
        spacing: 8.w,
        children: [
          Expanded(
            child: Container(
              height: 48.h,
              decoration: BoxDecoration(
                color: palette.inputBg,
                borderRadius: BorderRadius.circular(24.r),
              ),
              child: TextField(
                onChanged: (value) {
                  setState(() {
                    _searchText = value;
                  });
                },
                onSubmitted: (value) {
                  _search();
                },
                autofocus: true,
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
                  hintText: '搜索 邮箱 / 用户名 / 群号',
                  hintStyle: Theme.of(context).textTheme.bodyMedium!.copyWith(
                    color: palette.textHint,
                  ),
                ),
              ),
            ),
          ),
          Semantics(
            button: true,
            label: '取消',
            excludeSemantics: true,
            onTap: () {
              FocusScope.of(context).unfocus();
              Navigator.pop(context);
            },
            child: TextButton(
              onPressed: () {
                // 隐藏软键盘
                FocusScope.of(context).unfocus();
                Navigator.pop(context);
              },
              style: TextButton.styleFrom(
                minimumSize: Size(48.w, 48.h),
                padding: EdgeInsets.symmetric(horizontal: 6.w),
                foregroundColor: palette.link,
              ),
              child: const Text('取消'),
            ),
          ),
        ],
      ),
    );
  }

  void _clearSearch() {
    setState(() {
      _searchText = '';
      _searchController.clear();
    });
  }

  // 搜索内容
  Widget _buildSearchContent() {
    final palette = AppPalette.of(context);
    return Container(
      width: double.infinity,
      padding: EdgeInsetsGeometry.symmetric(horizontal: 16.w, vertical: 12.h),
      child: Row(
        spacing: 12.w,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 40.w,
            height: 40.w,
            decoration: BoxDecoration(
              color: palette.iconBg,
              borderRadius: BorderRadius.circular(AppRadius.md.w),
            ),
            child: Icon(MyIcon.newFriend, size: 22.w, color: AppColors.primary),
          ),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: '搜索：', style: TextStyle(color: palette.textSecondary)),
                  TextSpan(
                    text: _searchText,
                    style: TextStyle(
                      color: palette.link,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                  color: palette.textPrimary,
                ),
              ),
              maxLines: 1,
              overflow: .ellipsis,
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
      backgroundColor: palette.sectionBg,
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: palette.overlay,
        child: SafeArea(
          child: Column(
            spacing: 8.h,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(height: 4.h),
              _buildSearch(palette),
              if (_searchText.isNotEmpty)
                InkClick(
                  onTap: _search,
                  backgroundColor: palette.surface,
                  child: _buildSearchContent(),
                ),
              Expanded(
                // 点空白只收起键盘，不退出搜索页；退出用右侧"取消"按钮
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    FocusScope.of(context).unfocus();
                  },
                  child: const SizedBox(
                    width: double.infinity,
                    height: double.infinity,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }
}
