import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:gal/gal.dart';
import 'package:get/get.dart' hide Response;
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:photo_view/photo_view.dart';
import 'package:zchat/api/chat.dart';
import 'package:zchat/common/animation.dart';
import 'package:zchat/common/constants.dart';
import 'package:zchat/common/icon.dart';
import 'package:zchat/common/toast.dart';
import 'package:zchat/common/utils.dart';
import 'package:zchat/common/voice_player.dart';
import 'package:zchat/stores/token.dart';
import 'package:zchat/model/contact.dart';
import 'package:zchat/model/enums/contact.dart';
import 'package:zchat/pages/chat/widgets/video_preview.dart';
import 'package:zchat/pages/contact/contact_select.dart';
import 'package:zchat/pages/chat/chat_record_detail.dart';
import 'package:zchat/stores/user.dart';
import 'package:zchat/model/chat.dart';
import 'package:zchat/model/enums/chat.dart';
import 'package:zchat/widgets/dialog.dart';
import 'package:zchat/widgets/modal.dart';
import 'package:zchat/widgets/contact_avatar.dart';
import 'package:zchat/theme/app_theme.dart';

// 解析聊天记录快照(失败返回null)
List<ChatMessageRes>? parseChatRecordSnapshot(String? data) {
  if (data == null || data.isEmpty) {
    return null;
  }
  try {
    final messages = jsonDecode(data)['messages'] as List?;
    if (messages == null || messages.isEmpty) {
      return null;
    }
    final result = <ChatMessageRes>[];
    for (var i = 0; i < messages.length; i++) {
      try {
        final map = messages[i] as Map<String, dynamic>;
        result.add(
          ChatMessageRes(
            // messageId用索引保证详情页内唯一(语音互斥/图片Hero tag依赖唯一id)
            messageId: i,
            sessionId: '',
            messageType: (map['messageType'] as num?)?.toInt() ?? -1,
            messageContent: map['messageContent'] ?? '',
            sendUserId: map['sendUserId'] as String?,
            sendUserNickname: map['sendUserNickname'] as String?,
            sendTime: (map['sendTime'] as num?)?.toInt() ?? 0,
            contactId: '',
            contactName: '',
            contactType: 0,
            fileId: (map['fileId'] as num?)?.toInt(),
            fileName: map['fileName'] as String?,
            fileType: (map['fileType'] as num?)?.toInt(),
            fileSize: (map['fileSize'] as num?)?.toInt(),
            status: MessageStatusEnum.sent.status,
            data: map['data'] as String?,
          ),
        );
      } catch (_) {
        // 跳过坏条目
      }
    }
  return result.isEmpty ? null : result;
  } catch (_) {
    return null;
  }
}

// 可收藏的消息类型（与后端白名单一致：文本、文件/图片/视频、名片、语音、聊天记录）
final Set<int> favoriteableMessageTypes = {
  MessageTypeEnum.text.type,
  MessageTypeEnum.file.type,
  MessageTypeEnum.personCard.type,
  MessageTypeEnum.voice.type,
  MessageTypeEnum.chatRecord.type,
};

// 消息内容摘要(聊天记录卡片预览用)
String messageContentPreview(ChatMessageRes message) {
  final type = message.messageType;
  if (type == MessageTypeEnum.text.type) {
    return message.messageContent;
  } else if (type == MessageTypeEnum.file.type) {
    if (message.fileType == FileTypeEnum.image.type) {
      return '[图片]';
    } else if (message.fileType == FileTypeEnum.video.type) {
      return '[视频]';
    }
    return '[文件]${message.fileName ?? ''}';
  } else if (type == MessageTypeEnum.personCard.type) {
    return '[名片]';
  } else if (type == MessageTypeEnum.voice.type) {
    return '[语音]';
  } else if (type == MessageTypeEnum.chatRecord.type) {
    return '[聊天记录]';
  } else if (type == MessageTypeEnum.videoCall.type ||
      type == MessageTypeEnum.voiceCall.type) {
    final data = message.data;
    if (data != null && data.isNotEmpty) {
      try {
        final duration = jsonDecode(data)['duration'];
        if (duration != null) {
          return '通话时长 ${formatDuration(duration)}';
        }
      } catch (_) {}
    }
    return message.messageContent;
  }
  return message.messageContent;
}

// 聊天消息组件（StatefulWidget）
class ChatMessage extends StatefulWidget {
  // 消息对象
  final ChatMessageRes message;
  // 转发消息事件
  final void Function(ChatMessageRes, UserContactRes) onShareMessage;
  // 语音/视频通话事件
  final void Function(MessageTypeEnum) onVideoOrVoiceCall;
  // 是否多选模式
  final bool multiSelectMode;
  // 是否已选中(多选模式)
  final bool selected;
  // 多选模式下点击气泡回调(为null表示该消息不可勾选)
  final VoidCallback? onSelectTap;
  // 菜单"多选"回调
  final VoidCallback? onMultiSelect;
  // 是否显示长按菜单(详情页传false)
  final bool showMenu;
  // 撤回成功回调（由聊天页决定是否更新会话预览）
  final void Function(ChatMessageRes message)? onRecalled;
  // 本地发送失败消息的重试回调
  final VoidCallback? onRetry;

  const ChatMessage({
    super.key,
    required this.message,
    required this.onShareMessage,
    required this.onVideoOrVoiceCall,
    this.multiSelectMode = false,
    this.selected = false,
    this.onSelectTap,
    this.onMultiSelect,
    this.showMenu = true,
    this.onRecalled,
    this.onRetry,
  });

  @override
  State<ChatMessage> createState() => _ChatMessageState();
}

class _ChatMessageState extends State<ChatMessage> {
  // 用户信息store
  final _userController = Get.find<UserController>();

  // 选中的文本
  String _selectedText = '';
  // 远端图片加载失败后的重试计数（变化时重建 Image.network 重新请求）
  int _imageRetryTick = 0;
  // 视频封面加载失败后的重试计数
  int _videoCoverRetryTick = 0;

  // SelectableText焦点控制器
  final _textFocusNode = FocusNode();

  // 消息内容GlobalKey
  final _contentKey = GlobalKey();

  // 上下文菜单悬浮覆盖层
  OverlayEntry? _contextMenuOverlay;

