// 全局常量类
class GlobalConstants {
  // 主机地址（构建时可通过 --dart-define=ZCHAT_HOST=x.x.x.x 覆盖）
  static const host = String.fromEnvironment(
    'ZCHAT_HOST',
    defaultValue: '192.168.1.151',
  );
  // 传输协议：默认 HTTPS/WSS，本地调试可传 --dart-define=ZCHAT_SCHEME=http
  static const scheme = String.fromEnvironment(
    'ZCHAT_SCHEME',
    defaultValue: 'https',
  );
  static const wsScheme = String.fromEnvironment(
    'ZCHAT_WS_SCHEME',
    defaultValue: 'wss',
  );
  // api请求基础地址
  static const baseUrl = '$scheme://$host/api';
  // ws连接地址
  static const wsUrl = '$wsScheme://$host/ws';
  // 文件访问基础地址
  static const fileUrl = '$scheme://$host/files';
  // 头像文件访问地址
  static const avatarUrl = '$fileUrl/avatar';
  // 消息文件访问地址
  static const msgFileUrl = '$fileUrl/messages';
  // 群文件访问地址
  static const groupFileUrl = '$fileUrl/group_files';
  // 朋友圈背景访问地址
  static const momentsBackgroundUrl = '$fileUrl/moments_background';
  // 默认用户头像
  static const defaultAvatar = 'lib/assets/images/default_user.png';
  // 超时时间
  static const timeout = 5;
  // 业务状态
  // 成功状态
  static const successCode = 200;
  // 文件大小限制(单位: 字节)
  // 图片不能大于50MB
  static const imageMaxMB = 50;
  static const imageMaxSize = imageMaxMB * 1000 * 1000;
  // 视频不能大于100MB
  static const videoMaxMB = 100;
  static const videoMaxSize = videoMaxMB * 1000 * 1000;
  // 其余文件不能大于100MB
  static const fileMaxMB = 100;
  static const fileMaxSize = fileMaxMB * 1000 * 1000;
  // 头像/群封面/朋友圈背景上限（与后端 FileTools.saveAvatar 的 5MB 保持一致）
  static const avatarMaxMB = 5;
  static const avatarMaxSize = avatarMaxMB * 1000 * 1000;
  // 单次请求总上传上限（低于 nginx/后端 120MB 限制，留出 multipart 开销）
  static const uploadMaxMB = 115;
  static const uploadMaxSize = uploadMaxMB * 1000 * 1000;
  // 朋友圈单个视频上限（与后端时长/大小限制保持一致）
  static const momentVideoMaxMB = 100;
  static const momentVideoMaxSize = momentVideoMaxMB * 1000 * 1000;
  static const momentVideoMaxSeconds = 60;
  // 支持的媒体格式
  // 图片格式
  static const imageFormats = ['jpg', 'jpeg', 'png', 'gif', 'webp', 'bmp'];
  // 视频格式
  static const videoFormats = ['mp4'];
  // 撤回时间限制(5分钟)
  static const recallLimit = 5 * 60 * 1000;
  // 机器人用户id(后端Constants.ROBOT_USER_ID)
  static const robotContactId = 'URobot';
}

