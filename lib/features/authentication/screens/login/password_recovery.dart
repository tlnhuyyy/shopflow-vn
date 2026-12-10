import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:online_shop/common/widgets/app/app_button.dart';
import 'package:online_shop/common/widgets/app/app_panel.dart';
import 'package:online_shop/utils/constants/text_strings.dart';
import 'package:online_shop/utils/theme/tokens/app_insets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'login.dart';
import 'widgets/social_buttons.dart';

class PasswordRecoveryScreen extends StatefulWidget {
  const PasswordRecoveryScreen({
    super.key,
    this.initialEmail = '',
    this.setPassword = false,
  });

  final String initialEmail;
  final bool setPassword;

  @override
  State<PasswordRecoveryScreen> createState() => _PasswordRecoveryScreenState();
}

class _PasswordRecoveryScreenState extends State<PasswordRecoveryScreen> {
  static const _requestTimeout = Duration(seconds: 25);
  final _form = GlobalKey<FormState>();
  late final _input = TextEditingController(text: widget.initialEmail);
  final _confirmation = TextEditingController();
  bool _loading = false;
  bool _passwordSaved = false;
  String? _message;

  @override
  void dispose() {
    _input.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  Future<void> _submit({bool signOutOnly = false}) async {
    if (_loading ||
        (!signOutOnly && !_passwordSaved && !_form.currentState!.validate())) {
      return;
    }
    setState(() {
      _loading = true;
      _message = null;
    });

    final auth = Supabase.instance.client.auth;
    try {
      if (widget.setPassword) {
        if (!signOutOnly && !_passwordSaved) {
          // Đăng nhập cũng cắt khoảng trắng ở hai đầu mật khẩu.
          await auth
              .updateUser(UserAttributes(password: _input.text.trim()))
              .timeout(_requestTimeout);
          if (!mounted) return;
          setState(() => _passwordSaved = true);
        }
        await auth.signOut().timeout(_requestTimeout);
        if (mounted) {
          Get.offAll<void>(() => const LoginScreen());
        }
      } else {
        await auth
            .resetPasswordForEmail(
              _input.text.trim(),
              redirectTo: kDeepLinkDangNhap,
            )
            .timeout(_requestTimeout);
        if (mounted) {
          setState(
            () =>
                _message =
                    'Nếu email đã đăng ký, bạn sẽ nhận được liên kết đặt lại mật khẩu.',
          );
        }
      }
    } on AuthException catch (error) {
      if (mounted) {
        setState(() => _message = TText.authErrorMessage(error.message));
      }
    } catch (_) {
      if (mounted) {
        setState(() => _message = 'Vui lòng kiểm tra kết nối mạng và thử lại.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String? _validateInput(String? value) {
    final text = value?.trim() ?? '';
    if (widget.setPassword) {
      return text.length < 6 ? 'Mật khẩu cần ít nhất 6 ký tự.' : null;
    }
    return RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(text)
        ? null
        : 'Vui lòng nhập địa chỉ email hợp lệ.';
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.setPassword ? 'Đặt mật khẩu mới' : 'Quên mật khẩu';
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: ListView(
            padding: EdgeInsets.all(AppInsets.of(context).lg),
            children: [
              Form(
                key: _form,
                child: AppPanel(
                  children: [
                    if (!_passwordSaved)
                      TextFormField(
                        controller: _input,
                        enabled: !_loading,
                        obscureText: widget.setPassword,
                        keyboardType:
                            widget.setPassword
                                ? TextInputType.visiblePassword
                                : TextInputType.emailAddress,
                        decoration: InputDecoration(
                          labelText:
                              widget.setPassword ? 'Mật khẩu mới' : 'Email',
                        ),
                        validator: _validateInput,
                      ),
                    if (widget.setPassword && !_passwordSaved)
                      TextFormField(
                        controller: _confirmation,
                        enabled: !_loading,
                        obscureText: true,
                        decoration: const InputDecoration(
                          labelText: 'Nhập lại mật khẩu mới',
                        ),
                        validator:
                            (value) =>
                                value?.trim() == _input.text.trim()
                                    ? null
                                    : 'Hai mật khẩu không khớp.',
                      ),
                    if (_passwordSaved)
                      const Text('Đã đổi mật khẩu. Hãy đăng nhập lại.'),
                    if (_message case final message?) Text(message),
                    AppButton(
                      label:
                          _passwordSaved
                              ? 'Về màn hình đăng nhập'
                              : widget.setPassword
                              ? 'Lưu mật khẩu'
                              : 'Gửi liên kết',
                      loading: _loading,
                      onPressed: _submit,
                    ),
                    if (widget.setPassword && !_passwordSaved)
                      TextButton(
                        onPressed:
                            _loading ? null : () => _submit(signOutOnly: true),
                        child: const Text('Hủy và về đăng nhập'),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
