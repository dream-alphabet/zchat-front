import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

/// 设计 token（见 front/DESIGN.md）：颜色、圆角、统一主按钮。
/// 页面里的颜色都从这里取，避免各页面各写一套十六进制。
/// 颜色按明暗取：AppPalette.of(context).surface / pageBg 等。
class AppColors {
  AppColors._();

  // 主强调色
  static const Color primary = Color.fromRGBO(20, 134, 237, 1);

  // 浅色：页面与内容面（浅冷灰壳 + 纯白内容）
  static const Color pageBg = Color.fromRGBO(245, 246, 248, 1);
  static const Color surface = Colors.white;
  static const Color chrome = Colors.white;
  static const Color inputBg = Color.fromRGBO(241, 243, 246, 1);
  static const Color divider = Color.fromRGBO(229, 231, 235, 1);
  static const Color bubbleOther = Color.fromRGBO(241, 243, 246, 1);
  static const Color pinnedRow = Color.fromRGBO(243, 245, 248, 1);
  static const Color sectionBg = Color.fromRGBO(245, 246, 248, 1);
  static const Color iconBg = Color.fromRGBO(232, 241, 252, 1);

  // 深色：页面与内容面
  static const Color pageBgDark = Color.fromRGBO(11, 13, 16, 1);
  static const Color surfaceDark = Color.fromRGBO(20, 23, 28, 1);
  static const Color chromeDark = Color.fromRGBO(20, 23, 28, 1);
  static const Color inputBgDark = Color.fromRGBO(32, 36, 43, 1);
  static const Color dividerDark = Color.fromRGBO(38, 42, 49, 1);
  static const Color bubbleOtherDark = Color.fromRGBO(32, 36, 43, 1);
  static const Color pinnedRowDark = Color.fromRGBO(24, 27, 33, 1);
  static const Color sectionBgDark = Color.fromRGBO(15, 17, 21, 1);
  static const Color iconBgDark = Color.fromRGBO(26, 40, 58, 1);

  // 文字
  static const Color textPrimary = Color.fromRGBO(14, 17, 22, 1);
  static const Color textHint = Color.fromRGBO(107, 114, 128, 1);
  static const Color textPrimaryDark = Color.fromRGBO(243, 244, 246, 1);
  static const Color textSecondaryDark = Color.fromRGBO(156, 163, 175, 1);
  static const Color textHintDark = Color.fromRGBO(140, 146, 156, 1);

  // 动作/状态
  static const Color danger = Color.fromRGBO(239, 68, 68, 1);
  static const Color disabledBg = Color.fromRGBO(241, 243, 246, 1);
  static const Color disabledBgDark = Color.fromRGBO(36, 40, 48, 1);
  static const Color arrowRight = Color.fromRGBO(179, 179, 179, 1);
}

/// 按当前明暗方案解析出的颜色集合，页面里用 `AppPalette.of(context).xxx`。
class AppPalette {
  final Color pageBg;
  final Color surface;
  final Color chrome;
  final Color inputBg;
  final Color divider;
  final Color bubbleOther;
  final Color pinnedRow;
  final Color sectionBg;
  final Color iconBg;
  final Color textPrimary;
  final Color textSecondary;
  final Color textHint;
  final Color disabledBg;
  final Color arrowRight;
  final Brightness brightness;

  const AppPalette._({
    required this.pageBg,
    required this.surface,
    required this.chrome,
    required this.inputBg,
    required this.divider,
    required this.bubbleOther,
    required this.pinnedRow,
    required this.sectionBg,
    required this.iconBg,
    required this.textPrimary,
    required this.textSecondary,
    required this.textHint,
    required this.disabledBg,
    required this.arrowRight,
    required this.brightness,
  });

  static const _light = AppPalette._(
    pageBg: AppColors.pageBg,
    surface: AppColors.surface,
    chrome: AppColors.chrome,
    inputBg: AppColors.inputBg,
    divider: AppColors.divider,
    bubbleOther: AppColors.bubbleOther,
    pinnedRow: AppColors.pinnedRow,
    sectionBg: AppColors.sectionBg,
    iconBg: AppColors.iconBg,
    textPrimary: AppColors.textPrimary,
    textSecondary: Color.fromRGBO(107, 114, 128, 1),
    textHint: AppColors.textHint,
    disabledBg: AppColors.disabledBg,
    arrowRight: AppColors.arrowRight,
    brightness: Brightness.light,
  );

