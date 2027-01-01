import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:zchat/model/chat.dart';
import 'package:zchat/model/enums/contact.dart';
import 'package:zchat/stores/session.dart';

class MessageController extends GetxController {
  // 持久化实例
  final _storage = GetStorage();

  // 未读消息数量map(聊天消息，sessionId->数量)
  late final RxMap<String, int> unreadCount;
  // 未读消息数量map(其他消息，如联系人申请，朋友圈等)
  late final RxMap<String, int> otherUnreadCount;
  // 聊天消息总未读数量
  final chatUnreadTotal = 0.obs;
  // 通讯录总未读数量
  final contactUnreadTotal = 0.obs;
  // 每个会话客户端已计入未读/已读的最大服务端消息 id
  final Map<String, int> _seenMessageIds = {};
  int? _lastContactApplyId;
  // 本次运行内每个会话的已读版本；用于丢弃在聊天页清未读前发出的旧未读同步响应
  final Map<String, int> _sessionReadEpochs = {};
  // 登录态代次：登出/切换账号后丢弃登出前发出的未读同步响应
  int _authGeneration = 0;

  @override
  void onInit() {
    super.onInit();
    // 读取本地存储的未读消息数量
    final saved = _storage.read('unreadCount');
    if (saved != null && saved is Map<String, dynamic>) {
      // 将 Map<String, dynamic> 转换为 Map<String, int>
      final converted = saved.map((key, value) {
        // 确保 value 是 int，如果不是则尝试转换或设为 0
        final intValue = (value as int?) ?? 0;
        return MapEntry(key, intValue);
      });
      unreadCount = RxMap<String, int>.from(converted);
    } else {
      unreadCount = RxMap<String, int>();
    }
    final otherSaved = _storage.read('otherUnreadCount');
    if (otherSaved != null && otherSaved is Map<String, dynamic>) {
      // 将 Map<String, dynamic> 转换为 Map<String, int>
      final converted = otherSaved.map((key, value) {
        // 确保 value 是 int，如果不是则尝试转换或设为 0
        final intValue = (value as int?) ?? 0;
        return MapEntry(key, intValue);
      });
      otherUnreadCount = RxMap<String, int>.from(converted);
    } else {
      otherUnreadCount = RxMap<String, int>();
    }
    final seen = _storage.read('seenMessageIds');
    if (seen is Map) {
      seen.forEach((key, value) {
        if (key is String && value is num && value > 0) {
          _seenMessageIds[key] = value.toInt();
        }
      });
    }
    final applyId = _storage.read('lastContactApplyId');
    if (applyId is num && applyId > 0) {
      _lastContactApplyId = applyId.toInt();
    }
    // 第一次计算
    chatUnreadTotal.value = _calcChatUnreadTotal();
    contactUnreadTotal.value = otherUnreadCount.keys.fold(0, (sum, key) {
      if ([UnreadType.contactApply].contains(key)) {
        return sum + otherUnreadCount[key]!;
      }
      return sum;
    });
    // 监听变化并持久化
    ever(unreadCount, (_) {
      chatUnreadTotal.value = _calcChatUnreadTotal();
      _storage.write('unreadCount', unreadCount);
    });
    // 会话列表加载/更新(如切换免打扰)时重新计算聊天总未读
    final sessionStore = Get.find<ChatSessionStore>();
    ever(sessionStore.sessionList, (_) {
      chatUnreadTotal.value = _calcChatUnreadTotal();
    });
    ever(otherUnreadCount, (_) {
      contactUnreadTotal.value = otherUnreadCount.keys.fold(0, (sum, key) {
        if ([UnreadType.contactApply].contains(key)) {
          return sum + otherUnreadCount[key]!;
        }
        return sum;
      });
      _storage.write('otherUnreadCount', otherUnreadCount);
    });
  }

  Map<String, int> get seenMessageIds => Map<String, int>.of(_seenMessageIds);
  int? get lastContactApplyId => _lastContactApplyId;
  Map<String, int> get sessionReadEpochs => Map<String, int>.of(_sessionReadEpochs);
  int get authGeneration => _authGeneration;

  void _bumpReadEpoch(String key) {
    _sessionReadEpochs[key] = (_sessionReadEpochs[key] ?? 0) + 1;
  }

  void noteSessionMessage(String sessionId, int? messageId) {
    if (sessionId.isEmpty || messageId == null || messageId <= 0) return;
    final current = _seenMessageIds[sessionId] ?? 0;
    if (messageId <= current) return;
    if (_seenMessageIds.containsKey(sessionId)) {
      _seenMessageIds.remove(sessionId);
    } else if (_seenMessageIds.length >= 1000) {
      _seenMessageIds.remove(_seenMessageIds.keys.first);
    }
    _seenMessageIds[sessionId] = messageId;
    _storage.write('seenMessageIds', _seenMessageIds);
  }

