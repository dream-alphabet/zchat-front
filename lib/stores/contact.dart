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

  // 获取联系人列表
  Future<void> getUserContactList({String? expectedToken}) async {
    final token = expectedToken ?? tokenManager.getToken();
    userLoading.value = true;
    userLoadFailed.value = false;
    try {
      final list = await getContactListApi(UserContactTypeEnum.user);
      if (tokenManager.getToken() != token) {
        return;
      }
      userList.value = list;
    } catch (_) {
      if (tokenManager.getToken() != token) {
        return;
      }
      userLoadFailed.value = true;
      rethrow;
    } finally {
      if (tokenManager.getToken() == token) {
        userLoading.value = false;
      }
    }
  }

  // 获取群聊列表
  Future<void> getGroupList({String? expectedToken}) async {
    final token = expectedToken ?? tokenManager.getToken();
    groupLoading.value = true;
    groupLoadFailed.value = false;
    try {
      final list = await getContactListApi(UserContactTypeEnum.group);
      if (tokenManager.getToken() != token) {
        return;
      }
      groupList.value = list;
    } catch (_) {
      if (tokenManager.getToken() != token) {
        return;
      }
      groupLoadFailed.value = true;
      rethrow;
    } finally {
      if (tokenManager.getToken() == token) {
        groupLoading.value = false;
      }
    }
  }

  // 新增联系人（按 id 幂等：已存在则替换，避免推送与整表刷新竞态导致重复）
  void addContact(int contactType, UserContactRes contact) {
    if (UserContactTypeEnum.group == contactType) {
      final index = groupList.indexWhere((g) => g.contactId == contact.contactId);
      if (index != -1) {
        groupList[index] = contact;
      } else {
        groupList.add(contact);
      }
    } else if (UserContactTypeEnum.user == contactType) {
      final index = userList.indexWhere((c) => c.contactId == contact.contactId);
      if (index != -1) {
        userList[index] = contact;
      } else {
        userList.add(contact);
      }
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
  }

  // 删除群聊
  void delGroup(String groupId) {
    groupList.removeWhere((group) => group.contactId == groupId);
  }

  // 更新群名称
  void updateGroupName(String groupId, String groupName) {
    final index = groupList.indexWhere((group) => group.contactId == groupId);
    if (index != -1) {
      final group = groupList[index];
      group.originName = groupName;
      groupList[index] = group;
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
    } else {
      final userIndex = userList.indexWhere((u) => u.contactId == contactId);
      if (userIndex != -1) {
        userList[userIndex] = contact;
      }
    }
  }
}
