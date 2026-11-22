import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../app/router/app_router.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/primary_action_button.dart';
import '../../../profile/profile_state.dart';
import '../../data/rider_session_store.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _apiClient = ApiClient();
  bool _isSubmitting = false;
  bool _isRegister = false;
  bool _passwordVisible = false;
  bool _confirmationVisible = false;

  @override
  void dispose() {
    _phoneController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  String? _normalizePhone(String value) {
    var digits = value.replaceAll(RegExp(r'\D'), '');
    if (digits.startsWith('0020')) {
      digits = digits.substring(4);
    } else if (digits.startsWith('20') && digits.length == 12) {
      digits = digits.substring(2);
    }
    if (RegExp(r'^1[0125]\d{8}$').hasMatch(digits)) {
      digits = '0$digits';
    }
    return RegExp(r'^01[0125]\d{8}$').hasMatch(digits) ? digits : null;
  }

  Future<void> _submit() async {
    if (_isSubmitting || !(_formKey.currentState?.validate() ?? false)) return;
    final phone = _normalizePhone(_phoneController.text);
    if (phone == null) return;
    FocusScope.of(context).unfocus();
    setState(() => _isSubmitting = true);
    try {
      final result = await _apiClient.post(
        _isRegister ? '/rider/register' : '/rider/login',
        body: {'phone': phone, 'password': _passwordController.text},
      );
      final token = result['token'];
      final user = result['user'];
      if (token is! String || token.trim().isEmpty || user is! Map) {
        throw ApiException('استجابة الخادم غير مكتملة.');
      }
      final userData = Map<String, dynamic>.from(user);
      await RiderSessionStore.save(token: token, user: userData);
      ProfileState.instance.updateFromApi(userData);
      if (!mounted) return;
      Navigator.of(
        context,
      ).pushNamedAndRemoveUntil(AppRouter.initialLocation, (route) => false);
    } on ApiException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.message)));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('حدث خطأ أثناء الاتصال. حاول مرة أخرى.')),
      );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  void _toggleMode() {
    if (_isSubmitting) return;
    setState(() {
      _isRegister = !_isRegister;
      _passwordController.clear();
      _confirmPasswordController.clear();
      _passwordVisible = false;
      _confirmationVisible = false;
    });
    _formKey.currentState?.reset();
  }

  InputDecoration _inputDecoration(String hint, {Widget? suffix}) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: Color(0xFF5A5A5A)),
      filled: true,
      fillColor: const Color(0xFFE0E4FF),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
      suffixIcon: suffix,
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: const BorderSide(color: AppTheme.primary),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: const BorderSide(color: AppTheme.primary, width: 1.6),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: const BorderSide(color: Colors.red),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: const BorderSide(color: Colors.red, width: 1.6),
      ),
    );
  }

  Widget _label(String value) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Text(
      value,
      textAlign: TextAlign.right,
      style: const TextStyle(
        color: AppTheme.primary,
        fontWeight: FontWeight.w700,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          centerTitle: true,
          title: Text(
            _isRegister ? 'إنشاء حساب' : 'تسجيل الدخول',
            style: const TextStyle(
              color: AppTheme.primary,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(22, 16, 22, 24),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: Alignment.centerRight,
                    child: Container(
                      width: 74,
                      height: 74,
                      decoration: BoxDecoration(
                        color: AppTheme.primary,
                        borderRadius: BorderRadius.circular(22),
                        boxShadow: [
                          BoxShadow(
                            color: AppTheme.primary.withValues(alpha: 0.18),
                            blurRadius: 24,
                            spreadRadius: 2,
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.directions_car_filled_rounded,
                        color: Colors.white,
                        size: 34,
                      ),
                    ),
                  ),
                  const SizedBox(height: 30),
                  Text(
                    _isRegister ? 'انضم إلى مواصلة' : 'مرحبًا بك في مواصلة',
                    textAlign: TextAlign.right,
                    style: textTheme.headlineMedium?.copyWith(
                      color: AppTheme.primary,
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    _isRegister
                        ? 'أنشئ حسابك باستخدام رقم الهاتف وكلمة المرور'
                        : 'أدخل رقم الهاتف وكلمة المرور لتسجيل الدخول',
                    textAlign: TextAlign.right,
                    style: textTheme.bodyMedium?.copyWith(
                      color: AppTheme.mutedText,
                    ),
                  ),
                  const SizedBox(height: 28),
                  _label('رقم الهاتف'),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 80,
                        child: TextFormField(
                          initialValue: '+20',
                          readOnly: true,
                          textDirection: TextDirection.ltr,
                          textAlign: TextAlign.center,
                          decoration: _inputDecoration('+20'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextFormField(
                          controller: _phoneController,
                          keyboardType: TextInputType.phone,
                          textDirection: TextDirection.ltr,
                          textAlign: TextAlign.left,
                          inputFormatters: [
                            FilteringTextInputFormatter.allow(
                              RegExp(r'[0-9+]'),
                            ),
                            LengthLimitingTextInputFormatter(15),
                          ],
                          decoration: _inputDecoration('01XXXXXXXXX'),
                          validator: (value) =>
                              _normalizePhone(value ?? '') == null
                              ? 'أدخل رقم هاتف مصري صحيح'
                              : null,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  _label('كلمة المرور'),
                  TextFormField(
                    controller: _passwordController,
                    obscureText: !_passwordVisible,
                    enableSuggestions: false,
                    autocorrect: false,
                    textDirection: TextDirection.ltr,
                    textAlign: TextAlign.left,
                    decoration: _inputDecoration(
                      'كلمة المرور',
                      suffix: IconButton(
                        onPressed: () => setState(
                          () => _passwordVisible = !_passwordVisible,
                        ),
                        icon: Icon(
                          _passwordVisible
                              ? Icons.visibility_off
                              : Icons.visibility,
                          color: AppTheme.primary,
                        ),
                      ),
                    ),
                    validator: (value) {
                      if (value == null || value.isEmpty)
                        return 'أدخل كلمة المرور';
                      if (_isRegister &&
                          (value.length < 8 || value.length > 128)) {
                        return 'كلمة المرور يجب أن تكون من 8 إلى 128 حرفًا';
                      }
                      return null;
                    },
                    onFieldSubmitted: (_) {
                      if (!_isRegister) _submit();
                    },
                  ),
                  if (_isRegister) ...[
                    const SizedBox(height: 20),
                    _label('تأكيد كلمة المرور'),
                    TextFormField(
                      controller: _confirmPasswordController,
                      obscureText: !_confirmationVisible,
                      enableSuggestions: false,
                      autocorrect: false,
                      textDirection: TextDirection.ltr,
                      textAlign: TextAlign.left,
                      decoration: _inputDecoration(
                        'أعد كتابة كلمة المرور',
                        suffix: IconButton(
                          onPressed: () => setState(
                            () => _confirmationVisible = !_confirmationVisible,
                          ),
                          icon: Icon(
                            _confirmationVisible
                                ? Icons.visibility_off
                                : Icons.visibility,
                            color: AppTheme.primary,
                          ),
                        ),
                      ),
                      validator: (value) {
                        if (value == null || value.isEmpty)
                          return 'أكّد كلمة المرور';
                        if (value != _passwordController.text) {
                          return 'كلمتا المرور غير متطابقتين';
                        }
                        return null;
                      },
                      onFieldSubmitted: (_) => _submit(),
                    ),
                  ],
                  const SizedBox(height: 24),
                  Text(
                    'باستمرارك فإنك توافق على شروط الخدمة وسياسة الخصوصية الخاصة بمواصلة',
                    textAlign: TextAlign.right,
                    style: textTheme.bodySmall?.copyWith(
                      color: AppTheme.mutedText,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 32),
                  PrimaryActionButton(
                    label: _isSubmitting
                        ? 'جارٍ التحميل...'
                        : (_isRegister ? 'إنشاء حساب' : 'تسجيل الدخول'),
                    icon: Icons.arrow_back_ios,
                    expanded: true,
                    onPressed: _isSubmitting ? () {} : _submit,
                  ),
                  const SizedBox(height: 16),
                  TextButton(
                    onPressed: _isSubmitting ? null : _toggleMode,
                    child: Text(
                      _isRegister
                          ? 'لديك حساب بالفعل؟ تسجيل الدخول'
                          : 'ليس لديك حساب؟ إنشاء حساب جديد',
                      style: const TextStyle(color: AppTheme.primary),
                    ),
                  ),
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