  void noteContactApplyId(int? applyId) {
    if (applyId == null || applyId <= 0) return;
    if (_lastContactApplyId != null && applyId <= _lastContactApplyId!) return;
    _lastContactApplyId = applyId;
    _storage.write('lastContactApplyId', applyId);
  }

  void applyUnreadSync(
    List<dynamic> items, [
    Map<String, int>? requestEpochs,
  ]) {
    for (final raw in items) {
      if (raw is! Map) continue;
      final sessionId = raw['sessionId'];
      final count = (raw['unreadCount'] as num?)?.toInt() ?? 0;
      if (sessionId is! String || sessionId.isEmpty || count <= 0) continue;
      if (requestEpochs != null &&
          (requestEpochs[sessionId] ?? 0) !=
              (_sessionReadEpochs[sessionId] ?? 0)) {
        continue;
      }
      final lastId = (raw['lastMessageId'] as num?)?.toInt();
      if (sessionId == UnreadType.contactApply) {
        addUnreadCountByStep(sessionId, count);
        noteContactApplyId(lastId);
      } else {
        addSessionUnreadCountByStep(sessionId, count);
        noteSessionMessage(sessionId, lastId);
      }
    }
  }

  // 计算聊天总未读（免打扰会话的未读不计入tab角标，参考微信）
  int _calcChatUnreadTotal() {
    final sessionStore = Get.find<ChatSessionStore>();
    // 免打扰会话的sessionId集合
    final disturbedIds = sessionStore.sessionList
        .where((s) => s.disturb == DisturbStatusEnum.open)
        .map((s) => s.sessionId)
        .toSet();
    return unreadCount.entries.fold(0, (sum, entry) {
      if (disturbedIds.contains(entry.key)) {
        return sum;
      }
      return sum + entry.value;
    });
  }

  // 新增指定会话的未读消息数量
  void addSessionUnreadCount(String sessionId) {
    addSessionUnreadCountByStep(sessionId, 1);
  }

  void addSessionUnreadCountByStep(String sessionId, int count) {
    unreadCount[sessionId] = (unreadCount[sessionId] ?? 0) + count;
  }

  // 设置指定会话未读消息数量（覆盖）
  void setSessionUnreadCount(String sessionId, int count) {
    unreadCount[sessionId] = count;
  }

  // 清零指定会话未读消息数量
  void clearSessionUnreadCount(String sessionId) {
    _bumpReadEpoch(sessionId);
    unreadCount[sessionId] = 0;
  }

  // 会话列表刷新后清掉已不存在会话的未读，避免离线期间被删除/退出的会话红点永远残留
  void retainSessionUnreadCounts(Iterable<String> sessionIds) {
    final valid = sessionIds.toSet();
    final staleIds = staleUnreadSessionIds(unreadCount.keys, valid);
    for (final id in staleIds) {
      _bumpReadEpoch(id);
      unreadCount.remove(id);
    }
    final staleSeen = _seenMessageIds.keys.where((id) => !valid.contains(id)).toList();
    if (staleSeen.isNotEmpty) {
      for (final id in staleSeen) {
        _bumpReadEpoch(id);
        _seenMessageIds.remove(id);
      }
      _storage.write('seenMessageIds', _seenMessageIds);
    }
    chatUnreadTotal.value = _calcChatUnreadTotal();
  }

  // 新增指定消息类型未读数量
  void addUnreadCount(String unreadType) {
    addUnreadCountByStep(unreadType, 1);
  }

  // 新增指定消息类型未读数量
  void addUnreadCountByStep(String unreadType, int count) {
    otherUnreadCount[unreadType] = (otherUnreadCount[unreadType] ?? 0) + count;
  }

  // 设置指定消息类型未读数量（覆盖）
  void setUnreadCount(String unreadType, int count) {
    otherUnreadCount[unreadType] = count;
  }

  // 清零指定消息类型未读数量
  void clearUnreadCount(String unreadType) {
    _bumpReadEpoch(unreadType);
    otherUnreadCount[unreadType] = 0;
  }

  // 退出登录/切换账号时清空本地未读缓存，避免下一个账号看到上一个账号的红点
  void resetForLogout() {
    _authGeneration++;
    unreadCount.clear();
    otherUnreadCount.clear();
    _seenMessageIds.clear();
    _lastContactApplyId = null;
    _sessionReadEpochs.clear();
    _storage.remove('unreadCount');
    _storage.remove('otherUnreadCount');
    _storage.remove('seenMessageIds');
    _storage.remove('lastContactApplyId');
  }
}

// 未读消息类型
class UnreadType {
  // 联系人申请
  static final contactApply = 'contactApply';
}
