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
  // 承载白字的填充蓝（白字对比度 5.36:1，满足 AA）
  static const Color primaryFill = Color.fromRGBO(11, 106, 201, 1);
  // 蓝色文字：浅色面用深蓝、深色面用亮蓝（均 ≥4.5:1）
  static const Color linkLight = Color.fromRGBO(11, 106, 201, 1);
  static const Color linkDark = Color.fromRGBO(77, 163, 245, 1);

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
  static const Color textHint = Color.fromRGBO(95, 102, 114, 1);
  static const Color textPrimaryDark = Color.fromRGBO(243, 244, 246, 1);
  static const Color textSecondaryDark = Color.fromRGBO(156, 163, 175, 1);
  static const Color textHintDark = Color.fromRGBO(140, 146, 156, 1);

  // 动作/状态
  static const Color danger = Color.fromRGBO(239, 68, 68, 1);
  // 危险红文字与填充：白字/浅色面均 ≥4.5:1
  static const Color dangerFill = Color.fromRGBO(180, 35, 24, 1);
  static const Color dangerTextLight = Color.fromRGBO(180, 35, 24, 1);
  static const Color dangerTextDark = Color.fromRGBO(248, 113, 113, 1);
  static const Color disabledBg = Color.fromRGBO(241, 243, 246, 1);
  static const Color disabledBgDark = Color.fromRGBO(36, 40, 48, 1);
  static const Color arrowRight = Color.fromRGBO(133, 138, 147, 1);
  // 弹出菜单表面：深色下比内容面亮一档，避免与背景融在一起
  static const Color menuBgDark = Color.fromRGBO(35, 40, 48, 1);
  // 开关关闭态轨道：与白色面/白色滑块均 ≥3:1
  static const Color switchOffLight = Color.fromRGBO(138, 143, 152, 1);
  static const Color switchOffDark = Color.fromRGBO(95, 102, 114, 1);
  // 品牌浅色容器
  static const Color primarySoft = Color.fromRGBO(20, 134, 237, 0.10);
  // 媒体/通话覆盖层：通话与视频预览固定深色场景，统一从这里取色
  static const Color mediaControlBg = Color.fromRGBO(0, 0, 0, 0.4);
  static const Color mediaControlBgSolid = Color.fromRGBO(53, 53, 53, 1);
  static const Color mediaScrim = Color.fromRGBO(0, 0, 0, 0.6);
  static const Color mediaBlack = Colors.black;
  static const Color onMedia = Colors.white;
  static const Color onMediaMuted = Color.fromRGBO(255, 255, 255, 0.54);
  static const Color callAccept = Color.fromRGBO(76, 175, 80, 1);
  static const Color callEnd = Color.fromRGBO(244, 67, 54, 1);
  // 反色文字/图标：主色填充上的白字，以及媒体/深色覆盖层
  static const Color onPrimary = Colors.white;
  static const Color onMediaSecondary = Color.fromRGBO(255, 255, 255, 0.8);
  static const Color onMediaDivider = Color.fromRGBO(255, 255, 255, 0.25);
  // 固定深色浮层：录音面板、气泡菜单、封面占位
  static const Color recordingPanelBg = Color.fromRGBO(28, 31, 38, 0.94);
  static const Color mediaMenuBg = Color.fromRGBO(75, 75, 75, 1);
  static const Color mediaPlaceholder = Color.fromRGBO(87, 87, 87, 1);
  static const Color mediaScrimStrong = Color.fromRGBO(0, 0, 0, 0.8);
  static const Color mediaScrimSoft = Color.fromRGBO(0, 0, 0, 0.45);
  // 二维码必须保持纯白底以便识别
  static const Color qrBackground = Colors.white;
  // 阴影强度 token（页面不直接写黑色透明度）
  static const Color shadowSoft = Colors.black26;
  static const Color shadowMedium = Colors.black38;
  static const Color shadowStrong = Colors.black54;
}

