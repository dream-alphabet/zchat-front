import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart' hide MultipartFile;
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:zchat/api/chat.dart';
import 'package:zchat/api/contact.dart';
import 'package:zchat/common/animation.dart';
import 'package:zchat/common/constants.dart';
import 'package:zchat/common/emoji.dart';
import 'package:zchat/common/event_bus.dart';
import 'package:zchat/common/icon.dart';
import 'package:zchat/common/toast.dart';
import 'package:zchat/common/utils.dart';
import 'package:zchat/common/voice_player.dart';
import 'package:zchat/common/websocket.dart';
import 'package:zchat/model/chat.dart';
import 'package:zchat/model/contact.dart';
import 'package:zchat/model/enums/chat.dart';
import 'package:zchat/model/enums/contact.dart';
import 'package:zchat/model/enums/group.dart';
import 'package:zchat/pages/chat/widgets/chat_message.dart';
import 'package:zchat/pages/contact/contact_select.dart';
import 'package:zchat/routes/index.dart' show routeObserver;
import 'package:zchat/stores/contact.dart';
import 'package:zchat/stores/message.dart';
import 'package:zchat/stores/session.dart';
import 'package:zchat/stores/token.dart';
import 'package:zchat/stores/user.dart';
import 'package:zchat/widgets/dialog.dart';
import 'package:zchat/widgets/adaptive_content.dart';
import 'package:zchat/widgets/modal.dart';
import 'package:zchat/widgets/page_header.dart';
import 'package:zchat/theme/app_theme.dart';
import 'package:get_storage/get_storage.dart';

// 聊天消息页面
class ChatMessagePage extends StatefulWidget {
  const ChatMessagePage({super.key});

  @override
  State<ChatMessagePage> createState() => _ChatMessagePageState();
}

class _ChatMessagePageState extends State<ChatMessagePage> with RouteAware {
  // 路由订阅状态：从上层页面返回时恢复当前活跃会话
  bool _routeSubscribed = false;
  // 联系人id(用户/群聊)
  String _contactId = '';

  // 联系人类型
  int _contactType = UserContactTypeEnum.user;

  // 会话id
  String _sessionId = '';

  // sessionId 解析前先缓存实时消息，解析后按会话过滤回放
  final List<ChatMessageRes> _pendingSessionMessages = [];
  static const int _maxPendingSessionMessages = 200;

  // 消息store
  final _messageStore = Get.find<MessageController>();

  // 会话store
  final _sessionStore = Get.find<ChatSessionStore>();

  // 联系人store
  final _userContactController = Get.find<UserContactController>();

  // 联系人信息
  ContactInfoRes? _contactInfo;
  // 拉黑期间双方都不能发起通话
  bool get _callsBlocked {
    final status = _contactInfo?.contactStatus;
    return status == UserContactStatusEnum.blocked ||
        status == UserContactStatusEnum.beBlocked;
  }

  // 联系人名称
  String get _contactName {
    final contact = _userContactController.findUserContact(
      _contactId,
      _contactType,
    );
    if (contact == null) {
      // 被对方删除后联系人列表不再包含对方，但历史会话仍可显示对方昵称
      return _contactInfo?.contactName ?? '';
    }
    return contact.contactName;
  }

  // 是否显示表情区域
  bool _showEmotion = false;

  // 是否显示更多区域
  bool _showMore = false;
  // “更多”面板是否展开第二行（视频/录像/视频通话/名片）

  // 是否显示语音
  bool _showVoice = false;

  // 消息输入框控制器
  final _messageController = TextEditingController();

  // 按会话保存未发送草稿（key: chat_draft_<sessionId>）
  final _draftStorage = GetStorage();
  // sessionId 晚到位（如从通讯录进新群）时先用联系人维度暂存，到位后迁移，避免输入/失败消息丢失
  String get _fallbackDraftKey =>
      'chat_draft_contact_${_contactType}_$_contactId';
  String get _draftKey => chatDraftKey(
    sessionId: _sessionId,
    contactType: _contactType,
    contactId: _contactId,
  );
  // 失败消息的持久化 key，同样以 chat_draft_ 开头，退出登录时统一清理
  String get _failedKey => '${_draftKey}_failed';
  // 输入防抖：停止输入 350ms 后落盘，dispose 前 flush
  Timer? _draftSaveTimer;
  String? _pendingDraft;
  bool _failedMessagesRestored = false;

  // 恢复草稿（sessionId 为空时使用联系人 fallback key）
  void _restoreDraft() {
    final draft = readChatDraft(
      _draftStorage,
      sessionId: _sessionId,
      contactType: _contactType,
      contactId: _contactId,
    );
    if (!_isSendingText &&
        draft != null &&
        draft.isNotEmpty &&
        _messageController.text.isEmpty) {
      _messageController.text = draft;
      _msg = draft;
      _pendingDraft = null;
    }
    if (!_failedMessagesRestored) {
      _failedMessagesRestored = true;
      _restoreFailedMessages();
    }
  }

  // sessionId 晚到位（如从通讯录进群）：恢复旧草稿，并把补齐前已输入的新内容补存，不覆盖用户输入
  void _syncDraftAfterSessionResolved() {
    _migrateFallbackDrafts();
    _restoreDraft();
    final text = _messageController.text;
    if (text.isNotEmpty) {
      _draftSaveTimer?.cancel();
      _draftSaveTimer = null;
      _pendingDraft = null;
      _saveDraft(text);
    }
  }

  // 把 sessionId 未知期间按联系人暂存的草稿/失败消息迁移到会话 key，非空 fallback 草稿优先
  void _migrateFallbackDrafts() {
    if (_sessionId.isEmpty) return;
    final fallback = _fallbackDraftKey;
    final draft = _draftStorage.read<String>(fallback);
    if (draft != null) {
      final existing = _draftStorage.read<String>(_draftKey);
      final chosen = chooseDraftAfterSessionResolved(
        existing: existing,
        fallback: draft,
      );
      if (chosen != null) {
        if (chosen != existing) {
          _draftStorage.write(_draftKey, chosen);
        }
      } else if (existing != null) {
        _draftStorage.remove(_draftKey);
      }
      _draftStorage.remove(fallback);
    }
    final fallbackFailedKey = '${fallback}_failed';
    final failed = _draftStorage.read<String>(fallbackFailedKey);
    if (failed != null) {
      final merged = decodeFailedDrafts(_draftStorage.read<String>(_failedKey));
      for (final item in decodeFailedDrafts(failed)) {
        final id = item['clientMsgId'];
        if (id == null || !merged.any((e) => e['clientMsgId'] == id)) {
          merged.add(item);
        }
      }
      if (merged.isEmpty) {
        _draftStorage.remove(_failedKey);
      } else {
        _draftStorage.write(_failedKey, jsonEncode(merged));
      }
      _draftStorage.remove(fallbackFailedKey);
    }
    chatDraftRevision.value++;
  }

  // 输入变化时防抖保存草稿，最多 2000 字由输入框 formatter 保证
  void _scheduleSaveDraft(String value) {
    _pendingDraft = value;
    _draftSaveTimer?.cancel();
    _draftSaveTimer = Timer(const Duration(milliseconds: 350), _flushDraft);
  }

  void _flushDraft() {
    _draftSaveTimer?.cancel();
    _draftSaveTimer = null;
    final value = _pendingDraft;
    _pendingDraft = null;
    if (value != null) {
      _saveDraft(value);
    }
  }

  void _saveDraft(String value) {
    if (tokenManager.getToken().isEmpty) return;
    if (value.isEmpty) {
      if (_draftStorage.read<String>(_draftKey) == null) return;
      _draftStorage.remove(_draftKey);
    } else {
      if (_draftStorage.read<String>(_draftKey) == value) return;
      _draftStorage.write(_draftKey, value);
    }
    chatDraftRevision.value++;
  }

  // 发送成功后只清理仍是本次文本的草稿，避免清掉等待期间新输入的草稿
  void _clearDraftIfMatches(String sentText) {
    if (_draftStorage.read<String>(_draftKey) == sentText) {
      _draftStorage.remove(_draftKey);
      chatDraftRevision.value++;
    }
  }

  // 发送失败消息持久化：离开页面/重启后仍恢复为可重试的失败气泡
  bool _persistFailedMessage(ChatMessageRes local) {
    if (local.clientMsgId == null || tokenManager.getToken().isEmpty) {
      return false;
    }
    final next = upsertFailedDraft(_draftStorage.read<String>(_failedKey), {
      'clientMsgId': local.clientMsgId,
      'messageType': local.messageType,
      'messageContent': local.messageContent,
      'data': local.data,
      if (local.localFilePath != null) 'localFilePath': local.localFilePath,
      if (local.fileName != null) 'fileName': local.fileName,
      if (local.fileType != null) 'fileType': local.fileType,
      if (local.fileSize != null) 'fileSize': local.fileSize,
    });
    _draftStorage.write(_failedKey, next);
    return true;
  }

  void _removeFailedMessage(ChatMessageRes local) {
    if (local.clientMsgId == null) return;
    final raw = _draftStorage.read<String>(_failedKey);
    final next = removeFailedDraft(raw, local.clientMsgId);
    if (next == null) {
      _draftStorage.remove(_failedKey);
    } else if (next != raw) {
      _draftStorage.write(_failedKey, next);
    }
  }

  void _restoreFailedMessages() {
    final raw = _draftStorage.read<String>(_failedKey);
    final items = decodeFailedDrafts(raw);
    if (raw != null && items.isEmpty) {
      // 损坏的失败消息草稿，直接丢弃避免每次进入都解析失败
      _draftStorage.remove(_failedKey);
      return;
    }
    if (items.isEmpty) return;
    final existingClientIds = _msgList
        .map((m) => m.clientMsgId)
        .whereType<String>()
        .toSet();
    final restored = <ChatMessageRes>[];
    for (final item in items) {
      final rawClientMsgId = item['clientMsgId'];
      final rawContent = item['messageContent'];
      if (rawClientMsgId is! String || rawContent is! String) continue;
      final clientMsgId = rawClientMsgId;
      if (existingClientIds.contains(clientMsgId)) continue;
      final content = rawContent;
      final messageType = item['messageType'];
      final data = item['data'];
      final local =
          ChatMessageRes.localPending(
              messageId: _localMessageId--,
              sessionId: _sessionId,
              messageType: messageType is int
                  ? messageType
                  : MessageTypeEnum.text.type,
              messageContent: content,
              sendUserId: _userController.userInfo.value?.userId,
              sendUserNickname: _userController.userInfo.value?.nickname,
              contactId: _contactId,
              contactType: _contactType,
              data: data is String ? data : null,
              fileName: item['fileName'] is String
                  ? item['fileName'] as String
                  : null,
              fileType: item['fileType'] is int
                  ? item['fileType'] as int
                  : null,
              fileSize: item['fileSize'] is int
                  ? item['fileSize'] as int
                  : null,
              localFilePath: item['localFilePath'] is String
                  ? item['localFilePath'] as String
                  : null,
            )
            ..clientMsgId = clientMsgId
            ..localSending = false
            ..localFailed = true;
      restored.add(local);
    }
    if (restored.isNotEmpty) {
      _msgList = [...restored, ..._msgList];
    }
  }