  // 消息通用边距
  Widget _buildPadding({required Widget child}) {
    return Padding(
      padding: _isSelf
          ? EdgeInsets.only(right: 6.w)
          : EdgeInsets.only(left: 6.w),
      child: child,
    );
  }

  // 构建消息框架：无尾巴，圆角直接给到气泡
  Widget _buildMsgLayout({required Widget child}) {
    return _buildPadding(child: child);
  }

  // 长文本折叠展开状态(仅机器人markdown消息)
  bool _markdownExpanded = false;

  // 文本内容(机器人消息带markdown时用markdown渲染)
  Widget _buildTextContent(String msg) {
    final palette = AppPalette.of(context);
    final isRobot =
        !_isSelf && widget.message.sendUserId == GlobalConstants.robotContactId;
    // 看起来是markdown的机器人消息才用markdown渲染, 纯文本保留长按菜单
    if (isRobot && _looksLikeMarkdown(msg)) {
      return _buildMarkdownMsg(msg);
    }
    return SelectableText(
      msg,
      // 不显示系统上下文带单，改为自己的上下文菜单
      contextMenuBuilder: (context, editableTextState) => SizedBox(),
      focusNode: _textFocusNode,
      onSelectionChanged: (selection, cause) {
        // 如果是长按选中
        if (cause == SelectionChangedCause.longPress) {
          _showContextMenu();
        }
        _selectedText = msg.substring(selection.start, selection.end);
      },
      style: Theme.of(context).textTheme.bodyLarge!.copyWith(
        color: _isSelf ? AppColors.onPrimary : palette.textPrimary,
        height: 1.35,
      ),
    );
  }

  // markdown检测正则(static final避免每次build重新编译正则)
  static final _mdHeadingRegExp = RegExp(r'(^|\n)\s*#{1,6}\s');
  static final _mdListRegExp = RegExp(r'^\s*(\d+\.\s|[-*]\s)');

  // 是否看起来像markdown
  bool _looksLikeMarkdown(String msg) {
    return _mdHeadingRegExp.hasMatch(msg) ||
        msg.contains('**') ||
        msg.contains('`') ||
        _mdListRegExp.hasMatch(msg);
  }

  // markdown解析结果缓存(相同数据复用同一widget实例, 避免重新解析markdown)
  String? _markdownData;
  Widget? _markdownBody;