// Material 类型阶：页面统一从 Theme.of(context).textTheme 取角色，不再手写每屏字号。
// 字号映射 DESIGN.md typography（large-title 20 / cover-title 18 / title 16 / list-name 15 / body 15-16 / preview 13 / caption 12 / micro 11）。
TextTheme _appTextTheme(Color primary, Color secondary) {
  TextStyle base(double size, FontWeight weight, {double? height, Color? color}) {
    return TextStyle(
      fontFamily: 'MyInter',
      fontFamilyFallback: const ['MyEmoji'],
      fontSize: size.sp,
      fontWeight: weight,
      height: height,
      color: color ?? primary,
    );
  }

  return TextTheme(
    displayLarge: base(20, FontWeight.w700),
    displayMedium: base(20, FontWeight.w700),
    displaySmall: base(20, FontWeight.w700),
    headlineLarge: base(20, FontWeight.w700),
    headlineMedium: base(20, FontWeight.w700),
    headlineSmall: base(20, FontWeight.w700),
    titleLarge: base(18, FontWeight.w600),
    titleMedium: base(16, FontWeight.w600),
    titleSmall: base(15, FontWeight.w600),
    bodyLarge: base(16, FontWeight.w400, height: 1.35),
    bodyMedium: base(15, FontWeight.w400),
    bodySmall: base(13, FontWeight.w400, color: secondary),
    labelLarge: base(15, FontWeight.w600),
    labelMedium: base(12, FontWeight.w400),
    labelSmall: base(11, FontWeight.w400),
  );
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
  final Color link;
  final Color dangerText;
  final Color menuBg;
  final Color switchOff;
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
    required this.link,
    required this.dangerText,
    required this.menuBg,
    required this.switchOff,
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
    textSecondary: Color.fromRGBO(95, 102, 114, 1),
    textHint: AppColors.textHint,
    disabledBg: AppColors.disabledBg,
    arrowRight: AppColors.arrowRight,
    link: AppColors.linkLight,
    dangerText: AppColors.dangerTextLight,
    menuBg: AppColors.surface,
    switchOff: AppColors.switchOffLight,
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
    link: AppColors.linkDark,
    dangerText: AppColors.dangerTextDark,
    menuBg: AppColors.menuBgDark,
    switchOff: AppColors.switchOffDark,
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

/// 统一列表行最小高度：设置/导航类行共用，避免同类列表出现 49/72dp 混排。
class AppSizes {
  AppSizes._();

  static const double listRowMinHeight = 52;
}

/// 统一的主按钮：胶囊形、主色底、白字，最小高度 48。
/// 登录/注册、聊天发送、创建群、弹层确认、评论提交都用它。
class PrimaryButton extends StatelessWidget {
  final String text;
  final VoidCallback? onPressed;
  final bool busy;
  final double? width;
  final double height;

  const PrimaryButton({
    super.key,
    required this.text,
    required this.onPressed,
    this.busy = false,
    this.width,
    this.height = 48,
  }) : assert(height >= 48, 'PrimaryButton 最小高度 48dp，保证触控热区');

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final enabled = onPressed != null && !busy;
    final disabled = onPressed == null;
    return Semantics(
      button: true,
      label: text,
      excludeSemantics: true,
      onTap: enabled ? onPressed : null,
      child: Material(
        // busy 时保持主色，只有不可点才用禁用底
        color: disabled ? palette.disabledBg : AppColors.primaryFill,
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
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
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
      primaryContainer: AppColors.primarySoft,
      onPrimaryContainer: AppColors.textPrimary,
      secondary: AppColors.primary,
      onSecondary: Colors.white,
      secondaryContainer: AppColors.primarySoft,
      onSecondaryContainer: AppColors.textPrimary,
      tertiary: AppColors.primary,
      onTertiary: Colors.white,
      surface: AppColors.surface,
      onSurface: AppColors.textPrimary,
      onSurfaceVariant: AppColors.textHint,
      surfaceContainerLowest: Colors.white,
      surfaceContainerLow: AppColors.surface,
      surfaceContainer: AppColors.surface,
      surfaceContainerHigh: AppColors.pageBg,
      surfaceContainerHighest: AppColors.inputBg,
      error: AppColors.danger,
      onError: Colors.white,
      errorContainer: Color.fromRGBO(239, 68, 68, 0.12),
      onErrorContainer: AppColors.dangerFill,
      outline: AppColors.divider,
      outlineVariant: AppColors.divider,
      inverseSurface: AppColors.textPrimary,
      onInverseSurface: AppColors.surface,
      inversePrimary: AppColors.linkLight,
      scrim: Colors.black,
    ),
    textSelectionTheme: const TextSelectionThemeData(
      selectionColor: Color.fromRGBO(20, 134, 237, 0.30),
      selectionHandleColor: AppColors.primary,
      cursorColor: AppColors.primary,
    ),
    textTheme: _appTextTheme(AppColors.textPrimary, AppColors.textHint),
    appBarTheme: const AppBarTheme(surfaceTintColor: Colors.transparent),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.disabled)
            ? Colors.white70
            : Colors.white,
      ),
      trackColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) {
          return AppColors.switchOffLight.withValues(alpha: 0.4);
        }
        return states.contains(WidgetState.selected)
            ? AppColors.primary
            : AppColors.switchOffLight;
      }),
      trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
    ),
    // 页面转场使用平台默认（Android 为 Material / Predictive Back），不再套用 iOS 转场
  );
}

