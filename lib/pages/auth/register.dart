import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:zchat/api/user.dart';
import 'package:zchat/common/toast.dart';
import 'package:zchat/common/utils.dart';
import 'package:zchat/model/user.dart';
import 'package:zchat/theme/app_theme.dart';
import 'package:zchat/widgets/base64_image.dart';
import 'package:zchat/widgets/page_header.dart';
import 'package:flutter/services.dart';

// 注册页面
class RegisterPage extends StatefulWidget {
  const RegisterPage({super.key});

  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  // 昵称输入框控制器
  final _nicknameController = TextEditingController();
  // 邮箱输入框控制器
  final _emailController = TextEditingController();
  // 密码输入框控制器
  final _passwordController = TextEditingController();
  // 再次输入密码控制器
  final _rePasswordController = TextEditingController();
  // 验证码输入框控制器
  final _captchaController = TextEditingController();
  // 图形验证码(base64)
  String _captcha = '';
  // 图形验证码key
  String _captchaKey = '';
  // 行内错误提示
  String? _nicknameError;
  String? _emailError;
  String? _passwordError;
  String? _rePasswordError;
  String? _captchaError;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _getCaptcha();
  }

  @override
  void dispose() {
    _nicknameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _rePasswordController.dispose();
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

  InputDecoration _inputDecoration(
    BuildContext context,
    String hint, {
    String? label,
    String? errorText,
    String? helperText,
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
      helperText: helperText,
      helperStyle: Theme.of(context).textTheme.labelMedium!.copyWith(
        color: palette.textSecondary,
      ),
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
    return Row(
      children: [
        Expanded(
          flex: 1,
          child: TextField(
            controller: _captchaController,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _resgiter(),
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
    );
  }

  // 注册
  Future<void> _resgiter() async {
    if (_submitting) return;
    // 数据校验
    final nickname = _nicknameController.text.trim();
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    final rePassword = _rePasswordController.text;
    final userCaptcha = _captchaController.text.trim();
    final nicknameError =
        (nickname.length < 5 || nickname.length > 12) ? '昵称长度应为5-12位' : null;
    final emailError = !isValidEmail(email) ? '邮箱格式不正确' : null;
    final passwordError =
        (password.length < 8 || password.length > 20) ? '密码长度应为8-20位' : null;
    final rePasswordError =
        (password != rePassword) ? '两次密码输入不一致' : null;
    final captchaError = userCaptcha.isEmpty ? '验证码不能为空' : null;
    setState(() {
      _nicknameError = nicknameError;
      _emailError = emailError;
      _passwordError = passwordError;
      _rePasswordError = rePasswordError;
      _captchaError = captchaError;
    });
    if (nicknameError != null ||
        emailError != null ||
        passwordError != null ||
        rePasswordError != null ||
        captchaError != null) {
      return;
    }
    setState(() => _submitting = true);
    try {
      await registerApi(
        RegisterReq(
          nickname: nickname,
          email: email,
          password: password,
          captchaKey: _captchaKey,
          userCaptcha: userCaptcha,
        ),
      );
      ToastUtils.showGlobalToast(msg: '注册成功', duration: const Duration(milliseconds: 1500));
      // 退回上一页
      if (!mounted) return;
      Navigator.pop(context);
    } catch (e) {
      _getCaptcha();
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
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
                title: '注册',
                showRightIcon: false,
                showLeftBackIcon: true,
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
                      TextField(
                        controller: _nicknameController,
                        textInputAction: TextInputAction.next,
                        style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                          color: palette.textPrimary,
                        ),
                        onChanged: (_) {
                          if (_nicknameError != null) {
                            setState(() => _nicknameError = null);
                          }
                        },
                        decoration: _inputDecoration(
                          context,
                          '请输入昵称',
                          label: '昵称',
                          helperText: '昵称 5-12 位',
                          errorText: _nicknameError,
                        ),
                      ),
                      SizedBox(height: 16.h),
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
                        textInputAction: TextInputAction.next,
                        autofillHints: const [AutofillHints.newPassword],
                        style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                          color: palette.textPrimary,
                        ),
                        onChanged: (_) {
                          if (_passwordError != null) {
                            setState(() => _passwordError = null);
                          }
                        },
                        decoration: _inputDecoration(
                          context,
                          '请输入密码',
                          label: '密码',
                          helperText: '密码 8-20 位',
                          errorText: _passwordError,
                        ),
                      ),
                      SizedBox(height: 16.h),
                      TextField(
                        controller: _rePasswordController,
                        obscureText: true,
                        textInputAction: TextInputAction.next,
                        style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                          color: palette.textPrimary,
                        ),
                        onChanged: (_) {
                          if (_rePasswordError != null) {
                            setState(() => _rePasswordError = null);
                          }
                        },
                        decoration: _inputDecoration(
                          context,
                          '请再次输入密码',
                          label: '确认密码',
                          errorText: _rePasswordError,
                        ),
                      ),
                      SizedBox(height: 16.h),
                      _buildCaptchaInput(),
                      SizedBox(height: 12.h),
                      // 注册按钮
                      PrimaryButton(
                        text: '注册',
                        width: double.infinity,
                        height: 48,
                        busy: _submitting,
                        onPressed: _resgiter,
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
