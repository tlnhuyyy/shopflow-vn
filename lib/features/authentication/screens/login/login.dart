import 'package:flutter/material.dart';
import 'package:online_shop/utils/constants/text_strings.dart';
import 'package:online_shop/common/widgets/app/app_button.dart';
import 'package:online_shop/common/widgets/app/app_panel.dart';
import 'package:online_shop/common/widgets/app/app_scene.dart';
import 'package:online_shop/common/widgets/app/app_transitions.dart';
import 'package:online_shop/utils/theme/tokens/app_insets.dart';
import 'package:online_shop/utils/theme/tokens/app_times.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:online_shop/features/authentication/screens/login/password_recovery.dart';
import 'package:online_shop/features/authentication/screens/signup/signup.dart';
import 'package:online_shop/utils/constants/image_strings.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:online_shop/features/admin/admin_shell.dart';
import 'package:online_shop/features/authentication/trang_thai_xac_nhan_email.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final emailController = TextEditingController();
  final passwordController = TextEditingController();
  final SupabaseClient supabase = Supabase.instance.client;

  bool _loading = false;
  bool _obscureText = true;

  Future<void> _signIn(BuildContext context) async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _loading = true);
    // Giữ lại cờ chờ xác nhận để khôi phục nếu đăng nhập thất bại.
    final dangChoTruoc = dangChoXacNhanEmail;

    try {
      // Xóa cờ trước khi gọi API vì `signedIn` có thể đến trước khi `await` kết thúc.
      dangChoXacNhanEmail = false;
      final result = await supabase.auth.signInWithPassword(
        email: emailController.text.trim(),
        // Bỏ khoảng trắng đầu cuối mật khẩu giống lúc đăng ký.
        password: passwordController.text.trim(),
      );

      if (result.user != null) {
        Get.snackbar('Đăng nhập thành công', 'Đã đăng nhập bằng ${result.user!.email}');
        final storage = GetStorage();
        storage.write('UID', supabase.auth.currentUser!.id.toString());
        Get.offAll(() => const RoleGate());
      }
    } on AuthException catch (e) {
      dangChoXacNhanEmail = dangChoTruoc;
      if (!mounted) return;
      ScaffoldMessenger.of(this.context)
          .showSnackBar(SnackBar(content: Text(TText.authErrorMessage(e.message))));
    } catch (_) {
      dangChoXacNhanEmail = dangChoTruoc;
      if (!mounted) return;
      ScaffoldMessenger.of(this.context).showSnackBar(
        const SnackBar(content: Text('Vui lòng kiểm tra kết nối mạng và thử lại.')),
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    emailController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final insets = AppInsets.of(context);

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: ListView(
              padding: EdgeInsets.all(insets.lg),
              children: [
                const AppScene(
                  title: 'Đăng nhập',
                  image: TImages.login_image,
                  heroTag: TImages.login_image,
                ),
                SizedBox(height: insets.md),
                AppTransitions.rise(
                  context,
                  delay: AppTimes.fast,
                  Form(
                    key: _formKey,
                    child: AppPanel(
                      children: [
                        TextFormField(
                          controller: emailController,
                          keyboardType: TextInputType.emailAddress,
                          autofillHints: const [AutofillHints.email],
                          decoration: const InputDecoration(
                            labelText: 'Email',
                            prefixIcon: Icon(Icons.email_outlined),
                          ),
                          validator: (value) => value == null || value.trim().isEmpty
                              ? 'Nhập email'
                              : null,
                        ),
                        TextFormField(
                          controller: passwordController,
                          obscureText: _obscureText,
                          autofillHints: const [AutofillHints.password],
                          decoration: InputDecoration(
                            labelText: 'Mật khẩu',
                            prefixIcon: const Icon(Icons.lock_outline),
                            suffixIcon: IconButton(
                              tooltip: _obscureText ? 'Hiện mật khẩu' : 'Ẩn mật khẩu',
                              icon: Icon(_obscureText
                                  ? Icons.visibility_off_outlined
                                  : Icons.visibility_outlined),
                              onPressed: () => setState(
                                () => _obscureText = !_obscureText,
                              ),
                            ),
                          ),
                          validator: (value) => value == null || value.trim().isEmpty
                              ? 'Nhập mật khẩu'
                              : null,
                        ),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed: _loading
                                ? null
                                : () => Get.to(() => PasswordRecoveryScreen(
                                      initialEmail: emailController.text.trim(),
                                    )),
                            child: const Text('Quên mật khẩu?'),
                          ),
                        ),
                        AppButton(
                          label: 'Đăng nhập',
                          loading: _loading,
                          onPressed: () => _signIn(context),
                        ),
                        AppButton(
                          label: 'Tạo tài khoản',
                          variant: AppButtonVariant.secondary,
                          onPressed: _loading ? null : () => Get.to(() => const SignupScreen()),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
