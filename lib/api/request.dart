import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:zchat/common/toast.dart';
import 'package:zchat/common/constants.dart';
import 'package:zchat/common/websocket.dart';
import 'package:zchat/model/common.dart';
import 'package:zchat/routes/index.dart';
import 'package:zchat/stores/token.dart';

// 请求工具类
class DioRequest {
  final _dio = Dio();
  @visibleForTesting
  Dio get dio => _dio;
  // 并发请求同时 401 时只跳转一次登录页；绑定触发它的失败 token，重新登录后的新 401 不受旧标记影响
  String? _handlingUnauthorizedToken;

  DioRequest() {
    // 设置基础地址和超时时间
    _dio.options.baseUrl = GlobalConstants.baseUrl;
    _dio.options.connectTimeout = Duration(seconds: GlobalConstants.timeout);
    _dio.options.sendTimeout = Duration(seconds: GlobalConstants.timeout);
    _dio.options.receiveTimeout = Duration(seconds: GlobalConstants.timeout);

    // 添加拦截器
    _addInterceptors();
  }

  // 添加拦截器
  void _addInterceptors() {
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          final token = tokenManager.getToken();
          // 往请求头中写入token
          if (token.isNotEmpty) {
            request.headers['token'] = token;
          }
          request.extra['authToken'] = token;
          handler.next(request);
        },
        onResponse: (response, handler) {
          // 响应成功
          if (response.statusCode! >= 200 && response.statusCode! < 300) {
            return handler.next(response);
          }
          // 响应失败
          handler.reject(
            DioException(
              requestOptions: response.requestOptions,
              message: response.data['msg'] ?? '请求失败',
            ),
          );
        },
        onError: (error, handler) async {
          print('error, statusCode: ${error.response?.statusCode}');
          if (error.response?.statusCode == 401) {
            final failedToken = error.requestOptions.extra['authToken']
                    ?? error.requestOptions.headers['token'];
            final currentToken = tokenManager.getToken();
            // 旧请求晚到的 401 不能清掉用户刚重新登录的新 token
            if ((failedToken ?? '') != '' && failedToken == currentToken) {
              // 清理本地 token、内存 store 与旧 WebSocket，避免重新登录后带出旧账号数据。
              // clearLocalSession 内部会 await，并发 401 可能在它之后用户已重新登录：
              // 只清仍属于这次失败 token 的会话，清完若 token 已变则放弃跳转
              await clearLocalSessionIfMatches(failedToken);
              // 清理成功后 token 为空；只有期间用户已换用新的非空 token 才放弃跳转
              if (!shouldRedirectToLogin(failedToken, tokenManager.getToken())) {
                return handler.reject(
                  DioException(
                    requestOptions: error.requestOptions,
                    message: '未登录',
                  ),
                );
              }
              if (_handlingUnauthorizedToken != failedToken) {
                _handlingUnauthorizedToken = failedToken;
                final ctx = globalNavigatorKey.currentContext;
                if (ctx != null) {
                  // 关闭所有页面并跳转到登录页面
                  Navigator.pushNamedAndRemoveUntil(
                    ctx,
                    RoutePath.login,
                    (route) => false,
                  );
                }
                // 给后续重新登录留出窗口，避免旧并发请求继续重复跳转
                Future.delayed(const Duration(seconds: 2), () {
                  if (_handlingUnauthorizedToken == failedToken) {
                    _handlingUnauthorizedToken = null;
                  }
                });
              }
            } else {
              error.requestOptions.extra['silentError'] = true;
            }
            return handler.reject(
              DioException(
                requestOptions: error.requestOptions,
                message: '未登录',
              ),
            );
          }
          // 优先使用后端返回的业务提示（4xx/5xx 响应体仍是 Result JSON）
          String msg = '请求失败';
          final data = error.response?.data;
          if (data is Map && data['msg'] is String && (data['msg'] as String).isNotEmpty) {
            msg = data['msg'] as String;
          }
          handler.reject(withReadableMessage(error, msg));
        },
      ),
    );
  }

  // get请求
  Future<dynamic> get(String url, {Map<String, dynamic>? params}) {
    return _handleResponse(_dio.get(url, queryParameters: params));
  }

  // post请求
  Future<dynamic> post(
    String url, {
    Map<String, dynamic>? data,
    Duration? timeout,
  }) {
    return _handleResponse(
      _dio.post(
        url,
        data: data,
        options: timeout == null
            ? null
            : Options(sendTimeout: timeout, receiveTimeout: timeout),
      ),
    );
  }

  // 文件上传请求（大文件/多图上传需要更长超时；纯文本消息可传更短超时）
  Future<dynamic> upload(
    String url,
    FormData formData, {
    Duration timeout = const Duration(minutes: 5),
  }) {
    return _handleResponse(_dio.post(
      url,
      data: formData,
      options: Options(sendTimeout: timeout, receiveTimeout: timeout),
    ));
  }

  // 处理响应结果
  Future<dynamic> _handleResponse(Future<Response<dynamic>> task) async {
    try {
      final res = await task;
      final result = Result.fromJson(res.data);
      // 判断业务状态吗是否成功
      if (result.code == GlobalConstants.successCode) {
        return result.data;
      }
      throw DioException(
        requestOptions: res.requestOptions,
        message: result.msg,
      );
    } on DioException catch (e) {
      print('请求错误: ${e.message}');
      final message = friendlyError(e);
      if (e.requestOptions.extra['silentError'] != true) {
        ToastUtils.showGlobalToast(msg: message);
      }
      // 把可读文案写回 DioException，页面 catch 后直接展示 e.message 也能拿到人话
      throw withReadableMessage(e, message);
    }
  }
}

/// 401 清理后是否仍需跳转登录页：期间已换成新的非空 token 时不跳转
bool shouldRedirectToLogin(String? failedToken, String currentToken) {
  return currentToken.isEmpty || currentToken == failedToken;
}

/// 只替换用户可读文案，保留原错误的类型/响应/底层错误，避免 friendlyError 丢失判断依据
DioException withReadableMessage(DioException error, String message) {
  return DioException(
    requestOptions: error.requestOptions,
    response: error.response,
    type: error.type,
    error: error.error,
    message: message,
  );
}

/// 统一把网络/服务端错误映射成用户能看懂的中文提示（见 DESIGN.md 的 Do's）
String friendlyError(DioException e) {
  switch (e.type) {
    case DioExceptionType.connectionTimeout:
    case DioExceptionType.sendTimeout:
    case DioExceptionType.receiveTimeout:
    case DioExceptionType.transformTimeout:
      return '网络超时，请稍后重试';
    case DioExceptionType.connectionError:
      return '网络不可用，请检查网络后重试';
    case DioExceptionType.badCertificate:
      return '安全证书校验失败';
    case DioExceptionType.badResponse:
      final data = e.response?.data;
      if (data is Map && data['msg'] is String && (data['msg'] as String).isNotEmpty) {
        return data['msg'] as String;
      }
      final status = e.response?.statusCode ?? 0;
      if (status >= 500) {
        return '服务暂时不可用，请稍后重试';
      }
      if (status == 404) {
        return '请求的内容不存在';
      }
      return '请求失败($status)';
    case DioExceptionType.cancel:
      return '请求已取消';
    case DioExceptionType.unknown:
      return e.message != null && e.message!.isNotEmpty && !e.message!.contains('SocketException')
          ? e.message!
          : '网络不可用，请检查网络后重试';
  }
}

final request = DioRequest();
