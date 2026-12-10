import 'package:flutter/material.dart';
import 'package:online_shop/utils/constants/text_strings.dart';
import 'package:online_shop/common/widgets/app/app_button.dart';
import 'package:online_shop/common/widgets/app/app_panel.dart';
import 'package:online_shop/common/widgets/app/app_scene.dart';
import 'package:online_shop/common/widgets/app/app_transitions.dart';
import 'package:online_shop/utils/theme/tokens/app_insets.dart';
import 'package:online_shop/utils/theme/tokens/app_times.dart';
import 'package:online_shop/features/authentication/screens/login/login.dart';
import 'package:online_shop/features/authentication/screens/login/widgets/social_buttons.dart';
import 'package:online_shop/features/authentication/screens/signup/controller/sign_up_controller.dart';
import 'package:online_shop/features/authentication/screens/signup/widgets/terms_and_condition.dart';
import 'package:online_shop/utils/constants/image_strings.dart';
import 'package:country_picker/country_picker.dart';
import 'package:get/get.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:online_shop/features/admin/admin_shell.dart';
import 'package:online_shop/features/authentication/trang_thai_xac_nhan_email.dart';

class SignupScreen extends StatefulWidget {
  const SignupScreen({super.key});

  @override
  State<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends State<SignupScreen> {
  final controller = Get.put(SignUpController());
  final formKey = GlobalKey<FormState>();

  Country selectedCountry = Country(
    phoneCode: '84',
    countryCode: 'VN',
    e164Sc: 0,
    geographic: true,
    level: 1,
    name: 'Việt Nam',
    example: '912345678',
    displayName: 'Việt Nam',
    displayNameNoCountryCode: 'Việt Nam',
    e164Key: '',
  );

  bool isLoading = false;
  bool _obscureText = true;
  bool _obscureTextConfirm = true;

  bool _dongYDieuKhoan = false;

  @override
  void initState() {
    super.initState();
    controller.countryCodeController.text = selectedCountry.phoneCode;
  }

  Future<void> handleSignUp() async {
    if (!formKey.currentState!.validate()) return;
    if (controller.passwordController.text.trim() !=
        controller.confirmPasswordController.text.trim()) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Mật khẩu xác nhận chưa khớp.')));
      return;
    }
    // Báo lý do ngay khi người dùng bấm Đăng ký mà chưa đồng ý điều khoản.
    if (!_dongYDieuKhoan) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Vui lòng đồng ý Điều khoản sử dụng để tiếp tục.'),
        ),
      );
      return;
    }

    try {
      setState(() => isLoading = true);
      final auth = Supabase.instance.client.auth;
      // Xóa phiên cũ trước vì tài khoản cần xác nhận email chưa nhận được phiên mới.
      if (auth.currentSession != null) {
        try {
          await auth.signOut();
        } catch (_) {
          // Token trên máy chủ tự hết hạn sau khi phiên trên máy bị xóa.
        }
      }
      final response = await auth.signUp(
        email: controller.emailController.text.trim(),
        password: controller.passwordController.text.trim(),
        emailRedirectTo: kDeepLinkDangNhap,
        data: {
          'full_name': controller.nameController.text.trim(),
          // Bỏ số 0 đầu khi ghép số điện thoại với +84.
          'phone': '+${selectedCountry.phoneCode}${controller.phoneNumberController.text.trim().replaceFirst(RegExp(r'^0+'), '')}',
        },
      );

      if (!mounted) return;
      // Chỉ vào app khi phiên thuộc tài khoản vừa tạo.
      if (response.session != null &&
          auth.currentUser?.id == response.user?.id) {
        Get.offAll(() => const RoleGate());
      } else if (response.user != null) {
        dangChoXacNhanEmail = true;
        Get.offAll(() => const LoginScreen());
        Get.snackbar('Đăng ký', 'Hãy xác nhận email trước khi đăng nhập.');
      }
    } on AuthException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(TText.authErrorMessage(e.message))));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Vui lòng kiểm tra kết nối mạng và thử lại.')),
      );
    } finally {
      if (mounted) setState(() => isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final insets = AppInsets.of(context);

    return Scaffold(
      appBar: AppBar(),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: ListView(
            padding: EdgeInsets.all(insets.lg),
            children: [
              const AppScene(
                title: 'Tạo tài khoản',
                image: TImages.login_image,
                heroTag: TImages.login_image,
              ),
              SizedBox(height: insets.md),
              AppTransitions.rise(
                context,
                delay: AppTimes.fast,
                Form(
                  key: formKey,
                  child: AppPanel(
                    children: [
                      TextFormField(
                        controller: controller.nameController,
                        textCapitalization: TextCapitalization.words,
                        decoration: const InputDecoration(
                          labelText: 'Họ và tên',
                          prefixIcon: Icon(Icons.person_outline),
                        ),
                        validator: (value) => _required(value, 'Nhập họ và tên'),
                      ),
                      TextFormField(
                        controller: controller.emailController,
                        keyboardType: TextInputType.emailAddress,
                        decoration: const InputDecoration(
                          labelText: 'Email',
                          prefixIcon: Icon(Icons.email_outlined),
                        ),
                        validator: (value) => _required(value, 'Nhập email'),
                      ),
                      Row(
                        spacing: insets.sm,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          OutlinedButton(
                            onPressed: () => showCountryPicker(
                              context: context,
                              showPhoneCode: true,
                              countryListTheme: const CountryListThemeData(
                                inputDecoration: InputDecoration(
                                  labelText: 'Tìm kiếm',
                                  hintText: 'Nhập tên quốc gia hoặc mã vùng',
                                ),
                              ),
                              onSelect: (country) => setState(() {
                                selectedCountry = country;
                                controller.countryCodeController.text = country.phoneCode;
                              }),
                            ),
                            child: Text('+${selectedCountry.phoneCode}'),
                          ),
                          Expanded(
                            child: TextFormField(
                              controller: controller.phoneNumberController,
                              keyboardType: TextInputType.phone,
                              decoration: const InputDecoration(labelText: 'Số điện thoại'),
                              validator: (value) => _required(value, 'Nhập số điện thoại'),
                            ),
                          ),
                        ],
                      ),
                      _passwordField(
                        label: 'Mật khẩu',
                        controller: controller.passwordController,
                        obscure: _obscureText,
                        toggle: () => setState(() => _obscureText = !_obscureText),
                        validator: (value) => (value?.trim().length ?? 0) < 6
                            ? 'Mật khẩu cần ít nhất 6 ký tự'
                            : null,
                      ),
                      _passwordField(
                        label: 'Xác nhận mật khẩu',
                        controller: controller.confirmPasswordController,
                        obscure: _obscureTextConfirm,
                        toggle: () => setState(() => _obscureTextConfirm = !_obscureTextConfirm),
                        validator: (value) => _required(value, 'Nhập lại mật khẩu'),
                      ),
                      TermsAndCondition(
                        dark: dark,
                        value: _dongYDieuKhoan,
                        onChanged: (chon) =>
                            setState(() => _dongYDieuKhoan = chon),
                      ),
                      AppButton(
                        label: 'Đăng ký',
                        onPressed: handleSignUp,
                        loading: isLoading,
                      ),
                      AppButton(
                        label: 'Đăng nhập',
                        variant: AppButtonVariant.secondary,
                        onPressed: isLoading ? null : () => Get.back<void>(),
                      ),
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

  String? _required(String? value, String message) =>
      value == null || value.trim().isEmpty ? message : null;

  Widget _passwordField({
    required String label,
    required TextEditingController controller,
    required bool obscure,
    required VoidCallback toggle,
    required FormFieldValidator<String> validator,
  }) => TextFormField(
    controller: controller,
    obscureText: obscure,
    validator: validator,
    decoration: InputDecoration(
      labelText: label,
      prefixIcon: const Icon(Icons.lock_outline),
      suffixIcon: IconButton(
        tooltip: obscure ? 'Hiện mật khẩu' : 'Ẩn mật khẩu',
        icon: Icon(obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined),
        onPressed: toggle,
      ),
    ),
  );
}
