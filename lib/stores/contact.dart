import 'package:get/get.dart';
import 'package:zchat/api/contact.dart';
import 'package:zchat/model/contact.dart';
import 'package:zchat/model/enums/contact.dart';
import 'package:zchat/stores/token.dart';

// 联系人store
class UserContactController extends GetxController {
  // 联系人列表
  final userList = (<UserContactRes>[]).obs;
  // 群聊列表
  final groupList = (<UserContactRes>[]).obs;
  // 联系人/群聊列表是否在加载中（用于区分"加载中"和"确实为空"）
  final userLoading = true.obs;
  final groupLoading = true.obs;
  // 最近一次加载是否失败（失败且列表为空时显示重试态）
  final userLoadFailed = false.obs;
  final groupLoadFailed = false.obs;
  // 本地变更版本 + 请求序号，避免在途整表响应覆盖 WS 新增/修改
  final Map<String, int> _userVersions = {};
  final Map<String, int> _groupVersions = {};
  int _userListRequestSeq = 0;
  int _groupListRequestSeq = 0;

  void _touchUser(String contactId) {
    _userVersions[contactId] = (_userVersions[contactId] ?? 0) + 1;
  }

  void _touchGroup(String contactId) {
    _groupVersions[contactId] = (_groupVersions[contactId] ?? 0) + 1;
  }

  // 获取联系人列表
  Future<void> getUserContactList({String? expectedToken}) async {
    final requestSeq = ++_userListRequestSeq;
    final versionsBefore = Map<String, int>.of(_userVersions);
    final token = expectedToken ?? tokenManager.getToken();
    userLoading.value = true;
    userLoadFailed.value = false;
    try {
      final list = await getContactListApi(UserContactTypeEnum.user);
      if (tokenManager.getToken() != token ||
          requestSeq != _userListRequestSeq) {
        return;
      }
      userList.value = _mergeContacts(
        list,
        userList,
        versionsBefore,
        _userVersions,
      );
    } catch (_) {
      if (tokenManager.getToken() != token ||
          requestSeq != _userListRequestSeq) {
        return;
      }
      userLoadFailed.value = true;
      rethrow;
    } finally {
      if (tokenManager.getToken() == token &&
          requestSeq == _userListRequestSeq) {
        userLoading.value = false;
      }
    }
  }

  // 获取群聊列表
  Future<void> getGroupList({String? expectedToken}) async {
    final requestSeq = ++_groupListRequestSeq;
    final versionsBefore = Map<String, int>.of(_groupVersions);
    final token = expectedToken ?? tokenManager.getToken();
    groupLoading.value = true;
    groupLoadFailed.value = false;
    try {
      final list = await getContactListApi(UserContactTypeEnum.group);
      if (tokenManager.getToken() != token ||
          requestSeq != _groupListRequestSeq) {
        return;
      }
      groupList.value = _mergeContacts(
        list,
        groupList,
        versionsBefore,
        _groupVersions,
      );
    } catch (_) {
      if (tokenManager.getToken() != token ||
          requestSeq != _groupListRequestSeq) {
        return;
      }
      groupLoadFailed.value = true;
      rethrow;
    } finally {
      if (tokenManager.getToken() == token &&
          requestSeq == _groupListRequestSeq) {
        groupLoading.value = false;
      }
    }
  }

  List<UserContactRes> _mergeContacts(
    List<UserContactRes> serverList,
    List<UserContactRes> currentList,
    Map<String, int> versionsBefore,
    Map<String, int> currentVersions,
  ) {
    final currentById = {for (final item in currentList) item.contactId: item};
    final merged = <UserContactRes>[];
    final seen = <String>{};
    for (final server in serverList) {
      seen.add(server.contactId);
      final changed =
          (currentVersions[server.contactId] ?? 0) !=
          (versionsBefore[server.contactId] ?? 0);
      if (!changed) {
        merged.add(server);
      } else {
        final local = currentById[server.contactId];
        if (local != null) merged.add(local);
      }
    }
    for (final local in currentList) {
      if (seen.contains(local.contactId)) continue;
      final changed =
          (currentVersions[local.contactId] ?? 0) !=
          (versionsBefore[local.contactId] ?? 0);
      if (changed) merged.add(local);
    }
    return merged;
  }

