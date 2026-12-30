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
  // 并发请求同时 401 时只跳转一次登录页
  bool _handlingUnauthorized = false;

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
            if ((failedToken ?? '') == currentToken) {
              // 清理本地 token、内存 store 与旧 WebSocket，避免重新登录后带出旧账号数据
              await clearLocalSession();
              if (!_handlingUnauthorized) {
                _handlingUnauthorized = true;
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
                  _handlingUnauthorized = false;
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
          handler.reject(
            DioException(requestOptions: error.requestOptions, message: msg),
          );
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
    bool isFormData = false,
  }) {
    return _handleResponse(
      _dio.post(url, data: isFormData ? FormData.fromMap(data ?? {}) : data),
    );
  }

  // 文件上传请求（大文件/多图上传需要更长超时）
  Future<dynamic> upload(String url, FormData formData) {
    return _handleResponse(_dio.post(
      url,
      data: formData,
      options: Options(
        sendTimeout: const Duration(minutes: 5),
        receiveTimeout: const Duration(minutes: 5),
      ),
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
      if (e.requestOptions.extra['silentError'] != true) {
        ToastUtils.showGlobalToast(msg: e.message ?? '请求失败');
      }
      rethrow;
    }
  }
}

final request = DioRequest();