  // 消息输入框焦点控制器
  final _messageFocusNode = FocusNode();

  // 文本消息(ValueNotifier配合ValueListenableBuilder让输入行局部重建, 避免每次按键setState重建整个页面)
  final _msgNotifier = ValueNotifier<String>('');
  String get _msg => _msgNotifier.value;
  set _msg(String value) => _msgNotifier.value = value;

  // 是否显示机器人输入中气泡
  bool _showTyping = false;
  // 输入中气泡超时定时器
  Timer? _typingTimer;

  // 页码
  final _page = 1;

  // 每页条数
  final _pageSize = 15;

  // 最大消息id
  int? _maxMessageId;

  // 是否正在请求
  bool _isLoading = false;

  // 首次加载失败（用于展示重试按钮，和"确实没有消息"区分）
  bool _loadFailed = false;
  // 当前会话至少成功加载过一页消息后，才允许清除本地未读
  bool _messagesLoaded = false;

  // 消息列表请求序号，旧请求晚到时丢弃，避免与清空重载/定位互相覆盖
  int _msgRequestSeq = 0;
  // 重连时用户正在看历史，回到最新位置后再补拉最新页，避免丢掉已加载历史
  bool _needsLatestRefresh = false;

  // 是否还有更多数据
  bool _hasMore = true;

  // 消息列表
  List<ChatMessageRes> _msgList = [];

  // 消息列表滚动控制器
  final _msgListController = ScrollController();

  // 定位目标消息id（搜索聊天记录跳转）
  int? _targetMessageId;
  // 定位后高亮的消息id
  int? _highlightMessageId;
  // 是否处于定位模式（显示回到最新悬浮条）
  bool _isLocated = false;
  // 消息GlobalKey（用于定位滚动）
  final Map<int, GlobalKey> _messageKeys = {};

  // 滚动加载防抖
  final _scrollDebouncer = Debouncer(timeout: Duration(milliseconds: 200));

  // 监听websocket服务器推送的消息
  late StreamSubscription<ServerMsgEvent> _streamSubscription;

  final _userController = Get.find<UserController>();

  // 录音器
  final _audioRecorder = AudioRecorder();

  // 是否正在录音
  bool _isRecording = false;

  // 是否处于取消发送状态(上滑)
  bool _recordCanceled = false;

  // 录音文件路径
  String _recordPath = '';

  // 录音时长(秒)
  int _recordDuration = 0;

  // 录音计时器
  Timer? _recordTimer;

  // 按住时手指起始y坐标(用于判断上滑取消)
  double _pressStartDy = 0;

  // 录音是否已结束(防止重复触发发送)
  bool _recordFinished = false;

  // 手指是否还按在按钮上(用于取消异步启动中的录音)
  bool _pressActive = false;

  // 是否正在申请权限/启动录音（按下后立即给反馈，不留 1~2 秒空白）
  bool _isStartingRecord = false;

  // 是否多选模式
  bool _multiSelect = false;

  // 已选消息id集合
  final Set<int> _selectedIds = {};

  // 是否正在转发(防重复发送)
  bool _isForwarding = false;
  // 是否正在发送文本(防重复发送)
  bool _isSendingText = false;

  // 根据文件后缀获取文件类型
  FileTypeEnum _getFileType(String filePath) {
    final index = filePath.lastIndexOf('.');
    // 没有后缀名，默认其他文件
    if (index == -1) {
      return FileTypeEnum.file;
    }
    // 后缀名统一转小写，兼容 IMG_0001.JPG 这类大写后缀
    final ext = filePath.substring(index + 1).toLowerCase();
    if (GlobalConstants.imageFormats.contains(ext)) {
      return FileTypeEnum.image;
    } else if (GlobalConstants.videoFormats.contains(ext)) {
      return FileTypeEnum.video;
    }
    return FileTypeEnum.file;
  }

  // 会话列表最后一条消息文案（群聊带发送者昵称前缀，与服务端/WS 推送一致）
  String _lastMessageText(ChatMessageRes msg, int contactType) {
    if (contactType == UserContactTypeEnum.group &&
        msg.messageType != MessageTypeEnum.systemNotice.type) {
      final nickname =
          msg.sendUserNickname ?? _userController.userInfo.value?.nickname;
      if (nickname != null && nickname.isNotEmpty) {
        return '$nickname: ${msg.messageContent}';
      }
    }
    return msg.messageContent;
  }

  // 校验文件大小
  bool _validateFileSize(FileTypeEnum fileType, int fileSize) {
    switch (fileType) {
      case FileTypeEnum.image:
        if (fileSize > GlobalConstants.imageMaxSize) {
          ToastUtils.showGlobalToast(
            msg: '图片不能大于${GlobalConstants.imageMaxMB}MB',
          );
          return false;
        }
        return true;
      case FileTypeEnum.video:
        if (fileSize > GlobalConstants.videoMaxSize) {
          ToastUtils.showGlobalToast(
            msg: '视频不能大于${GlobalConstants.videoMaxMB}MB',
          );
          return false;
        }
        return true;
      case FileTypeEnum.file:
        if (fileSize > GlobalConstants.fileMaxSize) {
          ToastUtils.showGlobalToast(
            msg: '文件不能大于${GlobalConstants.fileMaxMB}MB',
          );
          return false;
        }
        return true;
    }
  }

  // 发送/转发成功后统一更新消息列表和会话预览，避免各入口各写一遍
  void _appendSentMessage(ChatMessageRes msg, {int? contactType}) {
    if (msg.sessionId == _sessionId) {
      setState(() {
        _msgList.insert(0, msg);
      });
      _scrollToBottom();
    }
    _sessionStore.updateLastMessage(
      msg.sessionId,
      _lastMessageText(msg, contactType ?? _contactType),
      msg.sendTime,
    );
  }

  // 创建本地待发送消息（负数 id，不和服务端冲突；clientMsgId 供重试幂等）
  ChatMessageRes _makeLocalPending({
    required int messageType,
    required String messageContent,
    String? data,
    String? localFilePath,
    String? fileName,
    int? fileType,
    int? fileSize,
  }) {
    final local = ChatMessageRes.localPending(
      messageId: _localMessageId--,
      sessionId: _sessionId,
      messageType: messageType,
      messageContent: messageContent,
      sendUserId: _userController.userInfo.value?.userId,
      sendUserNickname: _userController.userInfo.value?.nickname,
      contactId: _contactId,
      contactType: _contactType,
      data: data,
      fileName: fileName,
      fileType: fileType,
      fileSize: fileSize,
      localFilePath: localFilePath,
    );
    local.clientMsgId =
        '${DateTime.now().microsecondsSinceEpoch}-${-local.messageId}';
    return local;
  }

  // 非文本消息先上屏再上传；失败保留气泡与本地文件，点击可重试
  Future<void> _sendLocalMessage(
    ChatMessageRes local, {
    MultipartFile? file,
  }) async {
    if (!mounted) return;
    setState(() {
      _msgList.insert(0, local);
    });
    _scrollToBottom();
    final sent = await _uploadLocalMessage(local, file: file);
    if (sent && mounted) _scrollToBottom();
  }

  // 发送/重试共用：上传、成功替换与失败持久化
  Future<bool> _uploadLocalMessage(
    ChatMessageRes local, {
    MultipartFile? file,
  }) async {
    try {
      final msg = await sendMessageApi(
        SendMsgReq(
          contactId: _contactId,
          contactType: _contactType,
          messageType: local.messageType,
          messageContent: local.messageContent,
          data: local.data,
          file: file,
          clientMsgId: local.clientMsgId,
        ),
      );
      _removeFailedMessage(local);
      unawaited(_deleteLocalTemp(local));
      if (!mounted) return false;
      setState(() {
        final reconciled = reconcileLocalWithServer(_msgList, local, msg);
        if (!_msgList.contains(reconciled)) {
          _msgList.insert(0, reconciled);
        }
      });
      _sessionStore.updateLastMessage(
        _sessionId,
        _lastMessageText(msg, _contactType),
        msg.sendTime,
      );
      return true;
    } catch (_) {
      // request.dart 已弹错误提示；保留本地气泡并持久化，点击重试
      _persistFailedMessage(local);
      if (!mounted) return false;
      setState(() {
        local.localSending = false;
        local.localFailed = true;
      });
      return false;
    }
  }

  // 只有语音录音是应用临时文件：成功发送后清理；失败保留以支持重试
  Future<void> _deleteLocalTemp(ChatMessageRes local) async {
    final path = local.localFilePath;
    if (local.messageType != MessageTypeEnum.voice.type ||
        path == null ||
        path.isEmpty) {
      return;
    }
    try {
      await File(path).delete();
    } catch (_) {}
  }

  // 发送文件消息
  void _sendFile() async {
    // 选择文件(可以选择多个)
    final result = await FilePicker.pickFiles();
    // 用户选择了文件
    if (result != null && result.files.isNotEmpty) {
      final files = result.files;
      for (final file in files) {
        // 文件路径
        final filePath = file.path ?? '';
        if (filePath.isEmpty) continue;
        // 文件大小
        final fileSize = file.size;
        // 文件名
        final filename = file.name;
        // 文件类型
        final fileType = _getFileType(filePath);
        // 校验文件大小（单个超限只跳过它，不影响后面选中的文件）
        if (!_validateFileSize(fileType, fileSize)) {
          continue;
        }
        final local = _makeLocalPending(
          messageType: MessageTypeEnum.file.type,
          messageContent: fileType.messageContent,
          localFilePath: filePath,
          fileName: filename,
          fileType: fileType.type,
          fileSize: fileSize,
        );
        final MultipartFile multipart;
        try {
          multipart = await MultipartFile.fromFile(
            filePath,
            filename: filename,
          );
        } catch (_) {
          // 读取文件失败，单个文件跳过不影响后续文件
          continue;
        }
        await _sendLocalMessage(local, file: multipart);
        if (!mounted) return;
      }
    }
  }