  // 新增联系人（按 id 幂等：已存在则替换，避免推送与整表刷新竞态导致重复）
  void addContact(int contactType, UserContactRes contact) {
    if (UserContactTypeEnum.group == contactType) {
      final index = groupList.indexWhere(
        (g) => g.contactId == contact.contactId,
      );
      if (index != -1) {
        groupList[index] = contact;
      } else {
        groupList.add(contact);
      }
      _touchGroup(contact.contactId);
    } else if (UserContactTypeEnum.user == contactType) {
      final index = userList.indexWhere(
        (c) => c.contactId == contact.contactId,
      );
      if (index != -1) {
        userList[index] = contact;
      } else {
        userList.add(contact);
      }
      _touchUser(contact.contactId);
    }
  }

  // 删除联系人
  void del(String contactId, int contactType) {
    if (UserContactTypeEnum.group == contactType) {
      delGroup(contactId);
    } else if (UserContactTypeEnum.user == contactType) {
      delContact(contactId);
    }
  }

  // 删除好友
  void delContact(String userId) {
    userList.removeWhere((contact) => contact.contactId == userId);
    _touchUser(userId);
  }

  // 更新好友状态（拉黑/解除拉黑后同步本地联系人列表）
  void updateStatus(String contactId, int status) {
    final index = userList.indexWhere((c) => c.contactId == contactId);
    if (index == -1) {
      return;
    }
    userList[index].status = status;
    userList[index] = userList[index];
    _touchUser(contactId);
  }

  // 删除群聊
  void delGroup(String groupId) {
    groupList.removeWhere((group) => group.contactId == groupId);
    _touchGroup(groupId);
  }

  // 更新群名称
  void updateGroupName(String groupId, String groupName) {
    final index = groupList.indexWhere((group) => group.contactId == groupId);
    if (index != -1) {
      final group = groupList[index];
      group.originName = groupName;
      groupList[index] = group;
      _touchGroup(groupId);
    }
  }

  // 查找联系人
  UserContactRes? findUserContact(String contactId, int contactType) {
    if (UserContactTypeEnum.group == contactType) {
      return groupList.firstWhereOrNull((g) => g.contactId == contactId);
    } else if (UserContactTypeEnum.user == contactType) {
      return userList.firstWhereOrNull((c) => c.contactId == contactId);
    }
    return null;
  }

  UserContactRes? getUserContact(String contactId) {
    final contact = findUserContact(contactId, UserContactTypeEnum.group);
    if (contact != null) {
      return contact;
    }
    return findUserContact(contactId, UserContactTypeEnum.user);
  }

  // 更新联系人设置
  void updateContact(
    String contactId, {
    String? remark,
    String? groupNickname,
    int? disturb,
    int? permission,
  }) {
    final contact = getUserContact(contactId);
    if (contact == null) {
      return;
    }
    if (remark != null) {
      contact.remark = remark.isEmpty ? null : remark;
    }
    if (groupNickname != null) {
      contact.groupNickname = groupNickname.trim().isEmpty
          ? null
          : groupNickname;
    }
    if (disturb != null) {
      contact.disturb = disturb;
    }
    if (permission != null) {
      contact.permission = permission;
    }
    // 原地改字段不会触发 RxList 通知，重新赋值一次让界面刷新
    final groupIndex = groupList.indexWhere((g) => g.contactId == contactId);
    if (groupIndex != -1) {
      groupList[groupIndex] = contact;
      _touchGroup(contactId);
    } else {
      final userIndex = userList.indexWhere((u) => u.contactId == contactId);
      if (userIndex != -1) {
        userList[userIndex] = contact;
        _touchUser(contactId);
      }
    }
  }
}