// api请求路径常量
class Api {
  static const getCaptcha = '/user/captcha';
  static const login = '/user/login';
  static const logout = '/user/logout';
  static const register = '/user/register';
  static const getUserInfo = '/user/userInfo';
  static const updateUserAvatar = '/user/updateAvatar';
  static const updateUserInfo = '/user/updateInfo';
  static const turnCredentials = '/user/turnCredentials';
  static const searchContactExist = '/contact/searchExist';
  static const getContactInfo = '/contact/contactInfo';
  static const sendContactApply = '/contact/sendApply';
  static const getContactApplyList = '/contact/apply';
  static const handleApply = '/contact/apply/handle';
  static const getContactList = '/contact/list';
  static const searchContact = '/contact/search';
  static const delContact = '/contact/delete';
  static const blockContact = '/contact/block';
  static const unblockContact = '/contact/unblock';
  static const getBlacklist = '/contact/blacklist';
  static const getChatSessionList = '/chat/session/list';
  static const unreadSync = '/chat/unread/sync';
  static const sendMessage = '/chat/send';
  static const recallMessage = '/chat/message/recall/';
  static const getMsgList = '/chat/message/list';
  static const shareMessage = '/chat/message/share';
  static const searchChatMessage = '/chat/message/search';
  static const getMsgPageNum = '/chat/message/pageNum';
  static const addFavorite = '/chat/favorite/add';
  static const removeFavorite = '/chat/favorite/remove/';
  static const getFavoriteList = '/chat/favorite/list';
  static const createGroup = '/group/create';
  static const getGroupSettings = '/group/settings/';
  static const searchGroupMember = '/group/searchMember';
  static const dissolveGroup = '/group/dissolve/';
  static const updateGroup = '/group/update/';
  static const updateContactSetting = '/contact/updateSetting';
  static const getGroupFileList = '/group/file/list';
  static const initGroupFileUpload = '/group/file/upload/init';
  static const uploadGroupFileChunk = '/group/file/upload/chunk';
  static const completeGroupFileUpload = '/group/file/upload/complete';
  static const cancelGroupFileUpload = '/group/file/upload/cancel';
  static const downloadGroupFile = '/group/file/download/';
  static const renameGroupFile = '/group/file/rename/';
  static const deleteGroupFile = '/group/file/delete/';
  static const createGroupFolder = '/group/file/folder/create';
  static const renameGroupFolder = '/group/file/folder/rename/';
  static const deleteGroupFolder = '/group/file/folder/delete/';
  // 朋友圈
  static const moments = '/moments';
  static const publishMoments = '/moments/publish';
  static const getMomentsTimeline = '/moments/timeline';
  static const getUserMoments = '/moments/user';
  static const updateMomentsBackground = '/moments/updateBackground';
}

// 路由路径常量
class RoutePath {
  // 主页面
  static const main = 'main';
  // 登录
  static const login = 'login';
  // 注册
  static const register = 'register';
  // 新的朋友(查看好友申请)
  static const newFriend = 'newFriend';
  // 群聊(查看加入的群聊)
  static const groupChat = 'groupChat';
  // 联系人信息(用户/群聊)
  static const contactInfo = 'contactInfo';
  // 朋友圈
  static const moments = 'moments';
  // 朋友圈发布页面
  static const momentsPublish = 'momentsPublish';
  // 用户朋友圈页面
  static const momentsUser = 'momentsUser';
  // 朋友圈接口
  static const publishMoments = 'publishMoments';
  // 扫一扫
  static const scan = 'scan';
  // 添加朋友
  static const addFriend = 'addFriend';
  // 创建群聊
  static const createGroup = 'createGroup';
  // 搜索好友(用户/群聊)
  static const searchContact = 'searchContact';
  // 我的二维码
  static const myQRCode = 'myQRCode';
  // 用户中心
  static const my = 'my';
  // 性别
  static const gender = 'gender';
  // 个性签名
  static const personDesc = 'personDesc';
  // 帮助与反馈
  static const helpFeedback = 'helpFeedback';
  // 黑名单
  static const blacklist = 'blacklist';
  // 收藏
  static const favorite = 'favorite';
  // 聊天信息
  static const chatInfo = 'chatInfo';
  // 好友设置
  static const friendSetting = 'friendSetting';
  // 好友备注
  static const friendRemark = 'friendRemark';
  // 好友权限
  static const friendAuthority = 'friendAuthority';
  // 群聊设置
  static const groupSetting = 'groupSetting';
  // 群文件
  static const groupFile = 'groupFile';
  // 添加到通讯录
  static const addContact = 'addContact';
  // 验证联系人申请
  static const verifyApply = 'verifyApply';
  // 聊天消息
  static const chatMessage = 'chatMessage';
  // 视频通话
  static const videoCall = 'videoCall';
  // 语音通话
  static const voiceCall = 'voiceCall';
  // 选择联系人
  static const contactSelect = 'contactSelect';
  // 群名称
  static const groupName = 'groupName';
  // 群公告
  static const groupNotice = 'groupNotice';
  // 群备注
  static const groupRemark = 'groupRemark';
  // 群二维码
  static const groupQrcode = 'groupQrcode';
  // 我在群里的昵称
  static const groupNickname = 'groupNickname';
  // 查找聊天记录
  static const chatHistory = 'chatHistory';
}