  // 发送图片或视频消息(相册/摄像头共用)
  void _sendMedia({
    required ImageSource source,
    required String mediaType,
  }) async {
    // 相册需要先申请读取权限
    if (source == ImageSource.gallery) {
      final status = await requestGalleryPermission();
      if (status.isDenied) {
        ToastUtils.showGlobalToast(msg: '没有权限');
        return;
      }
    }
    final picker = ImagePicker();
    XFile? media;
    if (mediaType == 'image') {
      media = source == ImageSource.camera
          ? await picker.pickImage(
              source: source,
              maxWidth: 240.w,
              maxHeight: 500.w,
            )
          : await picker.pickImage(source: source);
    } else if (mediaType == 'video') {
      media = source == ImageSource.camera
          ? await picker.pickVideo(
              source: source,
              maxDuration: Duration(minutes: 5),
            )
          : await picker.pickVideo(source: source);
    }
    if (media == null) return;
    final filePath = media.path;
    final fileSize = await media.length();
    final filename = media.name;
    final fileType = _getFileType(filePath);
    if (!_validateFileSize(fileType, fileSize)) {
      return;
    }
    final multipart = await MultipartFile.fromFile(
      filePath,
      filename: filename,
    );
    final local = _makeLocalPending(
      messageType: MessageTypeEnum.file.type,
      messageContent: fileType.messageContent,
      localFilePath: filePath,
      fileName: filename,
      fileType: fileType.type,
      fileSize: fileSize,
    );
    await _sendLocalMessage(local, file: multipart);
  }

  // 发送个人名片
  Future<void> _sendPersonCard(PersonCardData contact) async {
    final local = _makeLocalPending(
      messageType: MessageTypeEnum.personCard.type,
      messageContent: MessageTypeEnum.personCard.messageContent,
      data: jsonEncode(contact.toJson()),
    );
    await _sendLocalMessage(local);
  }

  // 选择联系人
  void _selectContact() async {
    // 跳转到联系人选择页面选择联系人
    Navigator.push(
      context,
      RouteUtils.slideUp(
        (ctx) => ContactSelectPage(
          onSelect: (contact) async {
            final receiver = _userContactController.findUserContact(
              _contactId,
              _contactType,
            );
            if (receiver == null) {
              ToastUtils.showGlobalToast(msg: '联系人未找到');
              return false;
            }
            final contactData = PersonCardData(
              contactId: contact.contactId,
              contactType: contact.contactType,
              // 机器人等无原始名称的联系人回退到contactName(备注)
              contactName: contact.originName ?? contact.contactName,
            );
            final result = await showSendConfirmModal(
              context,
              receiver,
              contactData,
            );
            // 用户是否点击发送按钮
            final confirm = result != null && result;
            // 用户点击了确认发送
            if (confirm) {
              await _sendPersonCard(contactData);
            }
            return confirm;
          },
        ),
      ),
    );
  }

  // 发起视频通话
  void _makeVideoCall() async {
    // 发送消息（失败时 request.dart 已弹提示，如对方不在线/对方忙）
    final ChatMessageRes msg;
    try {
      msg = await sendMessageApi(
        SendMsgReq(
          contactId: _contactId,
          contactType: _contactType,
          messageType: MessageTypeEnum.videoCall.type,
          messageContent: MessageTypeEnum.videoCall.messageContent,
        ),
      );
    } catch (_) {
      return;
    }
    if (!mounted) return;
    _appendSentMessage(msg);
    // 前往视频通话页面
    Navigator.pushNamed(
      context,
      RoutePath.videoCall,
      arguments: {
        'isCaller': true,
        'contactId': _contactId,
        'messageId': msg.messageId,
      },
    );
  }

  // 发起语音通话
  void _makeVoiceCall() async {
    // 发送消息（失败时 request.dart 已弹提示，如对方不在线/对方忙）
    final ChatMessageRes msg;
    try {
      msg = await sendMessageApi(
        SendMsgReq(
          contactId: _contactId,
          contactType: _contactType,
          messageType: MessageTypeEnum.voiceCall.type,
          messageContent: MessageTypeEnum.voiceCall.messageContent,
        ),
      );
    } catch (_) {
      return;
    }
    if (!mounted) return;
    _appendSentMessage(msg);
    // 前往视频通话页面
    Navigator.pushNamed(
      context,
      RoutePath.voiceCall,
      arguments: {
        'isCaller': true,
        'contactId': _contactId,
        'messageId': msg.messageId,
      },
    );
  }

  // 处理视频/语音通话事件
  void _onVideoOrVoiceCall(MessageTypeEnum messageType) {
    if (messageType == MessageTypeEnum.videoCall) {
      _makeVideoCall();
    } else if (messageType == MessageTypeEnum.voiceCall) {
      _makeVoiceCall();
    }
  }

  // 视频通话
  void _videoCall() {
    // 显示ActionSheet
    showMyBottomSheet(context, [
      SheetItem('视频通话', _makeVideoCall),
      SheetItem('语音通话', _makeVoiceCall),
    ]);
  }

  @override
  void initState() {
    super.initState();
    // 接收联系人id和联系人类型参数
    Future.microtask(() {
      if (ModalRoute.of(context) != null) {
        final params =
            ModalRoute.of(context)!.settings.arguments as Map<String, dynamic>;
        _contactId = params['contactId'];
        _contactType = params['contactType'];
        _sessionId = params['sessionId'];
        _syncDraftAfterSessionResolved();
        _targetMessageId = params['targetMessageId'] as int?;
        // 设置当前活跃会话id
        setActiveSession(
          _sessionId,
          atLatest: _targetMessageId == null || _targetMessageId! <= 0,
        );
        _getContactInfo();
        // 搜索跳转定位模式：从目标消息所在页加载并定位
        if (_targetMessageId != null && _targetMessageId! > 0) {
          _loadAroundMessage(_targetMessageId!);
        } else {
          _getMsgList().then((_) {
            _scrollToBottom();
          });
        }
        _msgListController.addListener(() {
          _syncActiveSessionAtLatest();
          // 当用户滚动到最旧的一条消息时才加载更多历史消息
          // reverse列表中 extentAfter=0 意味着已经滑到底部(最旧消息)
          if (_msgListController.position.extentAfter < 1) {
            _scrollDebouncer.run(_getMsgList);
          }
        });
      }
    });
    // 监听服务器推送消息事件
    _streamSubscription = eventBus.on<ServerMsgEvent>().listen((event) {
      // WebSocket 重连成功：当前聊天页补拉断线期间漏掉的最新消息
      if (event.type == ServerMsgType.reconnected) {
        if (_contactId.isNotEmpty && _sessionId.isNotEmpty && !_isLocated) {
          if (_isAtLatest) {
            unawaited(_getMsgList(latest: true));
          } else {
            _needsLatestRefresh = true;
          }
        }
        if (mounted && _contactId.isNotEmpty) {
          unawaited(_getContactInfo(closeIfMissing: false));
        }
        return;
      }
      // 群聊解散
      if (event.type == ServerMsgType.dissolveGroup) {
        final message = event.msg as ChatMessageRes;
        // 不是当前会话
        if (message.sessionId != _sessionId) {
          return;
        }
        setState(() {
          // 设置当前群聊状态为已解散
          _contactInfo?.groupStatus = GroupStatusEnum.dissolve;
          // 插入消息
          _msgList.insert(0, message);
        });
        _scrollToBottom();
        // 页面被上层页面覆盖时不弹窗，避免与上层页面自己的返回流程竞争
        if (ModalRoute.of(context)?.isCurrent ?? false) {
          showPromptDialog(context, '当前群聊已解散');
        }
        return;
      }
      // 删除联系人/退出群聊：当前打开的会话已失效，提示后退出页面
      if (event.type == ServerMsgType.deleteContact) {
        final data = event.msg;
        final contactId = data is Map ? data['contactId'] : null;
        if (contactId != _contactId) {
          return;
        }
        // 被上层页面覆盖时由发起操作的页面负责返回，不弹窗不 pop
        if (ModalRoute.of(context)?.isCurrent != true) {
          return;
        }
        showPromptDialog(context, '你已不在该会话中').whenComplete(() {
          if (mounted) Navigator.pop(context);
        });
        return;
      }
      // 同步拉黑/解除拉黑后的联系人状态
      if (event.type == ServerMsgType.contactStatusUpdate) {
        final data = event.msg;
        if (data is Map && data['contactId'] == _contactId) {
          final status = data['status'];
          if (status is int && mounted) {
            if (_contactInfo == null) {
              unawaited(_getContactInfo(closeIfMissing: false));
            } else {
              setState(() {
                _contactInfo?.contactStatus = status;
              });
            }
          }
        }
        return;
      }
      // 更新群聊信息
      if (event.type == ServerMsgType.updateGroup) {
        // 修改群聊名称
        setState(() {});
        return;
      }
      // 有消息撤回
      if (event.type == ServerMsgType.recallMessage) {
        final message = _msgList.firstWhereOrNull(
          (msg) => msg.messageId == event.msg.messageId,
        );
        if (message != null) {
          // 正在播放被撤回的语音时立即停止
          if (VoicePlayer.instance.playingKey.value == '${message.messageId}') {
            unawaited(VoicePlayer.instance.stop());
          }
          setState(() {
            message.status = MessageStatusEnum.recalled.status;
          });
        }
        return;
      }
      // 机器人输入中状态
      if (event.type == ServerMsgType.aiTyping) {
        final typingSessionId =
            (event.msg as Map<String, dynamic>)['sessionId'];
        if (typingSessionId != _sessionId) {
          return;
        }
        setState(() {
          _showTyping = true;
        });
        // 30秒超时自动隐藏(防御AI卡死)
        _typingTimer?.cancel();
        _typingTimer = Timer(const Duration(seconds: 30), () {
          if (!mounted) return;
          setState(() {
            _showTyping = false;
          });
        });
        return;
      }
      // 消息类型不是聊天消息，直接返回
      if (event.type != ServerMsgType.chat) {
        return;
      }
      // 消息内容
      final msg = event.msg as ChatMessageRes;
      if (_sessionId.isEmpty) {
        if (_pendingSessionMessages.length < _maxPendingSessionMessages) {
          _pendingSessionMessages.add(msg);
        }
        return;
      }
      _handleChatMessage(msg);
    });
  }

  // 处理当前会话的实时聊天消息
  void _handleChatMessage(ChatMessageRes msg) {
    // 只处理当前打开的会话，避免把其他会话的推送消息插进当前聊天记录
    if (!isMessageInSession(msg, _sessionId)) {
      return;
    }
    // webrtc信令消息：通话挂断时更新本地通话消息的data（实时显示通话状态）
    if (msg.messageType == MessageTypeEnum.rtcSignal.type) {
      _updateCallMessageData(msg);
      return;
    }
    // 如果是当前用户发送的，也不处理
    if (msg.sendUserId != _userController.userInfo.value?.userId) {
      // 收到回复, 隐藏输入中气泡
      if (_showTyping) {
        _typingTimer?.cancel();
        setState(() {
          _showTyping = false;
        });
      }
      setState(() {
        if (!_msgList.any((m) => m.messageId == msg.messageId)) {
          _msgList.insert(0, msg);
        }
      });
      // 如果滚动offset大于200，说明当前用户正在浏览历史消息，不应滚动到底部
      if (_msgListController.offset < 200.w) {
        _scrollToBottom();
      }
    }
  }

