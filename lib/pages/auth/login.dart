import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:zchat/api/user.dart';
import 'package:zchat/common/toast.dart';
import 'package:zchat/common/utils.dart';
import 'package:zchat/common/constants.dart';
import 'package:zchat/model/user.dart';
import 'package:zchat/stores/token.dart';
import 'package:zchat/theme/app_theme.dart';
import 'package:zchat/widgets/base64_image.dart';
import 'package:zchat/widgets/page_header.dart';

// 登录页面
class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  // 邮箱输入框控制器
  final _emailController = TextEditingController();
  // 密码输入框控制器
  final _passwordController = TextEditingController();
  // 验证码输入框控制器
  final _captchaController = TextEditingController();
  // 图形验证码(base64)
  String _captcha = '';
  // 图形验证码key
  String _captchaKey = '';
  // 行内错误提示（代替只弹 toast，避免用户反复提交）
  String? _emailError;
  String? _passwordError;
  String? _captchaError;
  // 是否正在登录，防重复点击
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _getCaptcha();
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _captchaController.dispose();
    super.dispose();
  }

  // 获取图形验证码（限流/网络失败时 request.dart 已弹提示，这里避免未捕获异常）
  Future<void> _getCaptcha() async {
    try {
      final res = await getCaptchaApi();
      if (!mounted) return;
      setState(() {
        _captcha = res.captcha;
        _captchaKey = res.captchaKey;
        _captchaController.clear();
        _captchaError = null;
      });
    } catch (_) {
      // 保留当前验证码状态，用户可点击验证码图片重试
    }
  }

  // 登录
  Future<void> _login() async {
    if (_submitting) return;
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    final userCaptcha = _captchaController.text.trim();
    // 行内校验：一次把错误全部标出来，而不是只弹 toast
    final emailError = !isValidEmail(email) ? '邮箱格式不正确' : null;
    final passwordError = password.isEmpty ? '密码不能为空' : null;
    final captchaError = userCaptcha.isEmpty ? '验证码不能为空' : null;
    setState(() {
      _emailError = emailError;
      _passwordError = passwordError;
      _captchaError = captchaError;
    });
    if (emailError != null || passwordError != null || captchaError != null) {
      return;
    }
    setState(() => _submitting = true);
    try {
      // 请求接口
      final res = await loginApi(
        LoginReq(
          email: email,
          password: password,
          captchaKey: _captchaKey,
          userCaptcha: userCaptcha,
        ),
      );
      // 存储token
      await tokenManager.setToken(res.token);
      ToastUtils.showGlobalToast(msg: '登录成功', duration: const Duration(milliseconds: 1500));
      if (!mounted) return;
      // 跳转到主页
      Navigator.pushNamedAndRemoveUntil(
        context,
        RoutePath.main,
        (route) => false,
      );
    } catch (e) {
      _getCaptcha();
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  InputDecoration _inputDecoration(
    BuildContext context,
    String hint, {
    String? label,
    String? errorText,
  }) {
    final palette = AppPalette.of(context);
    return InputDecoration(
      filled: true,
      fillColor: palette.inputBg,
      labelText: label,
      labelStyle: Theme.of(context).textTheme.bodyMedium!.copyWith(
        color: palette.textSecondary,
      ),
      floatingLabelStyle: Theme.of(context).textTheme.bodySmall!.copyWith(
        color: palette.link,
      ),
      hintText: hint,
      hintStyle: Theme.of(context).textTheme.bodyMedium!.copyWith(
        color: palette.textHint,
      ),
      errorText: errorText,
      errorStyle: Theme.of(context).textTheme.labelMedium!.copyWith(
        color: palette.dangerText,
      ),
      border: OutlineInputBorder(
        borderSide: BorderSide.none,
        borderRadius: BorderRadius.circular(AppRadius.lg.r),
      ),
      contentPadding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 14.h),
    );
  }

  // 构建图形验证码输入框
  Widget _buildCaptchaInput() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              flex: 1,
              child: TextField(
                controller: _captchaController,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _login(),
                style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                  color: AppPalette.of(context).textPrimary,
                ),
                decoration: _inputDecoration(
                  context,
                  '请输入验证码',
                  label: '验证码',
                  errorText: _captchaError,
                ),
              ),
            ),
            SizedBox(width: 10.w),
            Semantics(
              label: '验证码图片，点击刷新',
              button: true,
              excludeSemantics: true,
              onTap: _getCaptcha,
              child: InkWell(
                onTap: _getCaptcha,
                child: Base64Image(
                  base64String: _captcha,
                  onRefreshCaptcha: _getCaptcha,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return Scaffold(
      backgroundColor: palette.surface,
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: palette.overlay,
        child: SafeArea(
          child: Column(
            children: [
              PageHeader(
                title: '登录',
                showRightIcon: false,
                showLeftBackIcon: false,
                showBorder: false,
              ),
              Expanded(
                child: SingleChildScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: EdgeInsetsGeometry.symmetric(
                    horizontal: 20.w,
                    vertical: 12.h,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(height: 20.h),
                      // 邮箱
                      TextField(
                        controller: _emailController,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        autofillHints: const [AutofillHints.email],
                        style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                          color: palette.textPrimary,
                        ),
                        onChanged: (_) {
                          if (_emailError != null) {
                            setState(() => _emailError = null);
                          }
                        },
                        decoration: _inputDecoration(
                          context,
                          'name@example.com',
                          label: '邮箱',
                          errorText: _emailError,
                        ),
                      ),
                      SizedBox(height: 16.h),
                      // 密码
                      TextField(
                        controller: _passwordController,
                        obscureText: true,
                        textInputAction: TextInputAction.done,
                        autofillHints: const [AutofillHints.password],
                        style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                          color: palette.textPrimary,
                        ),
                        onSubmitted: (_) => _login(),
                        decoration: _inputDecoration(
                          context,
                          '请输入密码',
                          label: '密码',
                          errorText: _passwordError,
                        ),
                      ),
                      SizedBox(height: 16.h),
                      _buildCaptchaInput(),
                      SizedBox(height: 4.h),
                      Align(
                        alignment: Alignment.centerRight,
                        child: Semantics(
                          button: true,
                          label: '没有账号，去注册',
                          excludeSemantics: true,
                          onTap: () {
                            Navigator.pushNamed(context, RoutePath.register);
                          },
                          child: InkWell(
                            onTap: () {
                              // 跳转到注册页面
                              Navigator.pushNamed(context, RoutePath.register);
                            },
                            child: Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: 4.w,
                                vertical: 10.h,
                              ),
                              child: Text(
                                '没有账号？去注册',
                                style: Theme.of(context).textTheme.bodySmall!.copyWith(
                                  color: palette.link,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      SizedBox(height: 16.h),
                      // 登录按钮
                      PrimaryButton(
                        text: '登录',
                        width: double.infinity,
                        height: 48,
                        busy: _submitting,
                        onPressed: _login,
                      ),
                      SizedBox(height: 20.h),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