ThemeData buildDarkTheme() {
  return ThemeData(
    brightness: Brightness.dark,
    scaffoldBackgroundColor: AppColors.pageBgDark,
    colorScheme: const ColorScheme.dark(
      primary: AppColors.primary,
      onPrimary: Colors.white,
      primaryContainer: Color.fromRGBO(20, 134, 237, 0.22),
      onPrimaryContainer: AppColors.textPrimaryDark,
      secondary: AppColors.primary,
      onSecondary: Colors.white,
      secondaryContainer: Color.fromRGBO(20, 134, 237, 0.22),
      onSecondaryContainer: AppColors.textPrimaryDark,
      tertiary: AppColors.primary,
      onTertiary: Colors.white,
      surface: AppColors.surfaceDark,
      onSurface: AppColors.textPrimaryDark,
      onSurfaceVariant: AppColors.textSecondaryDark,
      surfaceContainerLowest: AppColors.pageBgDark,
      surfaceContainerLow: AppColors.surfaceDark,
      surfaceContainer: AppColors.surfaceDark,
      surfaceContainerHigh: AppColors.inputBgDark,
      surfaceContainerHighest: AppColors.inputBgDark,
      error: AppColors.danger,
      onError: Colors.white,
      errorContainer: Color.fromRGBO(248, 113, 113, 0.18),
      onErrorContainer: AppColors.dangerTextDark,
      outline: AppColors.dividerDark,
      outlineVariant: AppColors.dividerDark,
      inverseSurface: AppColors.textPrimaryDark,
      onInverseSurface: AppColors.surfaceDark,
      inversePrimary: AppColors.linkDark,
      scrim: Colors.black,
    ),
    textSelectionTheme: const TextSelectionThemeData(
      selectionColor: Color.fromRGBO(20, 134, 237, 0.35),
      selectionHandleColor: AppColors.primary,
      cursorColor: AppColors.primary,
    ),
    textTheme: _appTextTheme(
      AppColors.textPrimaryDark,
      AppColors.textSecondaryDark,
    ),
    appBarTheme: const AppBarTheme(surfaceTintColor: Colors.transparent),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.disabled)
            ? Colors.white70
            : Colors.white,
      ),
      trackColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) {
          return AppColors.switchOffDark.withValues(alpha: 0.4);
        }
        return states.contains(WidgetState.selected)
            ? AppColors.primary
            : AppColors.switchOffDark;
      }),
      trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
    ),
    // 页面转场使用平台默认（Android 为 Material / Predictive Back），不再套用 iOS 转场
  );
}
