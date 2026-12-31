import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:zchat/common/icon.dart';
import 'package:zchat/common/constants.dart';
import 'package:zchat/widgets/ink_click.dart';
import 'package:zchat/widgets/page_header.dart';
import 'package:zchat/theme/app_theme.dart';

// 发现
class DiscoverPage extends StatefulWidget {
  const DiscoverPage({super.key});

  @override
  State<DiscoverPage> createState() => _DiscoverPageState();
}

class _DiscoverPageState extends State<DiscoverPage> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;


  // 统一的功能行：图标 + 名称 + 右箭头
  Widget _buildRow({
    required Widget icon,
    required String title,
    required VoidCallback onTap,
    bool showBorder = false,
  }) {
    return Builder(
      builder: (context) {
        final palette = AppPalette.of(context);
        return Semantics(
          button: true,
          label: title,
          child: InkClick(
            backgroundColor: palette.surface,
            onTap: onTap,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 16.w),
              child: Row(
                children: [
                  icon,
                  SizedBox(width: 12.w),
                  Expanded(
                    child: Container(
                      height: 56.h,
                      alignment: Alignment.centerLeft,
                      decoration: BoxDecoration(
                        border: showBorder
                            ? Border(
                                bottom: BorderSide(
                                  color: palette.divider,
                                  width: 0.5,
                                ),
                              )
                            : null,
                      ),
                      child: Text(
                        title,
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: 15.sp,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                  Icon(
                    MyIcon.arrowRight,
                    color: palette.arrowRight,
                    size: 15.w,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  // 朋友圈
  Widget _buildMoments() {
    return _buildRow(
      icon: Image.asset(
        'lib/assets/images/moments.png',
        width: 20.w,
        height: 20.w,
      ),
      title: '朋友圈',
      showBorder: true,
      onTap: () {
        Navigator.pushNamed(context, RoutePath.moments);
      },
    );
  }

  // 扫一扫
  Widget _buildScan() {
    return _buildRow(
      icon: Icon(MyIcon.scan, size: 20.w, color: AppColors.primary),
      title: '扫一扫',
      onTap: () {
        Navigator.pushNamed(context, RoutePath.scan);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final palette = AppPalette.of(context);
    return Scaffold(
      backgroundColor: palette.sectionBg,
      body: Column(
        children: [
          PageHeader(
            title: '发现',
            large: true,
            showBorder: false,
          ),
          SizedBox(height: 8.h),
          _buildMoments(),
          SizedBox(height: 8.h),
          _buildScan(),
        ],
      ),
    );
  }
}
