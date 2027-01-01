import 'dart:async';

// 应用初始化完成信号：证书信任、GetStorage、token 在 runApp 之后异步完成，
// MainPage 在开始拉取用户数据/连接 WebSocket 之前等待它。
final Completer<void> appReady = Completer<void>();