  // 处理通话挂断信令，更新本地通话消息的data（通话状态/时长）
  void _updateCallMessageData(ChatMessageRes msg) {
    // 只处理挂断信令
    final signal = jsonDecode(msg.messageContent);
    if (signal['type'] != RTCSignalEnum.callEnd) {
      return;
    }
    // 信令数据中的通话消息id
    final messageId = signal['data']?['messageId'];
    if (messageId == null) {
      return;
    }
    // 在本地消息列表中找到对应的通话消息并更新data
    final index = _msgList.indexWhere((m) => m.messageId == messageId);
    if (index == -1) {
      return;
    }
    setState(() {
      _msgList[index].data = msg.data;
    });
  }

  // 撤回成功后仅当被撤回的是最新一条才更新会话预览
  void _onMessageRecalled(ChatMessageRes message) {
    _sessionStore.updateLastMessageOnRecall(_msgList, message);
  }

  // 获取消息列表，返回是否加载成功（失败时调用方不再继续翻页）
  Future<bool> _getMsgList({
    bool clear = false,
    bool latest = false,
    int? page,
  }) async {
    // 清空重载（回到最新/定位）必须绕开旧的 _hasMore 和 _isLoading 状态
    if (!clear && !latest && (_isLoading || !_hasMore)) {
      return false;
    }
    if (latest && (_contactId.isEmpty || _sessionId.isEmpty)) {
      return false;
    }
    final requestSeq = ++_msgRequestSeq;
    _isLoading = true;
    // 加载更多时在底部显示转圈（首屏空列表的加载态由 _buildMessageList 处理）
    if (mounted) setState(() {});
    try {
      // 清空模式（定位加载）：重置最大消息id
      if (clear) {
        final localPending = _msgList.where((m) => m.isLocalPending).toList();
        _msgList
          ..clear()
          ..addAll(localPending);
        _maxMessageId = null;
        _hasMore = true;
      }
      // 如果已经存在消息，游标取最旧的服务端消息（本地占位消息的负 id 不参与分页）
      // 重连补拉最新一页时传 null 游标，且不清空本地失败/待发送消息
      _maxMessageId = latest ? null : lastServerMessageId(_msgList);
      final res = await getMessageListApi(
        GetMsgListReq(
          page: page ?? _page,
          pageSize: _pageSize,
          contactId: _contactId,
          maxMessageId: _maxMessageId,
        ),
      );
      if (!mounted || requestSeq != _msgRequestSeq) return false;
      _loadFailed = false;
      final list = res.list.map((msg) => ChatMessageRes.fromJson(msg)).toList();
      _dropFailedDraftsFoundInHistory(list);
      // 搜索定位只加载旧消息页，不能把会话标成已读；回到最新页并加载成功后再清未读
      if (!_isLocated) {
        for (final msg in list) {
          _messageStore.noteSessionMessage(_sessionId, msg.messageId);
        }
        _messagesLoaded = true;
        _markSessionRead();
      }
      if (latest) {
        // 旧历史可能和最新一页之间隔着离线期间的消息，保留本地占位并重新分页
        final localPending = _msgList.where((m) => m.isLocalPending).toList();
        _msgList = mergeMessagesById(localPending, list);
        _maxMessageId = lastServerMessageId(_msgList);
        _hasMore = list.isNotEmpty;
        _needsLatestRefresh = false;
        setState(() {});
        return true;
      }
      if (list.isEmpty) {
        _hasMore = false;
        setState(() {});
        return true;
      }
      // 与本地已插入的实时/发送消息按 messageId 去重合并，保持从大到小排序
      _msgList = mergeMessagesById(_msgList, list);
      setState(() {});
      return true;
    } catch (e) {
      if (requestSeq != _msgRequestSeq) return false;
      _loadFailed = true;
      if (mounted) setState(() {});
      // 请求失败（request.dart已弹出错误提示），打印日志便于排查
      print('加载消息列表失败: $e');
      return false;
    } finally {
      // 只有最新请求才能复位加载状态，避免旧请求覆盖新加载状态
      if (requestSeq == _msgRequestSeq) {
        _isLoading = false;
      }
    }
  }

  // 历史里已出现同 clientMsgId 的消息，说明之前失败/响应丢失的那条其实已落库：去掉失败气泡和失败草稿
  void _dropFailedDraftsFoundInHistory(Iterable<ChatMessageRes> serverList) {
    final ids = serverList
        .map((m) => m.clientMsgId)
        .whereType<String>()
        .toSet();
    if (ids.isEmpty) return;
    final removed = _msgList
        .where(
          (m) =>
              m.localFailed &&
              m.clientMsgId != null &&
              ids.contains(m.clientMsgId),
        )
        .toList();
    _msgList.removeWhere(
      (m) =>
          m.localFailed && m.clientMsgId != null && ids.contains(m.clientMsgId),
    );
    for (final m in removed) {
      unawaited(_deleteLocalTemp(m));
    }
    final raw = _draftStorage.read<String>(_failedKey);
    final next = removeFailedDrafts(raw, ids);
    if (next == null) {
      _draftStorage.remove(_failedKey);
    } else if (next != raw) {
      _draftStorage.write(_failedKey, next);
    }
  }

  // 获取联系人信息
  void _markSessionRead() {
    if (_messagesLoaded &&
        !_isLocated &&
        activeSessionAtLatest &&
        _sessionId.isNotEmpty) {
      _messageStore.clearSessionUnreadCount(_sessionId);
    }
  }

  bool get _isAtLatest =>
      !_isLocated &&
      (!_msgListController.hasClients || _msgListController.offset < 50.w);

  void _syncActiveSessionAtLatest() {
    if (_sessionId.isEmpty || activeSessionId != _sessionId) {
      return;
    }
    final atLatest = _isAtLatest;
    setActiveSessionAtLatest(atLatest);
    if (atLatest) {
      _markSessionRead();
      if (_needsLatestRefresh) {
        _needsLatestRefresh = false;
        unawaited(_getMsgList(latest: true));
      }
    }
  }

  Future<void> _getContactInfo({bool closeIfMissing = true}) async {
    try {
      final contactInfo = await getContactInfoApi(_contactId);
      if (!mounted) return;
      // 结果为空
      if (contactInfo == null) {
        if (closeIfMissing) {
          ToastUtils.showGlobalToast(msg: '没有查询到该联系人信息');
          Navigator.pop(context);
        }
        return;
      }
      _contactInfo = contactInfo;
      // 群聊从联系人列表进入时可能还没加载会话列表，先用联系人接口返回的 sessionId 兜底
      final contactSessionId = contactInfo.sessionId;
      if (_sessionId.isEmpty &&
          contactSessionId != null &&
          contactSessionId.isNotEmpty) {
        _sessionId = contactSessionId;
        final atLatest = _isAtLatest;
        setActiveSession(_sessionId, atLatest: atLatest);
        if (!_isLocated) {
          for (final msg in _msgList) {
            _messageStore.noteSessionMessage(_sessionId, msg.messageId);
          }
        }
        _markSessionRead();
        _syncDraftAfterSessionResolved();
        final pending = List<ChatMessageRes>.of(_pendingSessionMessages);
        _pendingSessionMessages.clear();
        for (final msg in pending) {
          _handleChatMessage(msg);
        }
      }
      setState(() {});
    } catch (_) {
      // request.dart 已弹提示
    }
  }

  // 删除好友/群聊
  void _delContact() async {
    try {
      await delContactApi(_contactId, _contactType);
      if (!mounted) return;
      ToastUtils.showGlobalToast(msg: '删除成功');
      // 删除联系人和会话
      _userContactController.del(_contactId, _contactType);
      _sessionStore.delSession(_contactId);
      Navigator.pop(context);
    } catch (_) {
      // request.dart 已弹提示
    }
  }

