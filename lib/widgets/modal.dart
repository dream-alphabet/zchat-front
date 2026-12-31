import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:image_picker/image_picker.dart';
import 'package:zchat/model/contact.dart';
import 'package:zchat/widgets/contact_avatar.dart';
import 'package:zchat/widgets/ink_click.dart';
import 'package:zchat/theme/app_theme.dart';

// 个人卡片组件
class PersonCard extends StatelessWidget {
  final PersonCardData contact;
  final String type;

  const PersonCard({super.key, required this.contact, required this.type});

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return Container(
      width: 250.w,
      padding: .all(12.w),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: .circular(AppRadius.bubble.r),
        border: Border.all(color: palette.divider),
      ),
      child: Column(
        crossAxisAlignment: .start,
        spacing: 10.w,
        children: [
          Row(
            spacing: 10.w,
            children: [
              ContactAvatar(contactId: contact.contactId, shape: .rectangle),
              Expanded(
                child: Text(
                  contact.contactName,
                  style: TextStyle(
                    fontSize: 16.sp,
                    fontWeight: FontWeight.w600,
                    color: palette.textPrimary,
                  ),
                  overflow: .ellipsis,
                ),
              ),
            ],
          ),
          Text(
            type,
            style: TextStyle(
              fontSize: 13.sp,
              color: palette.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

// 个人名片数据
class PersonCardData {
  String contactId;
  int contactType;
  String contactName;

  PersonCardData({
    required this.contactId,
    required this.contactType,
    required this.contactName,
  });

  factory PersonCardData.fromJson(Map<String, dynamic> json) {
    return PersonCardData(
      contactId: json['contactId'],
      contactType: json['contactType'],
      contactName: json['contactName'],
    );
  }

  Map<String, dynamic> toJson() => {
    'contactId': contactId,
    'contactType': contactType,
    'contactName': contactName,
  };
}

// 弹出是否确认发送个人卡片
Future<bool?> showSendConfirmModal(
  BuildContext context,
  UserContactRes receiver,
  PersonCardData contact, {
  String type = '个人名片',
}) {
  return showModalBottomSheet<bool>(
    backgroundColor: AppPalette.of(context).surface,
    context: context,
    builder: (context) {
      return SafeArea(
        child: ClipRRect(
          borderRadius: .only(
            topLeft: .circular(AppRadius.lg.r),
            topRight: .circular(AppRadius.lg.r),
          ),
          clipBehavior: .antiAlias,
          child: Container(
            width: double.infinity,
            padding: .only(left: 15.w, right: 15.w, top: 15.w, bottom: 40.w),
            child: Column(
              mainAxisSize: .min,
              spacing: 12.h,
              children: [
                Row(
                  spacing: 10.w,
                  children: [
                    Text(
                      '发送给：',
                      style: TextStyle(
                        fontSize: 14.sp,
                        color: AppPalette.of(context).textSecondary,
                      ),
                    ),
                    ContactAvatar(contactId: receiver.contactId, size: 36),
                    Text(
                      receiver.contactName,
                      style: TextStyle(
                        fontSize: 15.sp,
                        fontWeight: FontWeight.w500,
                        color: AppPalette.of(context).textPrimary,
                      ),
                    ),
                  ],
                ),
                // 个人名片
                PersonCard(contact: contact, type: type),
                Row(
                  mainAxisAlignment: .center,
                  spacing: 15.w,
                  children: [
                    Semantics(
                      button: true,
                      label: '取消',
                      child: Material(
                        color: AppPalette.of(context).inputBg,
                        borderRadius: BorderRadius.circular(AppRadius.pill.w),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(AppRadius.pill.w),
                          onTap: () {
                            Navigator.pop(context, false);
                          },
                          child: Container(
                            width: 110.w,
                            height: 44.h,
                            alignment: Alignment.center,
                            child: Text(
                              '取消',
                              style: TextStyle(
                                fontSize: 15.sp,
                                fontWeight: FontWeight.w500,
                                color: AppPalette.of(context).textPrimary,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    PrimaryButton(
                      text: '发送',
                      width: 110.w,
                      height: 44,
                      onPressed: () {
                        Navigator.pop(context, true);
                      },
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

// 弹出底部列表选择；点击任一项先关闭弹层再执行回调，调用方无需手动 pop
void showMyBottomSheet(BuildContext context, List<SheetItem> items) {
  // 显示BottomSheet
  showModalBottomSheet(
    backgroundColor: AppPalette.of(context).surface,
    context: context,
    builder: (ctx) {
      return SafeArea(
        child: ClipRRect(
          borderRadius: .only(
            topLeft: .circular(AppRadius.lg.r),
            topRight: .circular(AppRadius.lg.r),
          ),
          clipBehavior: .antiAlias,
          child: Column(
            mainAxisSize: .min,
            children: [
              ...List.generate(
                items.length,
                (index) => _buildSheetItem(ctx, items[index]),
              ),
              SizedBox(height: 10.w),
              _buildSheetItem(ctx, SheetItem('取消', () {})),
            ],
          ),
        ),
      );
    },
  );
}

// 弹出选择图片来源菜单（相册/拍照），选中后回调
void showImageSourceSheet(
  BuildContext context,
  void Function(ImageSource source) onPick,
) {
  showMyBottomSheet(context, [
    SheetItem('从相册中选择图片', () => onPick(ImageSource.gallery)),
    SheetItem('拍照', () => onPick(ImageSource.camera)),
  ]);
}

// 构建弹窗列表项
Widget _buildSheetItem(BuildContext sheetContext, SheetItem item) {
  return InkClick(
    onTap: () {
      // 先关闭弹层，避免异步操作或异常路径残留，也避免调用方手动 pop 误关页面
      Navigator.pop(sheetContext);
      item.onTap();
    },
    backgroundColor: AppPalette.of(sheetContext).surface,
    child: Container(
      width: double.infinity,
      height: 52.h,
      alignment: .center,
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            width: 0.5,
            color: AppPalette.of(sheetContext).divider,
          ),
        ),
      ),
      child: Text(
        item.text,
        style: TextStyle(
          color: AppPalette.of(sheetContext).textPrimary,
          fontSize: 15.sp,
        ),
      ),
    ),
  );
}

class SheetItem {
  final String text;
  final GestureTapCallback onTap;

  SheetItem(this.text, this.onTap);
}