  static const _dark = AppPalette._(
    pageBg: AppColors.pageBgDark,
    surface: AppColors.surfaceDark,
    chrome: AppColors.chromeDark,
    inputBg: AppColors.inputBgDark,
    divider: AppColors.dividerDark,
    bubbleOther: AppColors.bubbleOtherDark,
    pinnedRow: AppColors.pinnedRowDark,
    sectionBg: AppColors.sectionBgDark,
    iconBg: AppColors.iconBgDark,
    textPrimary: AppColors.textPrimaryDark,
    textSecondary: AppColors.textSecondaryDark,
    textHint: AppColors.textHintDark,
    disabledBg: AppColors.disabledBgDark,
    arrowRight: AppColors.textSecondaryDark,
    brightness: Brightness.dark,
  );

  static AppPalette of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? _dark : _light;

  bool get isDark => brightness == Brightness.dark;

  SystemUiOverlayStyle get overlay => SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarBrightness: brightness,
        statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
        systemNavigationBarColor: chrome,
        systemNavigationBarIconBrightness:
            isDark ? Brightness.light : Brightness.dark,
      );
}

/// 统一的基础圆角：卡片/按钮/输入框 8px，小圆角 4px。
class AppRadius {
  AppRadius._();

  static const double sm = 4;
  static const double md = 8;
  static const double lg = 12;
  static const double bubble = 16;
  static const double pill = 24;
}

/// 统一的主按钮：胶囊形、主色底、白字，最小高度 44。
/// 登录/注册、聊天发送、创建群、弹层确认、评论提交都用它。
class PrimaryButton extends StatelessWidget {
  final String text;
  final VoidCallback? onPressed;
  final bool busy;
  final double? width;
  final double height;
  final double fontSize;

  const PrimaryButton({
    super.key,
    required this.text,
    required this.onPressed,
    this.busy = false,
    this.width,
    this.height = 44,
    this.fontSize = 16,
  });

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final enabled = onPressed != null && !busy;
    return Semantics(
      button: true,
      label: text,
      child: Material(
        color: enabled ? AppColors.primary : palette.disabledBg,
        borderRadius: BorderRadius.circular(AppRadius.pill.w),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.pill.w),
          onTap: enabled ? onPressed : null,
          child: Container(
            width: width,
            height: height.h,
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Text(
                    text,
                    style: TextStyle(
                      fontSize: fontSize.sp,
                      fontWeight: FontWeight.w600,
                      color: enabled ? Colors.white : palette.textHint,
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

/// 浅色/深色主题：让 Material 默认控件（对话框、弹出菜单、SnackBar、输入框选区）
/// 跟随 AppColors，而不是各页面写死白色。
ThemeData buildLightTheme() {
  return ThemeData(
    brightness: Brightness.light,
    scaffoldBackgroundColor: AppColors.pageBg,
    colorScheme: const ColorScheme.light(
      primary: AppColors.primary,
      onPrimary: Colors.white,
      surface: AppColors.surface,
      onSurface: AppColors.textPrimary,
      error: AppColors.danger,
      outline: AppColors.divider,
    ),
    textSelectionTheme: const TextSelectionThemeData(
      selectionColor: Color.fromRGBO(20, 134, 237, 0.30),
      selectionHandleColor: AppColors.primary,
      cursorColor: AppColors.primary,
    ),
    textTheme: TextTheme(
      // 字体回退链：正文 Inter + NotoColorEmoji
      bodyMedium: TextStyle(
        fontFamily: 'MyInter',
        fontFamilyFallback: ['MyEmoji'],
        fontSize: 16.sp,
      ),
    ),
    appBarTheme: const AppBarTheme(surfaceTintColor: Colors.transparent),
    pageTransitionsTheme: PageTransitionsTheme(
      builders: {
        TargetPlatform.android: CupertinoPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
      },
    ),
  );
}

ThemeData buildDarkTheme() {
  return ThemeData(
    brightness: Brightness.dark,
    scaffoldBackgroundColor: AppColors.pageBgDark,
    colorScheme: const ColorScheme.dark(
      primary: AppColors.primary,
      onPrimary: Colors.white,
      surface: AppColors.surfaceDark,
      onSurface: AppColors.textPrimaryDark,
      error: AppColors.danger,
      outline: AppColors.dividerDark,
    ),
    textSelectionTheme: const TextSelectionThemeData(
      selectionColor: Color.fromRGBO(20, 134, 237, 0.35),
      selectionHandleColor: AppColors.primary,
      cursorColor: AppColors.primary,
    ),
    textTheme: TextTheme(
      bodyMedium: TextStyle(
        fontFamily: 'MyInter',
        fontFamilyFallback: ['MyEmoji'],
        fontSize: 16.sp,
        color: AppColors.textPrimaryDark,
      ),
    ),
    appBarTheme: const AppBarTheme(surfaceTintColor: Colors.transparent),
    pageTransitionsTheme: PageTransitionsTheme(
      builders: {
        TargetPlatform.android: CupertinoPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
      },
    ),
  );
}