  // 滚动到底部
  void _scrollToBottom() {
    // 等待当前帧绘制完成后再滚动到底部
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_msgListController.hasClients) return;
      _msgListController.jumpTo(0);
    });
  }

  // 获取消息GlobalKey（用于定位滚动）
  GlobalKey _messageKey(int messageId) {
    // 列表在翻页/替换时清理已不在列表里的 key，避免长会话常驻页面时无限增长
    if (_messageKeys.length > _msgList.length + 200) {
      final alive = _msgList.map((m) => m.messageId).toSet();
      _messageKeys.removeWhere((id, _) => !alive.contains(id));
    }
    return _messageKeys.putIfAbsent(messageId, () => GlobalKey());
  }

  // 定位到指定消息（从目标消息所在页开始加载）
  Future<void> _loadAroundMessage(int targetMessageId) async {
    setState(() => _isLocated = true);
    setActiveSessionAtLatest(false);
    try {
      // 目标消息所在页码（按消息id倒序分页）
      var pageNum = await getMsgPageNumApi(targetMessageId, _pageSize);
      if (!mounted) return;
      // 新消息会把目标挤到更大的页码；未命中时先重新取页码，再兼容旧数据向前翻页
      var attempts = 0;
      while (true) {
        final ok = await _getMsgList(clear: true, page: pageNum);
        if (!mounted) return;
        if (!ok) {
          // 加载失败直接回退到最新消息，避免一路失败还继续往前翻上百页
          throw Exception('加载消息列表失败');
        }
        if (_msgList.any((m) => m.messageId == targetMessageId)) {
          break;
        }
        if (++attempts >= 5) {
          break;
        }
        final nextPage = await getMsgPageNumApi(targetMessageId, _pageSize);
        if (!mounted) return;
        if (nextPage != pageNum) {
          pageNum = nextPage;
          continue;
        }
        if (pageNum <= 1) {
          break;
        }
        pageNum--;
      }
      // 滚动定位到目标消息
      final index = _msgList.indexWhere((m) => m.messageId == targetMessageId);
      if (index == -1) {
        await _fallbackFromLocate();
        return;
      }
      setState(() => _highlightMessageId = targetMessageId);
      _scrollToMessage(index);
      // 1.5秒后取消高亮
      Future.delayed(const Duration(milliseconds: 1500), () {
        if (mounted) {
          setState(() => _highlightMessageId = null);
        }
      });
    } catch (e) {
      // 定位失败（如页码接口异常），回退到加载最新消息
      print('定位消息失败: $e');
      await _fallbackFromLocate();
    }
  }

  Future<void> _fallbackFromLocate() async {
    if (!mounted) return;
    setState(() => _isLocated = false);
    final ok = await _getMsgList(clear: true);
    if (!mounted) return;
    if (!ok) {
      setState(() => _isLocated = true);
      setActiveSessionAtLatest(false);
      return;
    }
    setActiveSessionAtLatest(true);
    _markSessionRead();
    _scrollToBottom();
  }

  // 滚动到指定消息（粗跳估算位置后精确滚动）
  void _scrollToMessage(int index) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_msgListController.hasClients) return;
      // 先粗跳估算位置，确保目标消息被构建
      final estimatedOffset = index * 80.w;
      final maxOffset = _msgListController.position.maxScrollExtent;
      _msgListController.jumpTo(
        estimatedOffset > maxOffset ? maxOffset : estimatedOffset,
      );
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final targetKey = _messageKeys[_targetMessageId];
        final targetContext = targetKey?.currentContext;
        if (targetContext != null) {
          Scrollable.ensureVisible(
            targetContext,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOut,
            alignment: 0.3,
          );
        }
      });
    });
  }

  // 回到最新消息（退出定位模式）
  void _backToLatest() async {
    setState(() {
      _isLocated = false;
      _highlightMessageId = null;
    });
    _maxMessageId = null;
    final ok = await _getMsgList(clear: true);
    if (!mounted) return;
    if (!ok) {
      setState(() => _isLocated = true);
      setActiveSessionAtLatest(false);
      return;
    }
    if (mounted) {
      setActiveSessionAtLatest(true);
      _markSessionRead();
    }
    _scrollToBottom();
  }

  // 构建回到最新悬浮条（定位模式下显示）
  Widget _buildBackToLatest() {
    if (!_isLocated) {
      return const SizedBox.shrink();
    }
    final palette = AppPalette.of(context);
    return Positioned(
      left: 0,
      right: 0,
      top: 8.h,
      child: Center(
        child: Material(
          color: palette.surface,
          elevation: 3,
          shadowColor: AppColors.shadowSoft,
          borderRadius: BorderRadius.circular(AppRadius.pill.r),
          child: InkWell(
            borderRadius: BorderRadius.circular(AppRadius.pill.r),
            onTap: _backToLatest,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 8.h),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 4.w,
                children: [
                  Icon(
                    Icons.keyboard_double_arrow_down_rounded,
                    size: 16.w,
                    color: AppColors.primary,
                  ),
                  Text(
                    '回到最新消息',
                    style: Theme.of(context).textTheme.bodySmall!.copyWith(
                      color: AppPalette.of(context).link,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // 本地占位消息 id 计数器（负数，不与服务端自增 id 冲突）
  int _localMessageId = -1;

  // 发送文本消息：先乐观插入"发送中"气泡，失败时保留并显示重试
  void _sendText() async {
    if (_isSendingText) return;
    // 如果消息为空
    if (_msg.isBlank == true) {
      ToastUtils.showGlobalToast(msg: '消息不能为空');
      return;
    }
    final sendingText = _msg;
    _isSendingText = true;
    // 先把输入内容落盘为草稿，发送成功后再按“仍是本次文本”清理
    _flushDraft();
    // 仅当输入框仍是本次发送的文本时才清空，避免清掉等待期间新输入的草稿
    if (_msg == sendingText) {
      _messageController.clear();
      _msg = '';
    }
    final local = ChatMessageRes.localPending(
      messageId: _localMessageId--,
      sessionId: _sessionId,
      messageType: MessageTypeEnum.text.type,
      messageContent: sendingText,
      sendUserId: _userController.userInfo.value?.userId,
      sendUserNickname: _userController.userInfo.value?.nickname,
      contactId: _contactId,
      contactType: _contactType,
    );
    // 重试复用同一个幂等ID，服务端据此返回已落库消息而不是再插一条
    local.clientMsgId =
        '${DateTime.now().microsecondsSinceEpoch}-${-local.messageId}';
    setState(() {
      _msgList.insert(0, local);
    });
    _scrollToBottom();
    try {
      final msg = await sendMessageApi(
        SendMsgReq(
          contactId: _contactId,
          contactType: _contactType,
          messageType: MessageTypeEnum.text.type,
          messageContent: sendingText,
          clientMsgId: local.clientMsgId,
        ),
      );
      _clearDraftIfMatches(sendingText);
      if (!mounted) return;
      setState(() {
        final reconciled = reconcileLocalWithServer(_msgList, local, msg);
        if (!_msgList.contains(reconciled)) {
          _msgList.insert(0, reconciled);
        }
      });
      _scrollToBottom();
      // 更新会话的lastMessage和lastReceiveTime
      _sessionStore.updateLastMessage(
        _sessionId,
        _lastMessageText(msg, _contactType),
        msg.sendTime,
      );
    } catch (_) {
      // 失败时保留本地气泡并标记失败（request.dart 已弹错误提示），点击重试
      final persisted = _persistFailedMessage(local);
      if (persisted) {
        _clearDraftIfMatches(sendingText);
        if (!mounted) return;
        setState(() {
          local.localSending = false;
          local.localFailed = true;
        });
        return;
      }
      // 无法持久化失败草稿（如登出中 token 已清空）时把文本还给输入框，避免直接丢失
      if (!mounted) return;
      setState(() {
        _msgList.remove(local);
        if (_messageController.text.isEmpty) {
          _messageController.text = sendingText;
          _msg = sendingText;
        }
      });
    } finally {
      _isSendingText = false;
    }
  }

  // 重试发送失败的本地消息（文本/图片/视频/文件/语音/名片共用同一幂等ID）
  Future<void> _retryLocalMessage(ChatMessageRes local) async {
    if (local.localSending) return;
    setState(() {
      local.localSending = true;
      local.localFailed = false;
    });
    MultipartFile? file;
    final filePath = local.localFilePath;
    if (filePath != null && filePath.isNotEmpty) {
      try {
        file = await MultipartFile.fromFile(filePath, filename: local.fileName);
      } catch (_) {
        if (!mounted) return;
        setState(() {
          local.localSending = false;
          local.localFailed = true;
        });
        ToastUtils.showGlobalToast(msg: '本地文件已失效，无法重试');
        return;
      }
    }
    await _uploadLocalMessage(local, file: file);
  }

  // 转发消息
  void _shareMessage(ChatMessageRes message, UserContactRes contact) async {
    final ChatMessageRes msg;
    try {
      msg = await shareMessageApi(
        ShareMsgReq(
          messageId: message.messageId,
          contactId: contact.contactId,
          contactType: contact.contactType,
        ),
      );
    } catch (_) {
      return;
    }
    if (!mounted) return;
    _appendSentMessage(msg, contactType: contact.contactType);
    ToastUtils.showGlobalToast(msg: '发送成功');
  }

  // 进入多选模式(并选中当前消息)
  void _enterMultiSelect(int messageId) {
    // 录音中先取消(多指操作进入多选的兜底)
    if (_isRecording) {
      unawaited(_finishRecord(canceled: true));
    }
    setState(() {
      _multiSelect = true;
      _selectedIds.add(messageId);
      // 复位输入面板
      _showEmotion = false;
      _showMore = false;
      _showVoice = false;
    });
  }

  // 退出多选模式
  void _exitMultiSelect() {
    setState(() {
      _multiSelect = false;
      _selectedIds.clear();
      // 复位输入面板
      _showEmotion = false;
      _showMore = false;
      _showVoice = false;
    });
  }

  // 勾选/取消勾选消息
  void _toggleSelect(int messageId) {
    if (!_multiSelect) {
      return;
    }
    if (_selectedIds.contains(messageId)) {
      setState(() {
        _selectedIds.remove(messageId);
      });
      return;
    }
    if (_selectedIds.length >= 100) {
      ToastUtils.showGlobalToast(msg: '最多只能选择100条消息');
      return;
    }
    setState(() {
      _selectedIds.add(messageId);
    });
  }

  // 构建聊天记录快照(按时间升序)
  List<Map<String, dynamic>> _buildSnapshot() {
    final selected =
        _msgList
            .where(
              (m) =>
                  _selectedIds.contains(m.messageId) &&
                  m.status == MessageStatusEnum.sent.status,
            )
            .toList()
          ..sort((a, b) {
            // 时间相同按消息id稳定排序
            final timeCmp = a.sendTime.compareTo(b.sendTime);
            return timeCmp != 0 ? timeCmp : a.messageId.compareTo(b.messageId);
          });
    return List.generate(selected.length, (index) {
      final m = selected[index];
      return {
        'messageType': m.messageType,
        'messageContent': m.messageContent,
        'sendUserId': m.sendUserId,
        'sendUserNickname': m.sendUserNickname,
        'sendTime': m.sendTime,
        'fileId': m.fileId,
        'fileName': m.fileName,
        'fileType': m.fileType,
        'fileSize': m.fileSize,
        'data': m.data,
      };
    });
  }

  // 合并转发聊天记录
  void _mergeForward() async {
    if (_selectedIds.isEmpty) {
      ToastUtils.showGlobalToast(msg: '请选择要转发的消息');
      return;
    }
    // 上一次转发尚未结束(防重复)
    if (_isForwarding) {
      return;
    }
    // 构建快照(过滤已撤回, 按时间升序)
    final messages = _buildSnapshot();
    final count = messages.length;
    final snapshot = jsonEncode({'messages': messages});
    // 选择页打开期间也视为转发中, 防止重复push
    _isForwarding = true;
    try {
      await Navigator.push(
        context,
        RouteUtils.slideUp(
          (ctx) => ContactSelectPage(
            onSelect: (contact) async {
              final res = await showPromptDialog(
                context,
                '是否确定向${contact.contactName}转发$count条聊天记录?',
                showCancel: true,
              );
              // 用户取消转发
              if (res == null || !res) {
                return false;
              }
              try {
                final msg = await sendMessageApi(
                  SendMsgReq(
                    contactId: contact.contactId,
                    contactType: contact.contactType,
                    messageType: MessageTypeEnum.chatRecord.type,
                    messageContent: '[$count条聊天记录]',
                    data: snapshot,
                  ),
                );
                if (!mounted) {
                  return false;
                }
                _appendSentMessage(msg, contactType: contact.contactType);
                ToastUtils.showGlobalToast(msg: '发送成功');
                _exitMultiSelect();
                return true;
              } catch (_) {
                ToastUtils.showGlobalToast(msg: '发送失败');
                return false;
              }
            },
          ),
          settings: RouteSettings(arguments: {'searchAll': true}),
        ),
      );
    } finally {
      _isForwarding = false;
    }
  }

  // 多选模式顶部栏(取消+已选数量)
  Widget _buildMultiSelectHeader() {
    final palette = AppPalette.of(context);
    return Container(
      height: 50.h,
      decoration: BoxDecoration(
        color: palette.chrome,
        border: Border(
          bottom: BorderSide(color: palette.divider, width: 1.w),
        ),
      ),
      child: Row(
        children: [
          SizedBox(width: 4.w),
          TextButton(
            onPressed: _exitMultiSelect,
            style: TextButton.styleFrom(
              minimumSize: Size(48.w, 48.h),
              padding: EdgeInsets.symmetric(horizontal: 12.w),
              foregroundColor: palette.link,
            ),
            child: const Text('取消'),
          ),
          SizedBox(width: 4.w),
          Text(
            '已选 ${_selectedIds.length} 项',
            style: Theme.of(
              context,
            ).textTheme.titleMedium!.copyWith(color: palette.textPrimary),
          ),
          Spacer(),
        ],
      ),
    );
  }

  // 多选收藏（只提交可收藏且已发送的消息）
  Future<void> _favoriteSelected() async {
    final ids = _msgList
        .where(
          (m) =>
              _selectedIds.contains(m.messageId) &&
              m.status == MessageStatusEnum.sent.status &&
              favoriteableMessageTypes.contains(m.messageType),
        )
        .map((m) => m.messageId)
        .toList();
    if (ids.isEmpty) {
      ToastUtils.showGlobalToast(msg: '所选消息不支持收藏');
      return;
    }
    try {
      await addFavoriteApi(ids);
      if (!mounted) return;
      ToastUtils.showGlobalToast(msg: '已收藏');
      _exitMultiSelect();
    } catch (_) {
      // request.dart 已弹提示
    }
  }

  // 多选模式底部工具栏(收藏+合并转发)
  Widget _buildMergeForwardBar() {
    final palette = AppPalette.of(context);
    final count = _selectedIds.length;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(16.w, 10.h, 16.w, 10.h),
      decoration: BoxDecoration(
        color: palette.chrome,
        border: Border(
          top: BorderSide(color: palette.divider, width: 1.w),
        ),
      ),
      child: Row(
        spacing: 12.w,
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: count == 0 ? null : _favoriteSelected,
              style: OutlinedButton.styleFrom(
                minimumSize: Size(0, 48.h),
                foregroundColor: palette.link,
                side: BorderSide(color: palette.divider),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.pill.r),
                ),
              ),
              child: const Text('收藏'),
            ),
          ),
          Expanded(
            child: PrimaryButton(
              text: '合并转发($count)',
              height: 48,
              onPressed: count == 0 ? null : _mergeForward,
            ),
          ),
        ],
      ),
    );
  }

  void _retryLoadMessages() {
    setState(() {
      _loadFailed = false;
      _hasMore = true;
    });
    _getMsgList();
  }

  // 消息列表
  Widget _buildMessageList() {
    // 首屏加载中且没有任何消息：显示转圈，不显示空白
    if (_msgList.isEmpty && _isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    // 加载失败且没有任何消息：给出重试入口
    if (_msgList.isEmpty && _loadFailed) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 12.h,
          children: [
            Text(
              '消息加载失败',
              style: Theme.of(context).textTheme.bodySmall!.copyWith(
                color: AppPalette.of(context).textSecondary,
              ),
            ),
            PrimaryButton(
              text: '重试',
              width: 120.w,
              height: 48,
              onPressed: _retryLoadMessages,
            ),
          ],
        ),
      );
    }
    final showLoadingMore = _isLoading && _msgList.isNotEmpty;
    final showLoadFailed = shouldShowLoadFailedFooter(
      loadFailed: _loadFailed,
      isLoading: _isLoading,
      hasMessages: _msgList.isNotEmpty,
    );
    final palette = AppPalette.of(context);
    return ListView.builder(
      controller: _msgListController,
      itemCount:
          _msgList.length +
          (_showTyping ? 1 : 0) +
          (showLoadingMore ? 1 : 0) +
          (showLoadFailed ? 1 : 0),
      padding: EdgeInsets.only(top: 12.h, bottom: 4.h),
      reverse: true,
      itemBuilder: (ctx, index) {
        // reverse 列表中最后一项（最旧消息方向）才是"加载更早消息"的转圈
        if (showLoadingMore &&
            index == _msgList.length + (_showTyping ? 1 : 0)) {
          return Padding(
            padding: EdgeInsets.symmetric(vertical: 12.h),
            child: const Center(
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          );
        }
        if (showLoadFailed &&
            index == _msgList.length + (_showTyping ? 1 : 0)) {
          return Center(
            child: TextButton(
              onPressed: _retryLoadMessages,
              child: Text(
                '消息加载失败，点击重试',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall!.copyWith(color: palette.textSecondary),
              ),
            ),
          );
        }
        // 机器人输入中气泡(列表最底部, 独立图层避免动画重绘整个消息列表)
        if (_showTyping && index == 0) {
          return RepaintBoundary(child: _buildTypingBubble());
        }
        // 有输入中气泡时, 真实消息下标偏移1
        final realIndex = index - (_showTyping ? 1 : 0);
        // 构建单条消息（带定位key，定位后高亮显示）
        Widget buildMsg() {
          final message = _msgList[realIndex];
          // 多选模式下该消息是否可勾选
          final selectable =
              message.status == MessageStatusEnum.sent.status &&
              message.messageType != MessageTypeEnum.systemNotice.type &&
              message.messageType != MessageTypeEnum.rtcSignal.type;
          Widget msg = ChatMessage(
            message: message,
            onShareMessage: _shareMessage,
            onVideoOrVoiceCall: _onVideoOrVoiceCall,
            onRecalled: _onMessageRecalled,
            multiSelectMode: _multiSelect,
            selected: _selectedIds.contains(message.messageId),
            onSelectTap: selectable
                ? () => _toggleSelect(message.messageId)
                : null,
            onMultiSelect: () => _enterMultiSelect(message.messageId),
            onRetry: message.localFailed
                ? () => _retryLocalMessage(message)
                : null,
          );
          // 定位后高亮目标消息
          if (message.messageId == _highlightMessageId) {
            msg = Container(
              color: AppColors.primary.withValues(alpha: 0.10),
              child: msg,
            );
          }
          // RepaintBoundary缓存消息图层: 键盘动画/滚动/输入中气泡动画时
          // 未变化的消息直接复用图层, 避免整列表重新光栅化
          return RepaintBoundary(
            key: _messageKey(message.messageId),
            child: msg,
          );
        }

        // 第一条消息显示发送时间，因为顺序翻转，所以_msgList.length-1是第一条消息
        // 两条消息发送时间间隔超过5分钟就显示时间
        if (realIndex == _msgList.length - 1 ||
            (_msgList[realIndex].sendTime - _msgList[realIndex + 1].sendTime) >
                5 * 60 * 1000) {
          return Column(
            spacing: 10.h,
            children: [
              Padding(
                padding: EdgeInsets.symmetric(vertical: 4.h),
                child: Text(
                  formatTimestamp(_msgList[realIndex].sendTime),
                  textAlign: .center,
                  style: Theme.of(context).textTheme.labelMedium!.copyWith(
                    color: palette.textHint,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              buildMsg(),
            ],
          );
        }
        return buildMsg();
      },
    );
  }

  // 机器人输入中气泡
  Widget _buildTypingBubble() {
    return Padding(
      padding: EdgeInsets.only(left: 60.w, bottom: 12.h),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 10.h),
          decoration: BoxDecoration(
            color: AppPalette.of(context).bubbleOther,
            borderRadius: BorderRadius.circular(AppRadius.bubble.r),
          ),
          child: Text(
            '对方正在输入…',
            style: Theme.of(context).textTheme.bodySmall!.copyWith(
              color: AppPalette.of(context).textSecondary,
            ),
          ),
        ),
      ),
    );
  }

  // 语音录入区域(按住说话)
  Widget _buildVoice() {
    final String label;
    if (_isRecording) {
      label = _recordCanceled ? '松开 取消' : '松开 结束';
    } else if (_isStartingRecord) {
      label = '正在准备录音…';
    } else {
      label = '按住 说话';
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          button: true,
          label: _isRecording ? label : '按住说话，上滑取消',
          child: GestureDetector(
            // 长按开始录音
            onLongPressStart: (details) {
              _pressStartDy = details.globalPosition.dy;
              // 标记手指仍按在按钮上
              _pressActive = true;
              // 按下立即给反馈，权限申请与启动录音期间不留空白
              setState(() {
                _isStartingRecord = true;
                _recordCanceled = false;
              });
              _startRecord();
            },
            // 上滑超过一定距离进入取消发送状态
            onLongPressMoveUpdate: (details) {
              final canceled = details.globalPosition.dy < _pressStartDy - 80.h;
              if (canceled != _recordCanceled) {
                setState(() {
                  _recordCanceled = canceled;
                });
              }
            },
            onLongPressEnd: (details) {
              // 手指已松开
              _pressActive = false;
              _finishRecord();
            },
            // 手势被中断(如页面切换)视为取消
            onLongPressCancel: () {
              // 手指已松开(手势被中断)
              _pressActive = false;
              _finishRecord(canceled: true);
            },
            child: Container(
              height: 48.h,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(22.r),
                color: (_isRecording || _isStartingRecord)
                    ? AppPalette.of(context).inputBg
                    : AppPalette.of(context).surface,
              ),
              padding: EdgeInsets.symmetric(horizontal: 8.w),
              alignment: Alignment.center,
              child: Text(
                label,
                style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                  color: _recordCanceled
                      ? AppPalette.of(context).dangerText
                      : AppPalette.of(context).textPrimary,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
        ),
        if (_showVoice && !_isRecording && !_isStartingRecord)
          Padding(
            padding: EdgeInsets.only(top: 6.h),
            child: Text(
              '按住说话，上滑取消发送',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.labelSmall!.copyWith(
                color: AppPalette.of(context).textSecondary,
              ),
            ),
          ),
      ],
    );
  }

  // 开始录音
  Future<void> _startRecord() async {
    // 正在录音时不允许再次启动
    if (_isRecording) {
      return;
    }
    // 请求麦克风权限
    final status = await Permission.microphone.request();
    // 拒绝或永久拒绝
    if (status.isDenied) {
      ToastUtils.showGlobalToast(msg: '没有麦克风权限');
      if (mounted) setState(() => _isStartingRecord = false);
      return;
    }
    // 永久拒绝，引导去设置页开启
    if (status.isPermanentlyDenied) {
      ToastUtils.showGlobalToast(msg: '请在设置中开启麦克风权限');
      if (mounted) setState(() => _isStartingRecord = false);
      openAppSettings();
      return;
    }
    if (!mounted) return;
    // 停止正在播放的语音，避免录音时拾取扬声器回声
    await VoicePlayer.instance.stop();
    // 录音文件保存路径
    final dir = await getTemporaryDirectory();
    _recordPath =
        '${dir.path}/voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
    // 开始录音
    try {
      await _audioRecorder.start(
        const RecordConfig(
          encoder: AudioEncoder.aacLc,
          numChannels: 1,
          bitRate: 64000,
        ),
        path: _recordPath,
      );
    } catch (_) {
      // 启动录音失败
      ToastUtils.showGlobalToast(msg: '录音失败');
      if (!mounted) return;
      setState(() {
        _isRecording = false;
        _isStartingRecord = false;
        _recordCanceled = false;
      });
      return;
    }
    if (!mounted) return;
    // 手指已松开(如系统权限弹窗中断手势)，取消刚启动的录音
    if (!_pressActive) {
      // 取消刚启动的录音(忽略取消失败)
      try {
        await _audioRecorder.cancel();
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _isRecording = false;
        _isStartingRecord = false;
        _recordCanceled = false;
      });
      return;
    }
    setState(() {
      _isRecording = true;
      _isStartingRecord = false;
      _recordCanceled = false;
      _recordDuration = 0;
      _recordFinished = false;
    });
    // 计时器(每秒+1)
    _recordTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      setState(() {
        _recordDuration++;
      });
      // 达到60秒上限自动停止并发送
      if (_recordDuration >= 60) {
        _finishRecord();
      }
    });
  }

  // 结束录音
  Future<void> _finishRecord({bool canceled = false}) async {
    if (!_isRecording || _recordFinished) {
      return;
    }
    _recordFinished = true;
    // 停止计时器
    _recordTimer?.cancel();
    _recordTimer = null;
    final path = _recordPath;
    // 上滑取消或手势中断
    if (canceled || _recordCanceled) {
      // 取消录音(忽略取消失败)
      try {
        await _audioRecorder.cancel();
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _isRecording = false;
        _recordCanceled = false;
      });
      return;
    }
    // 停止录音
    try {
      await _audioRecorder.stop();
    } catch (_) {
      // 停止录音失败，删除临时文件
      try {
        await File(path).delete();
      } catch (_) {}
      ToastUtils.showGlobalToast(msg: '录音失败');
      if (!mounted) return;
      setState(() {
        _isRecording = false;
        _recordCanceled = false;
      });
      return;
    }
    if (!mounted) return;
    setState(() {
      _isRecording = false;
      _recordCanceled = false;
    });
    // 说话时间太短
    if (_recordDuration < 1) {
      // 删除录音文件
      try {
        await File(path).delete();
      } catch (_) {}
      ToastUtils.showGlobalToast(msg: '说话时间太短');
      return;
    }
    await _sendVoice(path, _recordDuration);
  }

  // 发送语音消息
  Future<void> _sendVoice(String path, int duration) async {
    final local = _makeLocalPending(
      messageType: MessageTypeEnum.voice.type,
      messageContent: MessageTypeEnum.voice.messageContent,
      data: jsonEncode({'duration': duration}),
      localFilePath: path,
      fileName: path.split('/').last,
    );
    final MultipartFile file;
    try {
      file = await MultipartFile.fromFile(path);
    } catch (_) {
      ToastUtils.showGlobalToast(msg: '语音发送失败');
      return;
    }
    if (!mounted) {
      try {
        await File(path).delete();
      } catch (_) {}
      return;
    }
    // 文件所有权转交消息：成功由 _deleteLocalTemp 删除，失败由失败草稿保留
    if (_recordPath == path) {
      _recordPath = '';
    }
    await _sendLocalMessage(local, file: file);
  }

  // 录音面板(悬浮在输入栏上方)
  Widget _buildRecordPanel() {
    return Positioned(
      left: 0,
      right: 0,
      bottom: 72.h,
      child: Center(
        child: Material(
          color: AppColors.recordingPanelBg,
          elevation: 6,
          borderRadius: BorderRadius.circular(AppRadius.lg.r),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 22.w, vertical: 14.h),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: 6.h,
              children: [
                Icon(
                  _recordCanceled ? Icons.close_rounded : MyIcon.voice,
                  size: 28.w,
                  color: _recordCanceled ? AppColors.danger : AppColors.onMedia,
                ),
                Text(
                  formatDuration(_recordDuration * 1000),
                  style: Theme.of(context).textTheme.titleLarge!.copyWith(
                    color: AppColors.onMedia,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  _recordCanceled ? '松开手指，取消发送' : '松开发送，上滑取消',
                  style: Theme.of(context).textTheme.labelMedium!.copyWith(
                    color: _recordCanceled
                        ? AppColors.danger
                        : AppColors.onMediaSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // 输入框
  Widget _buildInput() {
    return TextField(
      controller: _messageController,
      focusNode: _messageFocusNode,
      onChanged: (value) {
        // 只更新ValueNotifier触发输入行局部重建, 不重建整个页面
        _msg = value;
        _scheduleSaveDraft(value);
      },
      onSubmitted: (value) {
        _sendText();
      },
      onTap: () {
        setState(() {
          _showVoice = false;
          _showMore = false;
          _showEmotion = false;
        });
      },
      textInputAction: TextInputAction.send,
      // 与后端一致按 code point 计数（2000），避免组合 emoji 输入超限后发送被拒
      inputFormatters: [
        TextInputFormatter.withFunction((oldValue, newValue) {
          if (newValue.text.runes.length <= 2000) {
            return newValue;
          }
          final truncated = String.fromCharCodes(
            newValue.text.runes.take(2000),
          );
          return TextEditingValue(
            text: truncated,
            selection: TextSelection.collapsed(offset: truncated.length),
          );
        }),
      ],
      maxLines: 3,
      minLines: 1,
      style: Theme.of(context).textTheme.bodyMedium!.copyWith(
        color: AppPalette.of(context).textPrimary,
        height: 1.3,
      ),
      decoration: InputDecoration(
        filled: true,
        fillColor: AppPalette.of(context).inputBg,
        hintText: '说点什么…',
        hintStyle: Theme.of(context).textTheme.bodyMedium!.copyWith(
          color: AppPalette.of(context).textHint,
        ),
        border: OutlineInputBorder(
          borderSide: BorderSide.none,
          borderRadius: BorderRadius.circular(20.r),
        ),
        constraints: BoxConstraints(minHeight: 48.h),
        contentPadding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 10.h),
        isDense: true,
      ),
    );
  }

  // 发送按钮：圆形主色按钮，44×44 热区
  Widget _buildSendBtn() {
    final palette = AppPalette.of(context);
    return Semantics(
      button: true,
      label: '发送',
      child: Material(
        color: AppColors.primary,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: _sendText,
          child: SizedBox(
            width: 48.w,
            height: 48.w,
            child: Icon(
              Icons.arrow_upward_rounded,
              color: palette.surface,
              size: 22.w,
            ),
          ),
        ),
      ),
    );
  }

  // emoji表情区域
  Widget _buildEmoji() {
    return Stack(
      children: [
        SizedBox(
          width: double.infinity,
          height: 200.w,
          child: GridView.builder(
            // 面板切换后保留滚动位置
            key: const PageStorageKey('emoji_grid'),
            itemCount: unicodeEmojis.length,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 8,
              crossAxisSpacing: 5.w,
              mainAxisSpacing: 5.w,
            ),
            itemBuilder: (context, index) => InkWell(
              onTap: () {
                final next = _messageController.text + unicodeEmojis[index];
                if (next.runes.length > 2000) {
                  return;
                }
                _messageController.text = next;
                // 程序修改controller不会触发onChanged, 需手动同步notifier
                _msg = _messageController.text;
                _scheduleSaveDraft(_msg);
              },
              child: Center(
                child: Text(
                  unicodeEmojis[index],
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
              ),
            ),
          ),
        ),
        // 删除最后一个字符图标
        Positioned(
          right: 0,
          bottom: 0,
          child: Container(
            padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 8.h),
            decoration: BoxDecoration(
              color: AppPalette.of(context).surface,
              borderRadius: BorderRadius.circular(AppRadius.md.r),
              border: Border.all(color: AppPalette.of(context).divider),
            ),
            child: InkWell(
              onTap: () {
                // 消息为空
                if (_msg.isEmpty) {
                  return;
                }
                // 删除最后一个字符
                _messageController.text = _messageController.text.characters
                    .skipLast(1)
                    .toString();
                _msg = _messageController.text;
                _scheduleSaveDraft(_msg);
              },
              child: SizedBox(
                width: 48.w,
                height: 48.w,
                child: Center(
                  child: Icon(
                    MyIcon.backspace,
                    color: _msg.isNotEmpty
                        ? AppPalette.of(context).textPrimary
                        : AppPalette.of(context).divider,
                    size: 24.w,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  // 构建更多功能项
  Widget _buildMoreItem(MoreItem item) {
    return InkWell(
      onTap: item.onTap,
      borderRadius: BorderRadius.circular(8.w),
      child: Column(
        spacing: 5.w,
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 48.w,
            height: 48.w,
            decoration: BoxDecoration(
              color: AppPalette.of(context).surface,
              borderRadius: BorderRadius.circular(AppRadius.lg.r),
              border: Border.all(color: AppPalette.of(context).divider),
            ),
            alignment: Alignment.center,
            child: Icon(
              item.icon,
              size: 24.w,
              color: AppPalette.of(context).textPrimary,
            ),
          ),
          Text(
            item.name,
            style: Theme.of(context).textTheme.labelSmall!.copyWith(
              color: AppPalette.of(context).textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  // 更多区域：固定 4 个主入口；高级入口收进“更多”二级面板（任何时刻最多 4 项）
  Widget _buildMore() {
    final moreItems = [
      MoreItem(
        name: '图片',
        icon: MyIcon.gallery,
        onTap: () {
          _sendMedia(source: ImageSource.gallery, mediaType: 'image');
        },
      ),
      MoreItem(
        name: '拍照',
        icon: MyIcon.camera,
        onTap: () {
          _sendMedia(source: ImageSource.camera, mediaType: 'image');
        },
      ),
      MoreItem(name: '文件', icon: MyIcon.file, onTap: _sendFile),
      MoreItem(name: '更多', icon: Icons.more_horiz, onTap: _showMoreActions),
    ];

    return SizedBox(
      width: double.infinity,
      height: 110.w,
      child: Center(
        child: GridView.count(
          // 让GridView根据内容调整高度
          physics: const NeverScrollableScrollPhysics(),
          // 禁止滚动
          crossAxisCount: 4,
          mainAxisSpacing: 10.w,
          children: List.generate(
            moreItems.length,
            (index) => _buildMoreItem(moreItems[index]),
          ),
        ),
      ),
    );
  }

  // 第二级面板：视频 / 录像 / 视频通话 / 个人名片
  void _showMoreActions() {
    showMyBottomSheet(context, [
      SheetItem(
        '从相册选视频',
        () => _sendMedia(source: ImageSource.gallery, mediaType: 'video'),
      ),
      SheetItem(
        '拍摄视频',
        () => _sendMedia(source: ImageSource.camera, mediaType: 'video'),
      ),
      // 机器人不能通话，隐藏通话入口
      if (_contactType == UserContactTypeEnum.user &&
          _contactId != GlobalConstants.robotContactId &&
          !_callsBlocked)
        SheetItem('视频通话', _videoCall),
      SheetItem('个人名片', _selectContact),
    ]);
  }

  // 键盘图标
  // 输入栏图标按钮：44×44 热区 + 语义标签（屏幕阅读器可读）
  Widget _buildComposerIcon({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    bool disabled = false,
  }) {
    return Semantics(
      button: true,
      label: label,
      enabled: !disabled,
      child: InkResponse(
        onTap: disabled ? null : onTap,
        radius: 22.w,
        child: SizedBox(
          width: 48.w,
          height: 48.w,
          child: Center(
            child: Opacity(
              opacity: disabled ? 0.4 : 1,
              child: Icon(
                icon,
                size: 28.w,
                color: AppPalette.of(context).textSecondary,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildKeyboardIcon() {
    return _buildComposerIcon(
      icon: MyIcon.keyboard,
      label: '键盘',
      onTap: () {
        setState(() {
          _showVoice = false;
          _showMore = false;
          _showEmotion = false;
        });
        // 等待当前帧绘制完成后再请求焦点
        WidgetsBinding.instance.addPostFrameCallback((_) {
          FocusScope.of(context).requestFocus(_messageFocusNode);
          // 主动显示软键盘
          SystemChannels.textInput.invokeMethod('TextInput.show');
        });
      },
    );
  }

  // 底部操作区域
  Widget _buildBottom() {
    final palette = AppPalette.of(context);
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: palette.chrome,
        border: Border(
          top: BorderSide(color: palette.divider, width: 1.w),
        ),
      ),
      padding: EdgeInsets.fromLTRB(8.w, 8.h, 8.w, 8.h),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          ValueListenableBuilder<String>(
            valueListenable: _msgNotifier,
            // 输入框作为child缓存: 每次按键只重建按钮行, 输入框由controller自行驱动刷新
            child: _showVoice ? _buildVoice() : _buildInput(),
            builder: (context, msg, child) {
              return Column(
                children: [
                  Row(
                    spacing: 2.w,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      // 录音时屏蔽语音切换按钮(不影响按住说话手势)
                      _showVoice
                          ? _buildKeyboardIcon()
                          : _buildComposerIcon(
                              icon: MyIcon.voice,
                              label: '语音消息',
                              disabled: _isRecording,
                              onTap: () {
                                // 使得输入框失去焦点
                                FocusScope.of(context).unfocus();
                                SystemChannels.textInput.invokeMethod(
                                  'TextInput.hide',
                                );
                                setState(() {
                                  _showVoice = true;
                                  _showMore = false;
                                  _showEmotion = false;
                                });
                              },
                            ),
                      Expanded(child: child!),
                      // 录音时屏蔽表情按钮
                      _showEmotion
                          ? _buildKeyboardIcon()
                          : _buildComposerIcon(
                              icon: MyIcon.emotion,
                              label: '表情',
                              disabled: _isRecording,
                              onTap: () {
                                // 隐藏软键盘
                                SystemChannels.textInput.invokeMethod(
                                  'TextInput.hide',
                                );
                                setState(() {
                                  _showVoice = false;
                                  _showMore = false;
                                  _showEmotion = true;
                                });
                              },
                            ),
                      // 录音时屏蔽加号/发送按钮
                      AbsorbPointer(
                        absorbing: _isRecording,
                        child: msg.trim().isEmpty
                            ? (_showMore
                                  ? _buildKeyboardIcon()
                                  : _buildComposerIcon(
                                      icon: MyIcon.messageAdd,
                                      label: '更多功能',
                                      disabled: _isRecording,
                                      onTap: () {
                                        // 输入框失去焦点
                                        FocusScope.of(context).unfocus();
                                        setState(() {
                                          _showVoice = false;
                                          _showMore = true;
                                          _showEmotion = false;
                                        });
                                      },
                                    ))
                            : _buildSendBtn(),
                      ),
                    ],
                  ),
                  if (_showEmotion || _showMore) SizedBox(height: 8.h),
                  // emoji
                  if (_showEmotion) _buildEmoji(),
                  // 更多
                  if (_showMore) _buildMore(),
                ],
              );
            },
          ),
          // 录音面板
          if (_isRecording) _buildRecordPanel(),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final groupMemberCount = _contactInfo?.memberCount;
    final chatTitle = _contactType == UserContactTypeEnum.user
        ? _contactName
        : (groupMemberCount == null
              ? _contactName
              : '$_contactName($groupMemberCount)');
    return PopScope(
      canPop: false, // 拦截所有返回上一页，自定义处理
      onPopInvokedWithResult: (didPop, _) {
        // 如果已经返回，则无需处理
        if (didPop) {
          return;
        }
        // 多选模式优先退出多选
        if (_multiSelect) {
          _exitMultiSelect();
          return;
        }
        // 如果当前输入框还持有焦点，失去焦点，如果没有，返回上一页
        if (_messageFocusNode.hasFocus) {
          FocusScope.of(context).unfocus();
          return;
        }
        Navigator.of(context).pop();
      },
      child: Scaffold(
        backgroundColor: palette.pageBg,
        body: AnnotatedRegion<SystemUiOverlayStyle>(
          value: palette.overlay,
          child: SafeArea(
            child: AdaptiveContent(
              child: Column(
                children: [
                  // 多选模式: 显示取消+已选数量, 否则显示导航栏
                  if (_multiSelect)
                    _buildMultiSelectHeader()
                  else
                    PageHeader(
                      title: chatTitle,
                      showLeftBackIcon: true,
                      showRightIcon: true,
                      rightIconList: [
                        if (_contactType == UserContactTypeEnum.user &&
                            _contactId != GlobalConstants.robotContactId &&
                            !_callsBlocked)
                          Semantics(
                            button: true,
                            label: '音视频通话',
                            child: InkResponse(
                              onTap: _videoCall,
                              radius: 22.w,
                              child: SizedBox(
                                width: 48.w,
                                height: 48.w,
                                child: Center(
                                  child: Icon(
                                    Icons.phone_outlined,
                                    size: 24.w,
                                    color: palette.textPrimary,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        Semantics(
                          button: true,
                          label: '聊天设置',
                          child: InkResponse(
                            onTap: () async {
                              // 如果双方是好友关系，跳转到联系人信息
                              if (_contactType == UserContactTypeEnum.user) {
                                // 被对方删除后只保留只读历史，允许直接移除该会话
                                if (_contactInfo?.contactStatus ==
                                    UserContactStatusEnum.beDeleted) {
                                  showPromptDialog(
                                    context,
                                    showCancel: true,
                                    '是否删除该会话',
                                    confirmText: '删除',
                                    destructive: true,
                                    onConfirm: _delContact,
                                  );
                                  return;
                                }
                                Navigator.pushNamed(
                                  context,
                                  RoutePath.chatInfo,
                                  arguments: {'contactId': _contactId},
                                );
                              } else if (_contactType ==
                                  UserContactTypeEnum.group) {
                                // 如果是群聊，跳转到群聊设置页面
                                // 群聊已解散，询问是否要删除该群聊
                                if (_contactInfo?.groupStatus ==
                                    GroupStatusEnum.dissolve) {
                                  showPromptDialog(
                                    context,
                                    showCancel: true,
                                    '是否要删除该群聊',
                                    confirmText: '删除',
                                    destructive: true,
                                    onConfirm: _delContact,
                                  );
                                  return;
                                }
                                final contactStatus = await Navigator.pushNamed(
                                  context,
                                  RoutePath.groupSetting,
                                  arguments: {
                                    'groupId': _contactInfo?.contactId,
                                  },
                                );
                                // 群聊已解散/已退出群聊
                                if (UserContactStatusEnum.delete ==
                                    contactStatus) {
                                  Navigator.pop(context);
                                }
                              }
                            },
                            radius: 22.w,
                            child: SizedBox(
                              width: 48.w,
                              height: 48.w,
                              child: Center(
                                child: Icon(
                                  Icons.info_outline_rounded,
                                  size: 24.w,
                                  color: palette.textPrimary,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  Expanded(
                    child: Stack(
                      // 非定位子项强制填充，否则Stack宽度会被收缩为0
                      fit: StackFit.expand,
                      children: [
                        _buildMessageList(),
                        if (!_multiSelect) _buildBackToLatest(),
                      ],
                    ),
                  ),
                  if (_contactInfo?.contactStatus ==
                      UserContactStatusEnum.beDeleted)
                    Container(
                      width: double.infinity,
                      padding: EdgeInsets.symmetric(vertical: 16.h),
                      alignment: Alignment.center,
                      color: palette.chrome,
                      child: Text(
                        '你已被对方删除，无法发送消息',
                        style: Theme.of(context).textTheme.bodySmall!.copyWith(
                          color: palette.textSecondary,
                        ),
                      ),
                    )
                  else if (_contactInfo?.groupStatus !=
                      GroupStatusEnum.dissolve)
                    _multiSelect ? _buildMergeForwardBar() : _buildBottom(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_routeSubscribed) {
      final route = ModalRoute.of(context);
      if (route is PageRoute) {
        routeObserver.subscribe(this, route);
        _routeSubscribed = true;
      }
    }
  }

  // 上层页面关闭、当前聊天页重新可见时恢复活跃会话
  @override
  void didPopNext() {
    if (mounted && _sessionId.isNotEmpty) {
      final atLatest = _isAtLatest;
      setActiveSession(_sessionId, atLatest: atLatest);
      if (atLatest) {
        _markSessionRead();
      }
    }
    // 从朋友设置返回后同步拉黑/解除等状态，及时显示或隐藏通话入口
    if (mounted && _contactId.isNotEmpty) {
      unawaited(_getContactInfo(closeIfMissing: false));
    }
  }

  // 被上层页面覆盖时不再视为活跃会话，期间新消息继续计未读
  @override
  void didPushNext() {
    if (_sessionId.isNotEmpty && activeSessionId == _sessionId) {
      removeActiveSession();
    }
  }

  @override
  void dispose() {
    // 离开前落盘最后输入；已登出（token 被清空）时不再写回，避免清理后又残留草稿
    if (tokenManager.getToken().isNotEmpty) {
      _flushDraft();
    } else {
      _draftSaveTimer?.cancel();
      _draftSaveTimer = null;
      _pendingDraft = null;
    }
    if (_routeSubscribed) {
      routeObserver.unsubscribe(this);
    }
    _pendingSessionMessages.clear();
    // 仅当仍是当前活跃会话时才清空，避免影响下层聊天页
    if (activeSessionId == _sessionId) {
      removeActiveSession();
    }
    // 取消监听
    _streamSubscription.cancel();
    // 离开聊天页时停止语音播放，避免声音在其它页面继续播
    unawaited(VoicePlayer.instance.stop());
    // 取消输入中气泡定时器
    _typingTimer?.cancel();
    _messageController.dispose();
    _messageFocusNode.dispose();
    _msgNotifier.dispose();
    // 销毁ScrollController
    _msgListController.dispose();
    _scrollDebouncer.dispose();
    // 停止录音(防止页面销毁后录音残留)
    _recordTimer?.cancel();
    if (_isRecording) {
      _audioRecorder.cancel();
    }
    _audioRecorder.dispose();
    // 删除残留的临时录音文件
    if (_recordPath.isNotEmpty) {
      final path = _recordPath;
      _recordPath = '';
      final file = File(path);
      // 异步删除，忽略删除失败
      unawaited(file.delete().catchError((_) => file));
    }
    super.dispose();
  }
}

// 更多功能项
class MoreItem {
  final String name;
  final IconData icon;
  final void Function() onTap;

  MoreItem({required this.name, required this.icon, required this.onTap});
}
