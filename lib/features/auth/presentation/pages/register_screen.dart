import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:paw_sos/core/utils/security_helpers.dart';
import 'package:paw_sos/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:paw_sos/features/auth/presentation/bloc/auth_event.dart';
import 'package:paw_sos/features/auth/presentation/bloc/auth_state.dart';
import 'package:paw_sos/features/profile/presentation/pages/trust_policy_screen.dart';
import 'package:paw_sos/screen/start/main_tab_screen.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _phoneCtrl = TextEditingController();
  final TextEditingController _passCtrl = TextEditingController();
  final TextEditingController _confirmPassCtrl = TextEditingController();

  bool _isPasswordVisible = false;
  bool _isConfirmVisible = false;
  bool _isTermsChecked = false;
  bool _isFormValid = false;
  String? _phoneError;
  String? _confirmError;
  late final TapGestureRecognizer _termsRecognizer;
  late final TapGestureRecognizer _privacyRecognizer;

  @override
  void initState() {
    super.initState();
    _termsRecognizer = TapGestureRecognizer()..onTap = _openTrustPolicy;
    _privacyRecognizer = TapGestureRecognizer()..onTap = _openTrustPolicy;
    _nameCtrl.addListener(_validateForm);
    _phoneCtrl.addListener(_validateForm);
    _passCtrl.addListener(_validateForm);
    _confirmPassCtrl.addListener(_validateForm);
  }

  @override
  void dispose() {
    _termsRecognizer.dispose();
    _privacyRecognizer.dispose();
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _passCtrl.dispose();
    _confirmPassCtrl.dispose();
    super.dispose();
  }

  void _openTrustPolicy() {
    FocusScope.of(context).unfocus();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const TrustPolicyScreen(isGuestPreview: true),
      ),
    );
  }

  void _validateForm() {
    final name = _nameCtrl.text.trim();
    final rawPhone = _phoneCtrl.text.trim();
    final pass = _passCtrl.text;
    final confirm = _confirmPassCtrl.text;

    final isNameValid = name.length >= 2;
    final isPhoneValid = PhoneNormalizer.isValidVietnamPhone(rawPhone);
    final isPassValid = pass.length >= 6;
    final isConfirmValid = confirm.isNotEmpty && confirm == pass;

    setState(() {
      _phoneError = rawPhone.isNotEmpty && !isPhoneValid
          ? 'Số điện thoại không hợp lệ (VD: 0987 654 321 hoặc 987654321)'
          : null;
      _confirmError = confirm.isNotEmpty && confirm != pass
          ? 'Mật khẩu xác nhận không khớp'
          : null;
      _isFormValid = isNameValid && isPhoneValid && isPassValid && isConfirmValid && _isTermsChecked;
    });
  }

  void _handleSubmit() {
    if (!_isFormValid) return;

    FocusScope.of(context).unfocus();

    final formattedPhone = PhoneNormalizer.normalizeVietnamPhone(_phoneCtrl.text);

    context.read<AuthBloc>().add(
      AuthRegisterSubmitted(
        fullName: _nameCtrl.text.trim(),
        phone: formattedPhone,
        password: _passCtrl.text,
      ),
    );
  }

  InputDecoration _buildInputDecoration({
    required String hint,
    required Widget prefix,
    String? errorText,
  }) {
    final theme = Theme.of(context);
    return InputDecoration(
      hintText: hint,
      errorText: errorText,
      hintStyle: TextStyle(color: theme.colorScheme.onSurfaceVariant, fontSize: 14, fontWeight: FontWeight.w500),
      prefixIcon: prefix,
      filled: true,
      fillColor: theme.cardColor,
      contentPadding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: theme.dividerColor.withValues(alpha: 0.3)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: theme.dividerColor.withValues(alpha: 0.3)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: Colors.red.shade500, width: 1.5),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: BlocConsumer<AuthBloc, AuthState>(
        listener: (context, state) {
          if (state is AuthSuccess) {
            if (ModalRoute.of(context)?.isCurrent == true) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text("Tạo tài khoản thành công! Hãy xác thực KYC trong Hồ sơ để trở thành Hiệp sĩ."),
                  backgroundColor: Colors.green,
                ),
              );
              Navigator.pushAndRemoveUntil(
                context,
                MaterialPageRoute(builder: (_) => const MainTabScreen()),
                (route) => false,
              );
            }
          } else if (state is AuthFailure) {
            if (ModalRoute.of(context)?.isCurrent == true) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(state.message),
                  backgroundColor: Colors.red.shade600,
                ),
              );
            }
          }
        },
        builder: (context, state) {
          final isLoading = state is AuthLoading;

          return Stack(
            children: [
              Column(
                children: [
                  Container(
                    height: 190,
                    width: double.infinity,
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Colors.red.shade500, Colors.orange.shade400],
                      ),
                      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(40)),
                    ),
                    child: Stack(
                      children: [
                        Positioned(
                          top: -20,
                          right: -10,
                          child: Transform.rotate(
                            angle: 0.2,
                            child: Icon(Icons.pets, size: 100, color: Colors.white.withValues(alpha: 0.1)),
                          ),
                        ),
                        Positioned(
                          top: 40,
                          left: -20,
                          child: Transform.rotate(
                            angle: -0.2,
                            child: Icon(Icons.pets, size: 80, color: Colors.white.withValues(alpha: 0.1)),
                          ),
                        ),
                        Positioned(
                          top: 20,
                          left: -10,
                          child: IconButton(
                            icon: const Icon(Icons.arrow_back, color: Colors.white),
                            onPressed: () => Navigator.pop(context),
                          ),
                        ),
                        const Positioned(
                          bottom: 0,
                          left: 0,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Paws SOS',
                                style: TextStyle(
                                  fontSize: 32,
                                  fontWeight: FontWeight.w900,
                                  color: Colors.white,
                                  letterSpacing: -0.5,
                                ),
                              ),
                              Text(
                                'Trở thành anh hùng cứu hộ ngay hôm nay!',
                                style: TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w500),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: RefreshIndicator(
                      onRefresh: () async {
                        FocusScope.of(context).unfocus();
                        setState(() {
                          _phoneError = null;
                          _confirmError = null;
                        });
                        await Future.delayed(const Duration(milliseconds: 250));
                      },
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(24),
                        physics: const AlwaysScrollableScrollPhysics(),
                        child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Đăng ký tài khoản',
                            style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 20),
                          const Text('HỌ VÀ TÊN', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.grey, letterSpacing: 0.5)),
                          const SizedBox(height: 6),
                          TextField(
                            controller: _nameCtrl,
                            keyboardType: TextInputType.name,
                            textInputAction: TextInputAction.next,
                            decoration: _buildInputDecoration(
                              hint: 'Nguyễn Văn A',
                              prefix: const Icon(Icons.person, color: Colors.grey, size: 20),
                            ),
                          ),
                          const SizedBox(height: 16),
                          const Text('SỐ ĐIỆN THOẠI', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.grey, letterSpacing: 0.5)),
                          const SizedBox(height: 6),
                          TextField(
                            controller: _phoneCtrl,
                            keyboardType: TextInputType.phone,
                            textInputAction: TextInputAction.next,
                            maxLength: 15,
                            decoration: _buildInputDecoration(
                              hint: '0987 654 321 hoặc 987 654 321',
                              errorText: _phoneError,
                              prefix: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12),
                                margin: const EdgeInsets.only(right: 8),
                                decoration: BoxDecoration(border: Border(right: BorderSide(color: theme.dividerColor))),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [Text('+84', style: TextStyle(fontWeight: FontWeight.bold, color: theme.colorScheme.onSurfaceVariant))],
                                ),
                              ),
                            ).copyWith(counterText: ''),
                          ),
                          Padding(
                            padding: const EdgeInsets.only(left: 4, top: 4),
                            child: Row(
                              children: [
                                Icon(Icons.shield, color: Colors.green.shade500, size: 12),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    'Hệ thống tự chuẩn hóa SĐT về dạng +84 (bỏ khoảng trắng/số 0 đầu)',
                                    style: TextStyle(fontSize: 10, color: Colors.grey.shade600),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                          const Text('MẬT KHẨU', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.grey, letterSpacing: 0.5)),
                          const SizedBox(height: 6),
                          TextField(
                            controller: _passCtrl,
                            obscureText: !_isPasswordVisible,
                            textInputAction: TextInputAction.next,
                            decoration: _buildInputDecoration(
                              hint: 'Tối thiểu 6 ký tự',
                              prefix: const Icon(Icons.lock, color: Colors.grey, size: 20),
                            ).copyWith(
                              suffixIcon: IconButton(
                                icon: Icon(
                                  _isPasswordVisible ? Icons.visibility : Icons.visibility_off,
                                  color: _isPasswordVisible ? Colors.red.shade500 : Colors.grey,
                                  size: 20,
                                ),
                                onPressed: () => setState(() => _isPasswordVisible = !_isPasswordVisible),
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          const Text('XÁC NHẬN MẬT KHẨU', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.grey, letterSpacing: 0.5)),
                          const SizedBox(height: 6),
                          TextField(
                            controller: _confirmPassCtrl,
                            obscureText: !_isConfirmVisible,
                            textInputAction: TextInputAction.done,
                            onSubmitted: (_) => _handleSubmit(),
                            decoration: _buildInputDecoration(
                              hint: 'Nhập lại mật khẩu',
                              errorText: _confirmError,
                              prefix: const Icon(Icons.lock_reset, color: Colors.grey, size: 20),
                            ).copyWith(
                              suffixIcon: IconButton(
                                icon: Icon(
                                  _isConfirmVisible ? Icons.visibility : Icons.visibility_off,
                                  color: _isConfirmVisible ? Colors.red.shade500 : Colors.grey,
                                  size: 20,
                                ),
                                onPressed: () => setState(() => _isConfirmVisible = !_isConfirmVisible),
                              ),
                            ),
                          ),
                          const SizedBox(height: 18),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(
                                width: 24,
                                height: 24,
                                child: Checkbox(
                                  value: _isTermsChecked,
                                  activeColor: Colors.red.shade500,
                                  onChanged: (val) {
                                    setState(() {
                                      _isTermsChecked = val ?? false;
                                      _validateForm();
                                    });
                                  },
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text.rich(
                                  TextSpan(
                                    style: const TextStyle(fontSize: 12, color: Colors.grey, height: 1.5),
                                    children: [
                                      const TextSpan(text: 'Tôi đồng ý với '),
                                      TextSpan(
                                        text: 'Điều khoản Dịch vụ',
                                        recognizer: _termsRecognizer,
                                        style: TextStyle(
                                          color: Colors.red.shade500,
                                          fontWeight: FontWeight.bold,
                                          decoration: TextDecoration.underline,
                                          decorationColor: Colors.red.shade500,
                                        ),
                                      ),
                                      const TextSpan(text: ' và '),
                                      TextSpan(
                                        text: 'Chính sách Bảo mật & Chế tài',
                                        recognizer: _privacyRecognizer,
                                        style: TextStyle(
                                          color: Colors.red.shade500,
                                          fontWeight: FontWeight.bold,
                                          decoration: TextDecoration.underline,
                                          decorationColor: Colors.red.shade500,
                                        ),
                                      ),
                                      const TextSpan(
                                        text: ' của Paws SOS. Hệ thống nghiêm cấm mọi hành vi tạo báo cáo giả mạo.',
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 24),
                          SizedBox(
                            width: double.infinity,
                            height: 54,
                            child: ElevatedButton(
                              onPressed: _isFormValid ? _handleSubmit : null,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.red.shade500,
                                disabledBackgroundColor: theme.brightness == Brightness.dark
                                    ? Colors.white12
                                    : Colors.grey.shade300,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                elevation: _isFormValid ? 4 : 0,
                              ),
                              child: const Text('Tạo tài khoản', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white)),
                            ),
                          ),
                          const SizedBox(height: 20),
                          Center(
                            child: GestureDetector(
                              onTap: () => Navigator.pop(context),
                              child: RichText(
                                text: TextSpan(
                                  style: const TextStyle(fontSize: 14, color: Colors.grey),
                                  children: [
                                    const TextSpan(text: 'Đã có tài khoản? '),
                                    TextSpan(text: 'Đăng nhập ngay', style: TextStyle(color: Colors.red.shade500, fontWeight: FontWeight.bold)),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    ),
                  ),
                ],
              ),
              if (isLoading)
                Positioned.fill(
                  child: Container(
                    color: theme.scaffoldBackgroundColor.withValues(alpha: 0.92),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        CircularProgressIndicator(color: Colors.red.shade500, strokeWidth: 4),
                        const SizedBox(height: 20),
                        const Text('Đang tạo tài khoản...', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 4),
                        const Text('Vui lòng đợi trong giây lát', style: TextStyle(fontSize: 14, color: Colors.grey)),
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