  // markdown渲染(超500字折叠)
  Widget _buildMarkdownMsg(String msg) {
    const maxLen = 500;
    final collapsed = msg.length > maxLen && !_markdownExpanded;
    final shown = collapsed ? '${msg.characters.take(maxLen)}...' : msg;
    // 数据未变化时复用缓存的MarkdownBody, 相同widget实例不会触发子树重建
    final palette = AppPalette.of(context);
    final key = '$shown|${palette.isDark}';
    if (_markdownData != key) {
      _markdownData = key;
      _markdownBody = MarkdownBody(
        data: shown,
        selectable: true,
        onTapLink: (text, href, title) {
          // 链接不直接跳转, 提供复制操作(防恶意链接)
          showMyBottomSheet(context, [
            SheetItem('复制链接', () {
              Clipboard.setData(ClipboardData(text: href ?? ''));
            }),
          ]);
        },
        styleSheet: MarkdownStyleSheet(
          p: Theme.of(context).textTheme.bodyLarge!.copyWith(
            color: palette.textPrimary,
          ),
          code: Theme.of(context).textTheme.bodySmall!.copyWith(
            color: palette.textPrimary,
            backgroundColor: palette.inputBg,
          ),
          codeblockDecoration: BoxDecoration(
            color: palette.inputBg,
            borderRadius: BorderRadius.circular(AppRadius.sm.r),
          ),
        ),
      );
    }
    final markdownBody = _markdownBody!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        markdownBody,
        if (msg.length > maxLen)
          GestureDetector(
            onTap: () {
              setState(() {
                _markdownExpanded = !_markdownExpanded;
              });
            },
            child: Padding(
              padding: EdgeInsets.only(top: 4.w),
              child: Text(
                _markdownExpanded ? '收起' : '展开',
                style: Theme.of(context).textTheme.bodySmall!.copyWith(
                  color: palette.link,
                ),
              ),
            ),
          ),
      ],
    );
  }

  // 构建文本消息
  Widget _buildTextMsg(String msg) {
    final palette = AppPalette.of(context);
    return _buildMsgLayout(
      child: Container(
        key: _contentKey,
        padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 9.h),
        decoration: BoxDecoration(
          color: _isSelf ? AppColors.primaryFill : palette.bubbleOther,
          borderRadius: BorderRadius.circular(AppRadius.bubble.r),
        ),
        child: _buildTextContent(msg),
      ),
    );
  }

  // 构建文件消息
  Widget _buildFileMsg() {
    final fileId = widget.message.fileId ?? -1;
    final fileName = widget.message.fileName ?? '';
    final fileType = widget.message.fileType ?? -1;
    final fileSize = widget.message.fileSize ?? -1;
    final localPath = widget.message.localFilePath;
    final localPending = widget.message.isLocalPending &&
        localPath != null &&
        localPath.isNotEmpty;
    // 校验参数
    if (!localPending &&
        (fileId == -1 || fileName.isEmpty || fileType == -1 || fileSize == -1)) {
      return _buildTextMsg('文件不存在');
    }
    // 图片
    if (fileType == FileTypeEnum.image.type) {
      return _buildImageMsg(fileId, fileName);
    } else if (fileType == FileTypeEnum.video.type) {
      return _buildVideoMsg(fileId, fileName);
    } else if (fileType == FileTypeEnum.file.type) {
      return _buildNormalFileMsg(fileId, fileName, fileSize);
    }
    return _buildTextMsg('未知文件类型');
  }

  // 构建语音消息
  Widget _buildVoiceMsg() {
    final fileId = widget.message.fileId ?? -1;
    final fileName = widget.message.fileName ?? '';
    final localPath = widget.message.localFilePath;
    final localPending = widget.message.isLocalPending &&
        localPath != null &&
        localPath.isNotEmpty;
    // 校验参数
    if (!localPending && (fileId == -1 || fileName.isEmpty)) {
      return _buildTextMsg('语音消息不存在');
    }
    // 时长(秒)
    var duration = 0;
    final data = widget.message.data;
    if (data != null && data.isNotEmpty) {
      try {
        duration = (jsonDecode(data)['duration'] as num?)?.toInt() ?? 0;
      } catch (_) {
        // 数据损坏时兜底为0
        duration = 0;
      }
    }
    // 气泡宽度随时长增长
    var width = 64.w + duration * 1.5.w;
    if (width > 170.w) {
      width = 170.w;
    }
    // 语音url
    final voiceUrl = localPending ? '' : _getFileUrl(fileId, fileName);
    // 语音key(消息id，防止相同文件id的消息互斥失效)
    final voiceKey = '${widget.message.messageId}';
    final palette = AppPalette.of(context);
    final bubbleColor = _isSelf ? AppColors.primaryFill : palette.bubbleOther;
    final contentColor = _isSelf ? AppColors.onPrimary : palette.textPrimary;
    final onPlay = localPending
        ? null
        : () {
            unawaited(
              VoicePlayer.instance.play(key: voiceKey, url: voiceUrl),
            );
          };
    return _buildMsgLayout(
      child: ValueListenableBuilder<String?>(
        valueListenable: VoicePlayer.instance.playingKey,
        builder: (context, playingKey, _) {
          final playing = playingKey == voiceKey;
          return Semantics(
            button: true,
            label: '语音消息，$duration 秒${playing ? '，正在播放' : ''}',
            excludeSemantics: true,
            liveRegion: true,
            onTap: onPlay,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onPlay,
              child: Container(
                key: _contentKey,
                width: width,
                alignment:
                    _isSelf ? Alignment.centerRight : Alignment.centerLeft,
                padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 9.h),
                decoration: BoxDecoration(
                  color: bubbleColor,
                  borderRadius: BorderRadius.circular(AppRadius.bubble.r),
                ),
                child: Row(
                  mainAxisSize: .min,
                  children: [
                    // 喇叭图标在气泡靠近箭头的一侧
                    if (!_isSelf) _buildVoiceIcon(playing, contentColor),
                    if (!_isSelf) SizedBox(width: 6.w),
                    Text(
                      '$duration″',
                      style: Theme.of(context).textTheme.bodySmall!.copyWith(
                        color: contentColor,
                      ),
                    ),
                    if (_isSelf) SizedBox(width: 6.w),
                    if (_isSelf) _buildVoiceIcon(playing, contentColor),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  // 语音图标(播放时显示动画)
  Widget _buildVoiceIcon(bool playing, Color color) {
    if (!playing) {
      return Icon(MyIcon.voice, size: 20.w, color: color);
    }
    return _VoicePlayingIcon(color: color);
  }

  // 格式化文件大小
  String _formatFileSize(int bytes) {
    if (bytes < 1024) {
      return '$bytes B';
    } else if (bytes < 1024 * 1024) {
      double kb = bytes / 1024;
      return '${kb.toStringAsFixed(1)} KB';
    } else if (bytes < 1024 * 1024 * 1024) {
      double mb = bytes / (1024 * 1024);
      return '${mb.toStringAsFixed(1)} MB';
    } else {
      double gb = bytes / (1024 * 1024 * 1024);
      return '${gb.toStringAsFixed(1)} GB';
    }
  }

  // 构建普通文件消息
  Widget _buildNormalFileMsg(int fileId, String fileName, int fileSize) {
    final localPending = widget.message.isLocalPending;
    return GestureDetector(
      onTap: localPending
          ? null
          : () {
              showMyBottomSheet(context, [
                SheetItem('保存到本地', () async {
                  try {
                    final dir = await getDownloadsDirectory();
                    final fileUrl = _getFileUrl(fileId, fileName);
                    final safeName = safeDownloadFileName(fileName);
                    final saveDir =
                        Directory('${dir?.path ?? '/Downloads'}/zchat_app');
                    await saveDir.create(recursive: true);
                    final savePath = '${saveDir.path}/$safeName';
                    await Dio().download(
                      fileUrl,
                      savePath,
                      options: Options(headers: tokenManager.authHeaders),
                    );
                    if (!mounted) return;
                    ToastUtils.showGlobalToast(
                      msg: '已保存到: $savePath',
                      duration: const Duration(seconds: 2),
                    );
                  } catch (_) {
                    if (mounted) {
                      ToastUtils.showGlobalToast(msg: '保存失败');
                    }
                  }
                }),
              ]);
            },
      child: _buildMsgLayout(
        child: Container(
          key: _contentKey,
          width: 240.w,
          padding: EdgeInsets.all(12.w),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.lg.r),
            color: _isSelf ? AppColors.primaryFill : AppPalette.of(context).surface,
            border: _isSelf ? null : Border.all(color: AppPalette.of(context).divider),
          ),
          child: Row(
            spacing: 10.w,
            crossAxisAlignment: .center,
            children: [
              Expanded(
                child: Column(
                  spacing: 5.w,
                  crossAxisAlignment: .start,
                  children: [
                    Text(
                      fileName,
                      style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                        color: _isSelf ? AppColors.onPrimary : AppPalette.of(context).textPrimary,
                        overflow: .ellipsis,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    Text(
                      _formatFileSize(fileSize),
                      style: Theme.of(context).textTheme.bodySmall!.copyWith(
                        color: _isSelf ? AppColors.onPrimary : AppPalette.of(context).textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                MyIcon.fileMsg,
                color: _isSelf ? AppColors.onPrimary : AppColors.primary,
                size: 44.w,
              ),
            ],
          ),
        ),
      ),
    );
  }

  // 消息图片/视频封面最大显示宽度对应的物理像素(限制解码缓存尺寸, 避免全分辨率解码)
  int get _imageCacheWidth =>
      (200.w * MediaQuery.devicePixelRatioOf(context)).round();

  // 构建视频消息
  Widget _buildVideoMsg(int fileId, String fileName) {
    final localPath = widget.message.localFilePath;
    if (widget.message.isLocalPending &&
        localPath != null &&
        localPath.isNotEmpty) {
      return _buildPadding(
        child: Container(
          key: _contentKey,
          width: 160.w,
          height: 120.w,
          decoration: BoxDecoration(
            color: AppColors.mediaBlack,
            borderRadius: .circular(AppRadius.lg.r),
          ),
          alignment: Alignment.center,
          child: Icon(
            Icons.play_circle_outline_rounded,
            color: AppColors.onMedia,
            size: 50.w,
          ),
        ),
      );
    }
    // 视频url
    final videoUrl = _getFileUrl(fileId, fileName);
    // 封面url
    final coverUrl = _getFileUrl(fileId, fileName, isCover: true);
    void openVideo() {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (ctx) => VideoPreview(
            videoUrl: videoUrl,
            messageId: widget.message.messageId,
          ),
        ),
      );
    }
    return _buildPadding(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 200.w, maxHeight: 400.w),
        child: Semantics(
          button: true,
          label: '视频消息',
          excludeSemantics: true,
          onTap: openVideo,
          child: GestureDetector(
          onTap: openVideo,
          child: Hero(
            tag: '$videoUrl-${widget.message.messageId}',
            child: Stack(
              key: _contentKey,
              alignment: Alignment.center,
              children: [
                ClipRRect(
                  borderRadius: .circular(AppRadius.lg.r),
                  child: Image.network(
                    coverUrl,
                    key: ValueKey(
                      'video_${widget.message.messageId}_$_videoCoverRetryTick',
                    ),
                    headers: tokenManager.authHeaders,
                    fit: BoxFit.fitWidth,
                    cacheWidth: _imageCacheWidth,
                    errorBuilder: (ctx, _, _) => Semantics(
                      button: true,
                      label: '封面加载失败，点击重试',
                      liveRegion: true,
                      excludeSemantics: true,
                      onTap: () =>
                          setState(() => _videoCoverRetryTick++),
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () =>
                            setState(() => _videoCoverRetryTick++),
                        child: Container(
                          width: 200.w,
                          height: 200.w,
                          decoration: BoxDecoration(
                            color: AppPalette.of(ctx).inputBg,
                            borderRadius: .circular(AppRadius.lg.r),
                          ),
                          alignment: Alignment.center,
                          padding: EdgeInsets.all(10.w),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            spacing: 4.h,
                            children: [
                              Icon(
                                Icons.broken_image_outlined,
                                size: 24.w,
                                color: AppPalette.of(ctx).textHint,
                              ),
                              Text(
                                '封面加载失败，点击重试',
                                textAlign: TextAlign.center,
                                style: Theme.of(context).textTheme.labelMedium!.copyWith(
                                  color: AppPalette.of(ctx).textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Icon(
                  Icons.play_circle_outline_rounded,
                  color: AppColors.onMedia,
                  size: 50.w,
                ),
              ],
            ),
          ),
          ),
        ),
      ),
    );
  }

  // 获取文件访问url
  String _getFileUrl(int fileId, String fileName, {bool isCover = false}) {
    // 文件访问url
    var fileUrl = '${GlobalConstants.msgFileUrl}/$fileId';
    if (isCover) {
      fileUrl += "_cover.jpg";
    } else {
      // 如果有后缀名
      final index = fileName.lastIndexOf(".");
      if (index != -1) {
        fileUrl += fileName.substring(index);
      }
    }
    return fileUrl;
  }

  // 构建图片消息
  Widget _buildImageMsg(int fileId, String fileName) {
    final localPath = widget.message.localFilePath;
    if (widget.message.isLocalPending &&
        localPath != null &&
        localPath.isNotEmpty) {
      return _buildPadding(
        child: Semantics(
          image: true,
          label: '图片消息',
          child: ConstrainedBox(
            key: _contentKey,
            constraints: BoxConstraints(maxWidth: 200.w, maxHeight: 400.w),
            child: ClipRRect(
              borderRadius: .circular(AppRadius.lg.r),
              child: Image.file(
                File(localPath),
                fit: BoxFit.fitWidth,
                cacheWidth: _imageCacheWidth,
                errorBuilder: (ctx, _, _) => Container(
                  width: 140.w,
                  height: 140.w,
                  color: AppPalette.of(ctx).inputBg,
                  alignment: Alignment.center,
                  child: Icon(
                    Icons.broken_image_outlined,
                    color: AppPalette.of(ctx).textHint,
                    size: 32.w,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }
    final imageUrl = _getFileUrl(fileId, fileName);
    return _buildPadding(
      child: Hero(
        tag: '$imageUrl-${widget.message.messageId}',
        child: ConstrainedBox(
          key: _contentKey,
          constraints: BoxConstraints(maxWidth: 200.w, maxHeight: 400.w),
          child: Semantics(
            image: true,
            label: '图片消息',
            child: GestureDetector(
              onTap: () {
                _previewImage(imageUrl);
              },
              child: ClipRRect(
                borderRadius: .circular(AppRadius.lg.r),
                child: Image.network(
                  imageUrl,
                  key: ValueKey(
                    'img_${widget.message.messageId}_$_imageRetryTick',
                  ),
                  headers: tokenManager.authHeaders,
                  fit: BoxFit.fitWidth,
                  cacheWidth: _imageCacheWidth,
                  loadingBuilder: (ctx, child, progress) {
                    if (progress == null) return child;
                    return Container(
                      width: 140.w,
                      height: 140.w,
                      color: AppPalette.of(ctx).inputBg,
                      alignment: Alignment.center,
                      child: SizedBox(
                        width: 20.w,
                        height: 20.w,
                        child: const CircularProgressIndicator(strokeWidth: 2),
                      ),
                    );
                  },
                  errorBuilder: (ctx, _, _) => Semantics(
                    button: true,
                    label: '图片加载失败，点击重试',
                    liveRegion: true,
                    excludeSemantics: true,
                    onTap: () => setState(() => _imageRetryTick++),
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => setState(() => _imageRetryTick++),
                      child: Container(
                        width: 140.w,
                        height: 140.w,
                        color: AppPalette.of(ctx).inputBg,
                        alignment: Alignment.center,
                        padding: EdgeInsets.all(8.w),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          spacing: 4.h,
                          children: [
                            Icon(
                              Icons.broken_image_outlined,
                              size: 24.w,
                              color: AppPalette.of(ctx).textHint,
                            ),
                            Text(
                              '图片加载失败，点击重试',
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.labelMedium!.copyWith(
                                color: AppPalette.of(ctx).textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // 保存到相册
  void _saveImageToGallery(String imageUrl) async {
    try {
      // 检查相册权限
      final status = await requestGalleryPermission();
      if (!status.isGranted) {
        if (!mounted) return;
        showPromptDialog(
          context,
          status.isPermanentlyDenied ? '请在系统设置中开启相册权限' : '没有权限, 请重试',
        );
        return;
      }
      if (!mounted) return;
      Response<List<int>> response = await Dio().get(
        imageUrl,
        options: Options(
          responseType: ResponseType.bytes,
          headers: tokenManager.authHeaders,
        ),
      );
      final data = response.data;
      if (data == null) {
        if (mounted) {
          ToastUtils.showGlobalToast(msg: '图片获取失败');
        }
        return;
      }
      // 将 List<int> 转换为 Uint8List
      Uint8List imageData = Uint8List.fromList(data);
      // 保存到相册
      await Gal.putImageBytes(imageData);
      if (!mounted) return;
      await ToastUtils.showGlobalToastAsync(msg: '已保存到系统相册');
    } catch (_) {
      if (mounted) {
        ToastUtils.showGlobalToast(msg: '保存失败');
      }
    }
  }

  // 预览图片
  void _previewImage(String imageUrl) {
    Navigator.push(
      context,
      PageRouteBuilder(
        pageBuilder: (context, animation, secondaryAnimation) => Scaffold(
          backgroundColor: AppColors.mediaBlack,
          body: GestureDetector(
            onTap: () {
              Navigator.pop(context);
            },
            onLongPress: () {
              // 显示ActionSheet（点击后由弹层自动关闭）
              showMyBottomSheet(context, [
                SheetItem('保存到相册', () => _saveImageToGallery(imageUrl)),
              ]);
            },
            child: PhotoView(
              imageProvider: NetworkImage(
                imageUrl,
                headers: tokenManager.authHeaders,
              ),
              minScale: PhotoViewComputedScale.contained,
              maxScale: PhotoViewComputedScale.covered * 2,
              heroAttributes: PhotoViewHeroAttributes(
                tag: '$imageUrl-${widget.message.messageId}',
              ),
            ),
          ),
        ),
      ),
    );
  }

  // 构建系统通知消息
  Widget _buildSystemNotice(String text) {
    return Text(
      text,
      textAlign: .center,
      style: Theme.of(context).textTheme.bodySmall!.copyWith(
        color: AppPalette.of(context).textHint,
      ),
    );
  }

  // 构建个人卡片消息
  Widget _buildPersonCard() {
    PersonCardData contact;
    try {
      contact = PersonCardData.fromJson(jsonDecode(widget.message.data ?? ''));
    } catch (_) {
      // 名片数据损坏时兜底
      return _buildTextMsg('[名片]');
    }
    return GestureDetector(
      onTap: () {
        Navigator.pushNamed(
          context,
          RoutePath.contactInfo,
          arguments: {'contactId': contact.contactId},
        );
      },
      child: _buildMsgLayout(
        child: PersonCard(
          key: _contentKey,
          contact: contact,
          type: contact.contactType == UserContactTypeEnum.user ? '个人名片' : '群聊',
        ),
      ),
    );
  }

  // 聊天记录快照解析缓存(相同数据复用, 避免每次build重复jsonDecode)
  String? _chatRecordData;
  List<ChatMessageRes>? _chatRecordMessages;

  // 构建聊天记录消息(合并转发)
  Widget _buildChatRecordMsg() {
    if (_chatRecordData != widget.message.data) {
      _chatRecordData = widget.message.data;
      _chatRecordMessages = parseChatRecordSnapshot(widget.message.data);
    }
    final messages = _chatRecordMessages;
    final count = messages?.length ?? 0;
    // 第一条消息预览
    String preview = '';
    if (messages != null && messages.isNotEmpty) {
      final first = messages.first;
      final time = first.sendTime > 0 ? formatTimestamp(first.sendTime) : '';
      preview =
          '$time ${first.sendUserNickname ?? ''}：'
          '${messageContentPreview(first)}';
    }
    return GestureDetector(
      onTap: () {
        // 快照为空不跳转
        if (messages == null || messages.isEmpty) {
          return;
        }
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (ctx) => ChatRecordDetailPage(messages: messages),
          ),
        );
      },
      child: _buildMsgLayout(
        child: Container(
          key: _contentKey,
          width: 230.w,
          padding: EdgeInsets.all(12.w),
          decoration: BoxDecoration(
            color: _isSelf ? AppColors.primaryFill : AppPalette.of(context).bubbleOther,
            borderRadius: .circular(AppRadius.lg.r),
          ),
          child: Column(
            crossAxisAlignment: .start,
            children: [
              Row(
                children: [
                  Text(
                    '聊天记录',
                    style: Theme.of(context).textTheme.titleSmall!.copyWith(
                      color: _isSelf ? AppColors.onPrimary : AppPalette.of(context).textPrimary,
                    ),
                  ),
                  Spacer(),
                  Container(
                    padding: .symmetric(horizontal: 6.w, vertical: 2.w),
                    decoration: BoxDecoration(
                      color: Colors.transparent,
                      borderRadius: .circular(4.r),
                    ),
                    child: Text(
                      '[$count条聊天记录]',
                      style: Theme.of(context).textTheme.labelSmall!.copyWith(
                        color: _isSelf
                            ? AppColors.onPrimary
                            : AppPalette.of(context).textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: 8.w),
              Divider(
                height: 1,
                color: _isSelf
                    ? AppColors.onMediaDivider
                    : AppPalette.of(context).divider,
              ),
              SizedBox(height: 8.w),
              Text(
                preview,
                maxLines: 2,
                overflow: .ellipsis,
                style: Theme.of(context).textTheme.bodySmall!.copyWith(
                  height: 1.4,
                  color: _isSelf
                      ? AppColors.onPrimary
                      : AppPalette.of(context).textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // 构建菜单项
  Widget _buildContextMenuItems(List<ContextMenuItem> items) {
    return Row(
      children: List.generate(
        items.length,
        (index) => GestureDetector(
          onTap: items[index].onTap,
          child: Padding(
            padding: .symmetric(horizontal: 5.w, vertical: 12.w),
            child: Column(
              spacing: 5.w,
              children: [
                Icon(items[index].icon, color: AppColors.onMedia, size: 20.sp),
                Text(
                  items[index].text,
                  style: Theme.of(context).textTheme.bodySmall!.copyWith(
                    color: AppColors.onMedia,
                    decoration: .none,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // 构建上下文菜单
  Widget _buildContextMenu(List<ContextMenuItem> items, bool topVisible) {
    return CustomPaint(
      painter: ContextMenuArrowPainter(topVisible: topVisible),
      child: Container(
        padding: .symmetric(horizontal: 15.w),
        decoration: BoxDecoration(
          color: AppColors.mediaMenuBg,
          borderRadius: .circular(8.r),
        ),
        child: _buildContextMenuItems(items),
      ),
    );
  }

  // 关闭上下文菜单
  void _hideContextMenu() {
    _contextMenuOverlay?.remove();
    _contextMenuOverlay = null;
    _textFocusNode.unfocus();
  }

  // 判断消息内容顶部是否可见
  bool isTopVisible(double dy) {
    return dy > (getStatusBarHeight() + 50.h);
  }

  // 撤回消息
  void _recallMessage() {
    // 隐藏上下文菜单
    _hideContextMenu();
    // 弹出确认框
    showPromptDialog(
      context,
      '是否要撤回该消息?',
      showCancel: true,
      confirmText: '撤回',
      destructive: true,
      onConfirm: () async {
        try {
          await recallMessageApi(widget.message.messageId);
          if (!mounted) return;
          ToastUtils.showGlobalToast(
            msg: '已撤回',
            duration: Duration(milliseconds: 1500),
          );
          setState(() {
            final message = widget.message;
            message.status = MessageStatusEnum.recalled.status;
            // 只有聊天页知道被撤回的是否是最新一条，交给回调判断是否改会话预览
            widget.onRecalled?.call(message);
          });
        } catch (_) {
          // request.dart 已弹提示
        }
      },
    );
  }

  // 收藏消息（后端保存消息快照）
  Future<void> _favoriteMessage() async {
    _hideContextMenu();
    try {
      await addFavoriteApi([widget.message.messageId]);
      if (!mounted) return;
      ToastUtils.showGlobalToast(msg: '已收藏');
    } catch (_) {
      // request.dart 已弹提示
    }
  }

  // 显示上下文菜单
  void _showContextMenu() {
    final message = widget.message;
    // 详情页/多选模式不弹菜单
    if (!widget.showMenu || widget.multiSelectMode) {
      return;
    }
    // 系统通知不弹菜单
    if (message.messageType == MessageTypeEnum.systemNotice.type) {
      return;
    }
    // 菜单已打开时不重复处理（再次长按不切换关闭，避免误触）
    if (_contextMenuOverlay != null) {
      return;
    }
    // 获取消息内容元素大侠和在屏幕中的坐标
    final contentBox =
        _contentKey.currentContext?.findRenderObject() as RenderBox;
    Offset offset = contentBox.localToGlobal(Offset.zero);
    Size size = contentBox.size;
    final width = size.width;
    // 上下文菜单项列表
    List<ContextMenuItem> items = [
      if (message.messageType == MessageTypeEnum.text.type)
        ContextMenuItem(
          icon: Icons.copy,
          text: '复制',
          onTap: () async {
            // 未选中文本时复制整条消息内容，避免复制空字符串
            final text = _selectedText.isNotEmpty
                ? _selectedText
                : message.messageContent;
            // 将选中的文本复制到剪贴板（copyText 内部已弹“已复制”提示）
            await copyText(text);
            _hideContextMenu();
          },
        ),
      // 只有文本，媒体文件，个人卡片，语音，聊天记录可以转发
      if ([
        MessageTypeEnum.text.type,
        MessageTypeEnum.file.type,
        MessageTypeEnum.personCard.type,
        MessageTypeEnum.voice.type,
        MessageTypeEnum.chatRecord.type,
      ].contains(message.messageType))
        ContextMenuItem(
          icon: Icons.share,
          text: '转发',
          onTap: () {
            // 隐藏上下文菜单
            _hideContextMenu();
            // 跳转到选择联系人页面
            Navigator.push(
              context,
              RouteUtils.slideUp(
                (ctx) => ContactSelectPage(
                  onSelect: (contact) async {
                    final res = await showPromptDialog(
                      context,
                      '是否确定向${contact.contactName}转发此消息?',
                      showCancel: true,
                    );
                    // 用户取消转发
                    if (res == null || !res) {
                      return false;
                    }
                    // 用户确认转发
                    widget.onShareMessage(message, contact);
                    return true;
                  },
                ),
                settings: RouteSettings(arguments: {'searchAll': true}),
              ),
            );
          },
        ),
      // 多选(合并转发)
      if (widget.onMultiSelect != null)
        ContextMenuItem(
          icon: Icons.checklist_rounded,
          text: '多选',
          onTap: () {
            _hideContextMenu();
            widget.onMultiSelect?.call();
          },
        ),
      if (favoriteableMessageTypes.contains(message.messageType) &&
          message.status == MessageStatusEnum.sent.status)
        ContextMenuItem(
          icon: Icons.star_border_rounded,
          text: '收藏',
          onTap: _favoriteMessage,
        ),
      // 发送后五分钟之内才可以撤回(通话消息不可撤回，与后端白名单一致)
      if (_isSelf &&
          DateTime.now().millisecondsSinceEpoch - message.sendTime <
              GlobalConstants.recallLimit &&
          message.messageType != MessageTypeEnum.videoCall.type &&
          message.messageType != MessageTypeEnum.voiceCall.type)
        ContextMenuItem(icon: Icons.delete, text: '撤回', onTap: _recallMessage),
    ];
    // 上下文菜单水平偏移量: 消息内容宽度的一半-菜单宽度的一半
    final menuWidth = 30.w + 28.sp * items.length + 15.w * (items.length - 1);
    final menuHeight = 32.sp + 35.w;
    final leftOffset = (width / 2) - (menuWidth / 2);
    // 钳制到屏幕范围内, 防止4项菜单在屏幕边缘溢出
    // 菜单宽度超过屏幕时直接贴左, 否则钳制在屏幕范围内
    final menuLeft = menuWidth > 1.sw - 10.w
        ? 5.w
        : (offset.dx + leftOffset).clamp(5.w, 1.sw - menuWidth - 5.w);
    // 是否顶部可见
    final topVisible = isTopVisible(offset.dy);
    final topOffset = menuHeight + 12.w;
    final top = topVisible
        ? offset.dy - topOffset
        : offset.dy + size.height + 12.w;

    _contextMenuOverlay = OverlayEntry(
      builder: (context) {
        // 用 PopScope 拦截系统返回键：先关闭菜单而不是退出聊天页
        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) {
              _hideContextMenu();
            }
          },
          child: Stack(
          children: [
            // 全屏透明点击区，用于点击外部关闭菜单
            GestureDetector(
              onTap: _hideContextMenu,
              behavior: .translucent,
              child: Container(
                width: double.infinity,
                height: double.infinity,
                color: Colors.transparent,
              ),
            ),
            // 菜单定位
            Positioned(
              left: menuLeft,
              top: top,
              child: _buildContextMenu(items, topVisible),
            ),
          ],
          ),
        );
      },
    );

    // 插入覆盖层
    Overlay.of(context).insert(_contextMenuOverlay!);
  }

  // 构建通话消息（语音/视频共用，根据data中的status展示不同状态）
  Widget _buildCallMsg(MessageTypeEnum type) {
    final icon = type == MessageTypeEnum.voiceCall
        ? MyIcon.voice
        : MyIcon.video;
    String content;
    final msgData = widget.message.data;
    if (msgData == null) {
      // data为空（通话尚未结束），显示默认文案
      content = type.messageContent;
    } else {
      try {
        final data = jsonDecode(msgData);
        final status = data['status'];
        final duration = data['duration'];
        if (status == CallStatusEnum.reject.status) {
          // 拒绝接听
          content = '未接听';
        } else if (status == CallStatusEnum.abnormal.status) {
          // 异常挂断
          content = '通话中断';
        } else if (duration != null) {
          // 正常接听（兼容旧数据：无status但有duration）
          content = '通话时长 ${formatDuration(duration)}';
        } else {
          content = type.messageContent;
        }
      } catch (_) {
        // 数据损坏时显示默认文案
        content = type.messageContent;
      }
    }
    final palette = AppPalette.of(context);
    final contentColor = _isSelf ? AppColors.onPrimary : palette.textPrimary;
    return _buildMsgLayout(
      child: GestureDetector(
        onTap: () {
          widget.onVideoOrVoiceCall(type);
        },
        child: Container(
          key: _contentKey,
          padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 9.h),
          decoration: BoxDecoration(
            color: _isSelf ? AppColors.primaryFill : palette.bubbleOther,
            borderRadius: .circular(AppRadius.bubble.r),
          ),
          child: Row(
            mainAxisSize: .min,
            spacing: 5.w,
            children: [
              Text(
                content,
                style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                  color: contentColor,
                ),
              ),
              Icon(icon, size: 18.sp, color: contentColor),
            ],
          ),
        ),
      ),
    );
  }

  // 构建语音通话消息
  Widget _buildVoiceCall() {
    return _buildCallMsg(MessageTypeEnum.voiceCall);
  }

  // 构建视频通话消息
  Widget _buildVideoCall() {
    return _buildCallMsg(MessageTypeEnum.videoCall);
  }

  // 根据消息类型获取消息内容
  Widget _getContent() {
    // 消息类型
    final messageType = widget.message.messageType;
    // 文本消息
    if (messageType == MessageTypeEnum.text.type) {
      return _buildTextMsg(widget.message.messageContent);
    } else if (messageType == MessageTypeEnum.file.type) {
      // 媒体文件
      return _buildFileMsg();
    } else if (messageType == MessageTypeEnum.personCard.type) {
      // 个人卡片
      return _buildPersonCard();
    } else if (messageType == MessageTypeEnum.videoCall.type) {
      // 视频通话
      return _buildVideoCall();
    } else if (messageType == MessageTypeEnum.voiceCall.type) {
      // 语音通话
      return _buildVoiceCall();
    } else if (messageType == MessageTypeEnum.voice.type) {
      // 语音消息
      return _buildVoiceMsg();
    } else if (messageType == MessageTypeEnum.chatRecord.type) {
      // 聊天记录
      return _buildChatRecordMsg();
    }
    return _buildTextMsg('未知消息类型');
  }

  // 构建消息内容
  Widget _buildMsgContent() {
    // 本地待发送/失败消息不可长按菜单或转发
    if (widget.message.isLocalPending) {
      return IgnorePointer(child: _getContent());
    }
    // 多选模式: 点击气泡勾选/取消(IgnorePointer屏蔽内部手势, opaque保证外层命中)
    if (widget.multiSelectMode) {
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onSelectTap,
        child: IgnorePointer(child: _getContent()),
      );
    }
    return GestureDetector(
      onTap: _hideContextMenu,
      onLongPress: _showContextMenu,
      child: _getContent(),
    );
  }

  // 构建用户头像
  Widget _buildAvatar() {
    return GestureDetector(
      onTap: () {
        Navigator.pushNamed(
          context,
          RoutePath.contactInfo,
          arguments: {'contactId': widget.message.sendUserId},
        );
      },
      child: ContactAvatar(contactId: widget.message.sendUserId ?? '-1'),
    );
  }

  // 构建多选勾选框
  Widget _buildSelectCheckbox() {
    final palette = AppPalette.of(context);
    final selectable = widget.onSelectTap != null;
    final onTap = selectable ? widget.onSelectTap : null;
    final preview = messageContentPreview(widget.message);
    final shortPreview =
        preview.length > 24 ? '${preview.substring(0, 24)}…' : preview;
    return Semantics(
      button: true,
      selected: widget.selected,
      liveRegion: true,
      label: '消息：$shortPreview',
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        // 视觉仍是 20dp 圆点，命中区扩大到 44×44dp
        child: SizedBox(
          width: 48.w,
          height: 48.w,
          child: Center(
            child: Container(
              width: 20.w,
              height: 20.w,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: widget.selected ? AppColors.primary : palette.surface,
                border: Border.all(
                  color:
                      widget.selected ? AppColors.primary : palette.arrowRight,
                  width: 1.5,
                ),
              ),
              child: widget.selected
                  ? Icon(Icons.check, size: 14.w, color: AppColors.onPrimary)
                  : null,
            ),
          ),
        ),
      ),
    );
  }

  // 构建消息
  Widget _buildMsg() {
    final palette = AppPalette.of(context);
    // 多选模式勾选框(只有可勾选的消息才显示)
    final showCheckbox = widget.multiSelectMode && widget.onSelectTap != null;
    final content = Container(
      constraints: BoxConstraints(maxWidth: 250.w),
      child: _buildMsgContent(),
    );
    // 头像(多选模式屏蔽点击)
    final avatar = IgnorePointer(
      ignoring: widget.multiSelectMode,
      child: _buildAvatar(),
    );
    return Row(
      mainAxisAlignment: _isSelf
          ? (showCheckbox ? MainAxisAlignment.start : MainAxisAlignment.end)
          : MainAxisAlignment.start,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8.w,
      children: _isSelf
          ? [
              // 多选勾选框统一最左侧，自己的消息也要和对方消息一样
              if (showCheckbox) _buildSelectCheckbox(),
              if (showCheckbox)
                Expanded(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 8.w,
                    children: [
                      Flexible(child: content),
                      avatar,
                    ],
                  ),
                )
              else ...[
                Flexible(child: content),
                avatar,
              ],
            ]
          : [
              // 多选勾选框(最外侧)
              if (showCheckbox) _buildSelectCheckbox(),
              avatar,
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 4.h,
                  children: [
                    if (widget.message.contactType ==
                        UserContactTypeEnum.group)
                      Padding(
                        padding: .only(left: 6.w),
                        child: Text(
                          widget.message.sendUserNickname ?? '',
                          style: Theme.of(context).textTheme.labelMedium!
                              .copyWith(color: palette.textSecondary),
                        ),
                      ),
                    content,
                  ],
                ),
              ),
            ],
    );
  }

  // 构建主体内容
  Widget _buildMain() {
    final status = widget.message.status;
    if (status == MessageStatusEnum.sent.status) {
      return widget.message.messageType != MessageTypeEnum.systemNotice.type
          ? _buildMsg()
          : _buildSystemNotice(widget.message.messageContent);
    } else if (status == MessageStatusEnum.recalled.status) {
      return _buildSystemNotice(
        _isSelf ? '已撤回一条消息' : '${widget.message.sendUserNickname}已撤回一条消息',
      );
    }
    // 本地乐观发送中的消息：保留气泡，右侧显示"发送中"；失败的显示"发送失败 · 重试"
    if (widget.message.isLocalPending) {
      return Row(
        mainAxisAlignment: MainAxisAlignment.end,
        crossAxisAlignment: CrossAxisAlignment.center,
        spacing: 8.w,
        children: [
          _buildLocalStatus(),
          Flexible(
            child: Container(
              constraints: BoxConstraints(maxWidth: 250.w),
              child: Opacity(
                opacity: widget.message.localFailed ? 0.55 : 1,
                child: _buildMsgContent(),
              ),
            ),
          ),
          IgnorePointer(
            ignoring: widget.multiSelectMode,
            child: _buildAvatar(),
          ),
        ],
      );
    }
    return _buildSystemNotice('发送中');
  }

  // 本地消息状态：发送中转圈 / 发送失败可点击重试
  Widget _buildLocalStatus() {
    if (widget.message.localFailed) {
      return Semantics(
        button: true,
        label: '发送失败，点击重试',
        excludeSemantics: true,
        onTap: widget.onRetry,
        child: InkWell(
          onTap: widget.onRetry,
          customBorder: const CircleBorder(),
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: 48.w, minHeight: 48.h),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.error_outline,
                  color: AppPalette.of(context).dangerText,
                  size: 22.w,
                ),
                SizedBox(height: 2.h),
                Text(
                  '重试',
                  style: Theme.of(context).textTheme.labelSmall!.copyWith(
                    color: AppPalette.of(context).dangerText,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return SizedBox(
      width: 16.w,
      height: 16.w,
      child: const CircularProgressIndicator(strokeWidth: 2),
    );
  }

  // 是否是当前用户发送的消息
  bool get _isSelf =>
      _userController.userInfo.value?.userId == widget.message.sendUserId;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsetsGeometry.only(left: 12.w, right: 12.w, bottom: 12.h),
      child: _buildMain(),
    );
  }

  @override
  void dispose() {
    _contextMenuOverlay?.remove();
    _contextMenuOverlay = null;
    _textFocusNode.dispose();
    super.dispose();
  }
}

// 上下文菜单三角形绘制器
class ContextMenuArrowPainter extends CustomPainter {
  // 是否顶部可见
  final bool topVisible;

  ContextMenuArrowPainter({required this.topVisible});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.mediaMenuBg
      ..style = .fill;

    final path = Path();

    if (topVisible) {
      // 底部添加三角形
      // 移动到三角形顶部
      path.moveTo(size.width / 2, size.height + 10.w);
      path.lineTo(size.width / 2 - 7.w, size.height);
      path.lineTo(size.width / 2 + 7.w, size.height);
    } else {
      // 顶部添加三角形
      path.moveTo(size.width / 2, -10.w);
      path.lineTo(size.width / 2 - 7.w, 0);
      path.lineTo(size.width / 2 + 7.w, 0);
    }

    path.close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// 上下文菜单项
class ContextMenuItem {
  final IconData icon;
  final String text;
  final VoidCallback onTap;

  ContextMenuItem({
    required this.icon,
    required this.text,
    required this.onTap,
  });
}

// 语音播放动画图标(三条相位错开的跳动音波)
class _VoicePlayingIcon extends StatefulWidget {
  final Color color;

  const _VoicePlayingIcon({required this.color});

  @override
  State<_VoicePlayingIcon> createState() => _VoicePlayingIconState();
}

class _VoicePlayingIconState extends State<_VoicePlayingIcon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    )..repeat();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 系统开启“移除动画”时停止跳动，保留静态音波
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: List.generate(3, (index) {
            // 相位错开的三条音波
            final t = (sin(_controller.value * 2 * pi + index * 2) + 1) / 2;
            final height = 5.w + t * 9.w;
            return Container(
              width: 3.w,
              height: height,
              margin: EdgeInsets.only(right: 3.w),
              decoration: BoxDecoration(
                color: widget.color,
                borderRadius: BorderRadius.circular(2.r),
              ),
            );
          }),
        );
      },
    );
  }
}
