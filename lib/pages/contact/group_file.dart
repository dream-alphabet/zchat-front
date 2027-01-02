import 'dart:io';

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:path_provider/path_provider.dart';
import 'package:zchat/api/group_file.dart';
import 'package:zchat/common/constants.dart';
import 'package:zchat/common/toast.dart';
import 'package:zchat/model/chat.dart' show safeDownloadFileName;
import 'package:zchat/model/group_file.dart';
import 'package:zchat/pages/chat/widgets/video_preview.dart';
import 'package:zchat/stores/token.dart';
import 'package:zchat/theme/app_theme.dart';
import 'package:zchat/utils/group_file_upload.dart';
import 'package:zchat/widgets/dialog.dart';
import 'package:zchat/widgets/modal.dart';
import 'package:zchat/widgets/page_header.dart';

class GroupFilePage extends StatefulWidget {
  const GroupFilePage({
    super.key,
    this.groupId,
    this.pickFile,
    this.readChunk,
  });

  final String? groupId;
  final Future<GroupFileLocalFile?> Function()? pickFile;
  final GroupFileReadChunkCallback? readChunk;

  @override
  State<GroupFilePage> createState() => _GroupFilePageState();
}

class _GroupFilePageState extends State<GroupFilePage> {
  final _searchController = TextEditingController();
  final _scrollController = ScrollController();
  late String _groupId;
  bool _inited = false;
  List<GroupFileFolder> _folders = [];
  List<GroupFileRes> _files = [];
  int? _folderId;
  String? _folderName;
  String _sort = 'time_desc';
  int _page = 1;
  bool _hasMore = false;
  bool _loading = true;
  bool _loadingMore = false;
  bool _loadMoreFailed = false;
  bool _failed = false;
  int _loadSeq = 0;
  int _quotaBytes = 2 * 1024 * 1024 * 1024;
  int _usedBytes = 0;
  GroupFileUploadTask? _uploadTask;
  bool _uploading = false;
  int _uploadedChunks = 0;
  int _totalChunks = 0;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(() {
      if (_scrollController.position.extentAfter < 200) {
        _load();
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_inited) return;
    _inited = true;
    final args = ModalRoute.of(context)?.settings.arguments;
    _groupId =
        widget.groupId ??
        (args is Map ? args['groupId']?.toString() : null) ??
        '';
    Future.microtask(() => _load(reset: true));
  }

  @override
  void dispose() {
    _uploadTask?.stop();
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _load({bool reset = false}) async {
    if (reset) {
      setState(() {
        _loading = true;
        _failed = false;
        _loadMoreFailed = false;
      });
    } else {
      if (_loading || _loadingMore || !_hasMore || _loadMoreFailed) return;
      setState(() => _loadingMore = true);
    }
    final seq = ++_loadSeq;
    final page = reset ? 1 : _page + 1;
    try {
      final res = await getGroupFileListApi(
        groupId: _groupId,
        folderId: _folderId,
        page: page,
        sort: _sort,
        keyword: _searchController.text.trim(),
      );
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _quotaBytes = res.quotaBytes;
        _usedBytes = res.usedBytes;
        if (reset) {
          _folders = res.folders;
          _files = List.of(res.fileItems);
          _page = 1;
        } else {
          _folders = res.folders;
          final seen = _files.map((e) => e.id).toSet();
          for (final file in res.fileItems) {
            if (seen.add(file.id)) _files.add(file);
          }
          _page = page;
        }
        _hasMore = _page < res.files.pages;
        _loading = false;
        _loadingMore = false;
      });
    } catch (_) {
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _loading = false;
        _loadingMore = false;
        if (reset) {
          _failed = true;
        } else {
          _loadMoreFailed = true;
        }
      });
    }
  }

  void _openFolder(int? id, String? name) {
    setState(() {
      _folderId = id;
      _folderName = name;
      _folders = [];
      _files = [];
      _page = 1;
      _hasMore = false;
      _loading = true;
      _failed = false;
    });
    _load(reset: true);
  }

  Future<void> _createFolder() async {
    final name = await _showNameDialog(
      title: '新建文件夹',
      initial: '',
    );
    if (name == null || name.trim().isEmpty) return;
    try {
      await createGroupFolderApi(_groupId, name.trim());
      if (!mounted) return;
      ToastUtils.showGlobalToast(msg: '已创建文件夹');
      await _load(reset: true);
    } catch (_) {}
  }

  Future<void> _renameFolder(GroupFileFolder folder) async {
    final name = await _showNameDialog(
      title: '编辑文件夹名',
      initial: folder.folderName,
    );
    if (name == null || name.trim().isEmpty) return;
    try {
      await renameGroupFolderApi(folder.id, name.trim());
      if (!mounted) return;
      ToastUtils.showGlobalToast(msg: '已重命名');
      await _load(reset: true);
    } catch (_) {}
  }

  Future<void> _deleteFolder(GroupFileFolder folder) async {
    final ok = await showPromptDialog(
      context,
      '确定删除该文件夹吗？',
      showCancel: true,
      confirmText: '删除',
      destructive: true,
    );
    if (ok != true) return;
    try {
      await deleteGroupFolderApi(folder.id);
      if (!mounted) return;
      ToastUtils.showGlobalToast(msg: '已删除文件夹');
      await _load(reset: true);
    } catch (_) {}
  }

  Future<void> _renameFile(GroupFileRes file) async {
    final ext = _extensionWithDot(file.fileName);
    final base = ext.isEmpty
        ? file.fileName
        : file.fileName.substring(0, file.fileName.length - ext.length);
    final input = await _showNameDialog(
      title: '编辑文件名',
      initial: base,
      suffix: ext,
    );
    if (input == null || input.trim().isEmpty) return;
    var baseInput = input.trim();
    if (ext.isNotEmpty &&
        baseInput.toLowerCase().endsWith(ext.toLowerCase())) {
      baseInput = baseInput.substring(0, baseInput.length - ext.length);
    }
    try {
      await renameGroupFileApi(file.id, '$baseInput$ext');
      if (!mounted) return;
      ToastUtils.showGlobalToast(msg: '已重命名');
      await _load(reset: true);
    } catch (_) {}
  }

  Future<void> _deleteFile(GroupFileRes file) async {
    final ok = await showPromptDialog(
      context,
      '确定删除该文件吗？',
      showCancel: true,
      confirmText: '删除',
      destructive: true,
    );
    if (ok != true) return;
    try {
      await deleteGroupFileApi(file.id);
      if (!mounted) return;
      ToastUtils.showGlobalToast(msg: '已删除');
      await _load(reset: true);
    } catch (_) {}
  }

  Future<String?> _showNameDialog({
    required String title,
    required String initial,
    String suffix = '',
  }) {
    return showDialog<String>(
      context: context,
      builder: (_) => _NameDialog(
        title: title,
        initial: initial,
        suffix: suffix,
      ),
    );
  }

  void _showFolderMenu(GroupFileFolder folder) {
    showMyBottomSheet(context, [
      SheetItem('重命名', () => _renameFolder(folder)),
      SheetItem('删除', () => _deleteFolder(folder)),
    ]);
  }

  void _showFileMenu(GroupFileRes file) {
    showMyBottomSheet(context, [
      SheetItem('保存到本地', () => _download(file)),
      if (file.canManage) SheetItem('重命名', () => _renameFile(file)),
      if (file.canManage) SheetItem('删除', () => _deleteFile(file)),
    ]);
  }

  String _downloadUrl(GroupFileRes file) =>
      '${GlobalConstants.baseUrl}${Api.downloadGroupFile}${file.id}';

  String _mediaUrl(GroupFileRes file) =>
      '${GlobalConstants.groupFileUrl}/${file.fileId}${_extensionWithDot(file.fileName)}';

  Future<void> _download(GroupFileRes file) async {
    try {
      String dirPath;
      try {
        final dir = await getDownloadsDirectory();
        dirPath = dir?.path ?? '/Downloads/zchat_app';
      } catch (_) {
        dirPath = '/Downloads/zchat_app';
      }
      await Directory(dirPath).create(recursive: true);
      final savePath =
          '$dirPath${Platform.pathSeparator}${safeDownloadFileName(file.fileName)}';
      await Dio().download(
        _downloadUrl(file),
        savePath,
        options: Options(headers: tokenManager.authHeaders),
      );
      if (!mounted) return;
      ToastUtils.showGlobalToast(msg: '已保存到: $savePath');
    } catch (_) {
      if (!mounted) return;
      ToastUtils.showGlobalToast(msg: '保存失败');
    }
  }

  void _openFile(GroupFileRes file) {
    final ext = _extension(file.fileName);
    if (GlobalConstants.imageFormats.contains(ext)) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => Scaffold(
            backgroundColor: Colors.black,
            appBar: AppBar(backgroundColor: Colors.black),
            body: InteractiveViewer(
              child: Center(
                child: Image.network(
                  _mediaUrl(file),
                  headers: tokenManager.authHeaders,
                  errorBuilder: (_, _, _) => const Icon(
                    Icons.broken_image_outlined,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      return;
    }
    if (GlobalConstants.videoFormats.contains(ext)) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => Scaffold(
            backgroundColor: Colors.black,
            appBar: AppBar(backgroundColor: Colors.black),
            body: VideoPreview(
              videoUrl: _mediaUrl(file),
              messageId: file.id,
            ),
          ),
        ),
      );
      return;
    }
    _download(file);
  }

  Future<GroupFileLocalFile?> _pickLocalFile() async {
    final result = await FilePicker.pickFiles();
    if (result == null || result.files.isEmpty) return null;
    final picked = result.files.single;
    final path = picked.path;
    if (path == null || path.isEmpty) {
      throw const FileSystemException('无法读取文件路径');
    }
    final local = File(path);
    final size = await local.length();
    return GroupFileLocalFile(
      path: path,
      fileName: picked.name,
      size: size,
      contentTag: await groupFileContentFingerprint(path, size),
    );
  }

  Future<void> _pickUpload() async {
    if (_uploading) return;
    GroupFileLocalFile? local;
    try {
      local = widget.pickFile != null
          ? await widget.pickFile!()
          : await _pickLocalFile();
    } catch (_) {
      ToastUtils.showGlobalToast(msg: '无法读取文件');
      return;
    }
    if (local == null || !mounted) return;
    final ext = _extension(local.fileName);
    final isImage = GlobalConstants.imageFormats.contains(ext);
    final isVideo = GlobalConstants.videoFormats.contains(ext);
    if (local.size <= 0) {
      ToastUtils.showGlobalToast(msg: '文件不能为空');
      return;
    }
    final maxSize = isImage
        ? GlobalConstants.imageMaxSize
        : (isVideo
              ? GlobalConstants.videoMaxSize
              : GlobalConstants.fileMaxSize);
    if (local.size > maxSize) {
      ToastUtils.showGlobalToast(
        msg: isImage
            ? '图片不能大于50MB'
            : (isVideo ? '视频不能大于100MB' : '文件不能大于100MB'),
      );
      return;
    }
    final task = GroupFileUploadTask(
      file: local,
      groupId: _groupId,
      folderId: _folderId,
      readChunk: widget.readChunk,
      onProgress: (uploaded, total) {
        if (!mounted) return;
        setState(() {
          _uploadedChunks = uploaded;
          _totalChunks = total;
        });
      },
    );
    setState(() {
      _uploadTask = task;
      _uploading = true;
      _uploadedChunks = 0;
      _totalChunks = 0;
    });
    try {
      var first = true;
      while (true) {
        try {
          final res = first ? await task.run() : await task.retry();
          first = false;
          if (!mounted) return;
          if (res != null) {
            ToastUtils.showGlobalToast(msg: '上传成功');
            await _load(reset: true);
          }
          break;
        } catch (e) {
          first = false;
          if (!mounted) {
            task.stop();
            return;
          }
          final message = e is DioException
              ? (e.message ?? '上传失败')
              : e.toString();
          if (message.contains('上传会话不存在或已过期')) {
            task.clearLocal();
            ToastUtils.showGlobalToast(msg: '上传会话已过期，请重新上传');
            break;
          }
          final choice = await showAppDialog<String>(
            context: context,
            title: '上传失败',
            content: message,
            actions: const [
              AppDialogAction<String>(
                '取消上传',
                result: 'cancel',
                style: AppDialogActionStyle.normal,
              ),
              AppDialogAction<String>('重试', result: 'retry'),
            ],
          );
          if (!mounted) return;
          if (choice != 'retry') {
            try {
              await task.cancel();
            } catch (_) {}
            break;
          }
        }
      }
    } finally {
      if (mounted) {
        setState(() {
          _uploading = false;
          _uploadTask = null;
        });
      }
    }
  }

  String _extension(String name) {
    final idx = name.lastIndexOf('.');
    if (idx <= 0 || idx == name.length - 1) return '';
    return name.substring(idx + 1).toLowerCase();
  }

  String _extensionWithDot(String name) {
    final idx = name.lastIndexOf('.');
    if (idx <= 0 || idx == name.length - 1) return '';
    return name.substring(idx);
  }

  String _formatFileSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
  }

  Widget _buildFolderRow(GroupFileFolder folder) {
    final palette = AppPalette.of(context);
    return ListTile(
      key: Key('group-folder-${folder.id}'),
      dense: true,
      leading: Icon(Icons.folder_outlined, color: palette.textSecondary),
      title: Text(folder.folderName),
      subtitle: Text(folder.creatorName),
      onTap: () => _openFolder(folder.id, folder.folderName),
      trailing: folder.canManage
          ? IconButton(
              key: Key('group-folder-more-${folder.id}'),
              onPressed: () => _showFolderMenu(folder),
              icon: const Icon(Icons.more_horiz),
            )
          : null,
    );
  }

  Widget _buildFileRow(GroupFileRes file) {
    final palette = AppPalette.of(context);
    return ListTile(
      key: Key('group-file-row-${file.id}'),
      dense: true,
      leading: Icon(
        file.fileType == 0
            ? Icons.image_outlined
            : (file.fileType == 1
                  ? Icons.video_library_outlined
                  : Icons.insert_drive_file_outlined),
        color: palette.textSecondary,
      ),
      title: Text(file.fileName),
      subtitle: Row(
        children: [
          Text(_formatFileSize(file.fileSize)),
          SizedBox(width: 8.w),
          Text(file.uploaderName),
        ],
      ),
      onTap: () => _openFile(file),
      trailing: IconButton(
        key: Key('group-file-more-${file.id}'),
        onPressed: () => _showFileMenu(file),
        icon: const Icon(Icons.more_horiz),
      ),
    );
  }

  Widget _buildBody() {
    final palette = AppPalette.of(context);
    if (_loading && _folders.isEmpty && _files.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_failed && _folders.isEmpty && _files.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '群文件加载失败',
              style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                color: palette.textSecondary,
              ),
            ),
            SizedBox(height: 8.h),
            TextButton(
              onPressed: () => _load(reset: true),
              child: const Text('重试'),
            ),
          ],
        ),
      );
    }
    if (_folders.isEmpty && _files.isEmpty) {
      final text = _searchController.text.trim().isNotEmpty
          ? '没有找到相关文件'
          : (_folderId != null ? '文件夹为空' : '暂无群文件');
      return Center(
        child: Text(
          text,
          style: Theme.of(context).textTheme.bodyMedium!.copyWith(
            color: palette.textHint,
          ),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: () => _load(reset: true),
      child: ListView(
        controller: _scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.only(bottom: 16.h),
        children: [
          if (_folderId == null) ..._folders.map(_buildFolderRow),
          ..._files.map(_buildFileRow),
          if (_loadingMore)
            Padding(
              padding: EdgeInsets.symmetric(vertical: 12.h),
              child: const Center(child: CircularProgressIndicator()),
            ),
          if (_loadMoreFailed)
            Center(
              child: TextButton(
                onPressed: () {
                  setState(() => _loadMoreFailed = false);
                  _load();
                },
                child: const Text('加载失败，点击重试'),
              ),
            ),
        ],
      ),
    );
  }

  String get _sortLabel => switch (_sort) {
    'name_asc' => '文件名',
    'size_desc' => '大小',
    _ => '最近上传',
  };

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return Scaffold(
      backgroundColor: palette.sectionBg,
      body: SafeArea(
        child: Column(
          children: [
            PageHeader(
              title: _folderName ?? '群文件',
              showLeftBackIcon: true,
              onBack: _folderId != null
                  ? () => _openFolder(null, null)
                  : null,
              showRightIcon: false,
              showBorder: true,
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(16.w, 8.h, 16.w, 4.h),
              child: TextField(
                key: const Key('group-file-search'),
                controller: _searchController,
                textInputAction: TextInputAction.done,
                onEditingComplete: () {},
                onSubmitted: (_) => _load(reset: true),
                decoration: InputDecoration(
                  hintText: '搜索文件名',
                  prefixIcon: const Icon(Icons.search),
                  isDense: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppRadius.lg),
                  ),
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 4.h),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '已用 ${_formatFileSize(_usedBytes)} / ${_formatFileSize(_quotaBytes)}',
                      style: Theme.of(context).textTheme.bodySmall!.copyWith(
                        color: palette.textSecondary,
                      ),
                    ),
                  ),
                  PopupMenuButton<String>(
                    key: const Key('group-file-sort'),
                    initialValue: _sort,
                    onSelected: (value) {
                      setState(() => _sort = value);
                      _load(reset: true);
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'time_desc', child: Text('最近上传')),
                      PopupMenuItem(value: 'name_asc', child: Text('文件名')),
                      PopupMenuItem(value: 'size_desc', child: Text('大小')),
                    ],
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: 8.w,
                        vertical: 6.h,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.sort, size: 18),
                          SizedBox(width: 4.w),
                          Text(_sortLabel),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 4.h),
              child: Row(
                children: [
                  FilledButton(
                    onPressed: _uploading ? null : _pickUpload,
                    child: const Text('上传'),
                  ),
                  SizedBox(width: 8.w),
                  OutlinedButton(
                    onPressed: _uploading ? null : _createFolder,
                    child: const Text('新建文件夹'),
                  ),
                  if (_uploading)
                    Expanded(
                      child: Text(
                        '已上传 $_uploadedChunks / $_totalChunks',
                        textAlign: TextAlign.end,
                      ),
                    ),
                ],
              ),
            ),
            Expanded(child: _buildBody()),
          ],
        ),
      ),
    );
  }
}

class _NameDialog extends StatefulWidget {
  const _NameDialog({
    required this.title,
    required this.initial,
    required this.suffix,
  });

  final String title;
  final String initial;
  final String suffix;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initial);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: Row(
        children: [
          Expanded(
            child: TextField(
              key: const Key('group-rename-input'),
              controller: _controller,
              autofocus: true,
            ),
          ),
          if (widget.suffix.isNotEmpty) Text(widget.suffix),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, _controller.text),
          child: const Text('确定'),
        ),
      ],
    );
  }
}
