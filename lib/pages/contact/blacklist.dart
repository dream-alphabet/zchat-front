import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import 'package:zchat/api/contact.dart';
import 'package:zchat/common/constants.dart';
import 'package:zchat/common/toast.dart';
import 'package:zchat/model/contact.dart';
import 'package:zchat/model/enums/contact.dart';
import 'package:zchat/stores/contact.dart';
import 'package:zchat/theme/app_theme.dart';
import 'package:zchat/widgets/contact_avatar.dart';
import 'package:zchat/widgets/dialog.dart';
import 'package:zchat/widgets/ink_click.dart';
import 'package:zchat/widgets/page_header.dart';

// 黑名单列表
class BlacklistPage extends StatefulWidget {
  const BlacklistPage({super.key});

  @override
  State<BlacklistPage> createState() => _BlacklistPageState();
}

class _BlacklistPageState extends State<BlacklistPage> {
  final _contactStore = Get.find<UserContactController>();
  List<UserContactRes> _list = [];
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(_load);
  }

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _failed = false;
      });
    }
    try {
      final list = await getBlacklistApi();
      if (!mounted) return;
      setState(() {
        _list = list;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  Future<void> _unblock(UserContactRes contact) async {
    final ok = await showPromptDialog(
      context,
      '解除拉黑后，对方可以重新给你发消息，朋友圈和通话也会恢复。',
      showCancel: true,
      confirmText: '解除',
    );
    if (ok != true || !mounted) return;
    try {
      await unblockContactApi(contact.contactId);
      if (!mounted) return;
      setState(() => _list.removeWhere((c) => c.contactId == contact.contactId));
      _contactStore.updateStatus(contact.contactId, UserContactStatusEnum.friend);
      ToastUtils.showGlobalToast(msg: '已解除黑名单');
    } catch (_) {
      // request.dart 已弹提示
    }
  }

  Widget _buildRow(UserContactRes contact) {
    final palette = AppPalette.of(context);
    return InkClick(
      backgroundColor: palette.surface,
      onTap: () async {
        await Navigator.pushNamed(
          context,
          RoutePath.contactInfo,
          arguments: {'contactId': contact.contactId},
        );
        if (mounted) _load();
      },
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 10.h),
        child: Row(
          spacing: 12.w,
          children: [
            ContactAvatar(contactId: contact.contactId, size: 40),
            Expanded(
              child: Text(
                contact.contactName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                  color: palette.textPrimary,
                ),
              ),
            ),
            TextButton(
              onPressed: () => _unblock(contact),
              style: TextButton.styleFrom(
                minimumSize: Size(48.w, 48.h),
                foregroundColor: palette.link,
              ),
              child: const Text('解除'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody() {
    final palette = AppPalette.of(context);
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_failed) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '黑名单加载失败',
              style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                color: palette.textSecondary,
              ),
            ),
            SizedBox(height: 8.h),
            TextButton(onPressed: _load, child: const Text('重试')),
          ],
        ),
      );
    }
    if (_list.isEmpty) {
      return Center(
        child: Text(
          '黑名单为空',
          style: Theme.of(context).textTheme.bodyMedium!.copyWith(
            color: palette.textHint,
          ),
        ),
      );
    }
    return ListView.separated(
      padding: EdgeInsets.symmetric(vertical: 8.h),
      itemCount: _list.length,
      separatorBuilder: (context, index) => Divider(
        height: 1,
        indent: 68.w,
        endIndent: 16.w,
        color: palette.divider,
      ),
      itemBuilder: (context, index) => _buildRow(_list[index]),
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
            children: [
              PageHeader(
                title: '黑名单',
                showLeftBackIcon: true,
                showRightIcon: false,
                showBorder: true,
              ),
              Expanded(child: _buildBody()),
            ],
          ),
        ),
      ),
    );
  }
}
