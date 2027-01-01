import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:zchat/theme/app_theme.dart';

// 48dp 字母定位面板：只列出实际存在的分组
Future<void> showContactAlphabetSheet(
  BuildContext context, {
  required List<String> letters,
  required ValueChanged<String> onSelect,
}) async {
  if (letters.isEmpty) return;
  final palette = AppPalette.of(context);
  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: palette.surface,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(AppRadius.lg.r),
      ),
    ),
    builder: (ctx) {
      return SizedBox(
        width: double.infinity,
        child: SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(16.w, 16.h, 16.w, 20.h),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '按字母快速定位',
                  style: Theme.of(context).textTheme.titleSmall!.copyWith(
                    color: palette.textPrimary,
                  ),
                ),
                SizedBox(height: 12.h),
                Wrap(
                  spacing: 8.w,
                  runSpacing: 8.h,
                  children: [
                    for (final letter in letters)
                      Semantics(
                        button: true,
                        label: '字母 $letter',
                        excludeSemantics: true,
                        onTap: () {
                          Navigator.pop(ctx);
                          onSelect(letter);
                        },
                        child: InkWell(
                          borderRadius: BorderRadius.circular(8.r),
                          onTap: () {
                            Navigator.pop(ctx);
                            onSelect(letter);
                          },
                          child: Container(
                            width: 48.w,
                            height: 48.w,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: palette.inputBg,
                              borderRadius: BorderRadius.circular(8.r),
                            ),
                            child: Text(
                              letter,
                              style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                                color: palette.textPrimary,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

// 通讯录 A–Z 索引：只画实际存在的分组；点按或拖动直接定位（读屏通过 AZ 按钮打开字母面板）
class ContactIndexRail extends StatelessWidget {
  final List<String> letters;
  final ValueChanged<String> onSelect;

  const ContactIndexRail({
    super.key,
    required this.letters,
    required this.onSelect,
  });

  String? _letterAt(double dy, double height) {
    if (letters.isEmpty || height <= 0) return null;
    final index = (dy / height * letters.length)
        .floor()
        .clamp(0, letters.length - 1);
    return letters[index];
  }

  void _drag(BuildContext context, double dy) {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null) return;
    final letter = _letterAt(dy, box.size.height);
    if (letter != null) onSelect(letter);
  }

  @override
  Widget build(BuildContext context) {
    if (letters.isEmpty) return const SizedBox.shrink();
    final palette = AppPalette.of(context);
    return Semantics(
      button: true,
      label: '按字母快速定位',
      excludeSemantics: true,
      onTap: () => showContactAlphabetSheet(
        context,
        letters: letters,
        onSelect: onSelect,
      ),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: (d) => _drag(context, d.localPosition.dy),
        onVerticalDragStart: (d) => _drag(context, d.localPosition.dy),
        onVerticalDragUpdate: (d) => _drag(context, d.localPosition.dy),
        child: SizedBox(
          width: 48.w,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final letter in letters)
                Padding(
                  padding: EdgeInsets.symmetric(vertical: 3.w),
                  child: Text(
                    letter,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.labelMedium!.copyWith(
                      color: palette.textPrimary,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
