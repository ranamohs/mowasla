import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../app/router/app_router.dart';
import '../../../../core/network/api_client.dart';
import '../../../profile/profile_state.dart';
import '../../data/rider_session_store.dart';

class OtpVerificationPage extends StatefulWidget {
  const OtpVerificationPage({
    super.key,
    required this.phoneNumber,
    required this.countryCode,
    required this.verificationId,
    this.resendToken,
  });

  final String phoneNumber;
  final String countryCode;
  final String verificationId;
  final int? resendToken;

  @override
  State<OtpVerificationPage> createState() => _OtpVerificationPageState();
}

class _OtpVerificationPageState extends State<OtpVerificationPage> {
  static const int _otpLength = 6;
  static const int _initialSeconds = 60;

  final ApiClient _apiClient = ApiClient();
  late final List<TextEditingController> _controllers;
  late final List<FocusNode> _focusNodes;
  Timer? _timer;
  int _secondsRemaining = _initialSeconds;
  bool _isSubmitting = false;
  bool _isResending = false;
  late String _verificationId;
  int? _resendToken;

  bool get _canResend => _secondsRemaining == 0;

  String get _localPhone {
    var phone = widget.phoneNumber.replaceAll(RegExp(r'\D'), '');
    if (phone.startsWith('20') && phone.length == 12) {
      phone = phone.substring(2);
    }
    if (phone.startsWith('0')) {
      phone = phone.substring(1);
    }
    return '0$phone';
  }

  String get _internationalPhone {
    return '+20${_localPhone.substring(1)}';
  }

  @override
  void initState() {
    super.initState();
    _verificationId = widget.verificationId;
    _resendToken = widget.resendToken;
    _controllers = List.generate(_otpLength, (_) => TextEditingController());
    _focusNodes = List.generate(_otpLength, (_) => FocusNode());
    _startTimer();
  }

  @override
  void dispose() {
    _timer?.cancel();
    for (final controller in _controllers) {
      controller.dispose();
    }
    for (final focusNode in _focusNodes) {
      focusNode.dispose();
    }
    super.dispose();
  }

  void _startTimer() {
    _timer?.cancel();
    _secondsRemaining = _initialSeconds;
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_secondsRemaining <= 1) {
        timer.cancel();
        setState(() => _secondsRemaining = 0);
      } else {
        setState(() => _secondsRemaining--);
      }
    });
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  void _handleOtpChanged(String value, int index) {
    if (value.isEmpty) {
      if (index > 0) {
        _focusNodes[index - 1].requestFocus();
      }
      return;
    }
    if (index < _otpLength - 1) {
      _focusNodes[index + 1].requestFocus();
    } else {
      _focusNodes[index].unfocus();
    }
  }

  Future<void> _resendCode() async {
    if (!_canResend || _isResending || _isSubmitting) return;
    setState(() => _isResending = true);
    try {
      await FirebaseAuth.instance.verifyPhoneNumber(
        phoneNumber: _internationalPhone,
        timeout: const Duration(seconds: 60),
        forceResendingToken: _resendToken,
        verificationCompleted: (credential) {},
        verificationFailed: (error) {
          if (!mounted) return;
          setState(() => _isResending = false);
          _showMessage(error.message ?? 'تعذر إعادة إرسال الرمز');
        },
        codeSent: (verificationId, resendToken) {
          if (!mounted) return;
          setState(() {
            _verificationId = verificationId;
            _resendToken = resendToken;
            _isResending = false;
          });
          for (final controller in _controllers) {
            controller.clear();
          }
          _focusNodes.first.requestFocus();
          _startTimer();
          _showMessage('تمت إعادة إرسال رمز التحقق');
        },
        codeAutoRetrievalTimeout: (verificationId) {
          _verificationId = verificationId;
          if (mounted) setState(() => _isResending = false);
        },
      );
    } on FirebaseAuthException catch (error) {
      if (!mounted) return;
      setState(() => _isResending = false);
      _showMessage(error.message ?? 'تعذر إعادة إرسال الرمز');
    } catch (error) {
      if (!mounted) return;
      setState(() => _isResending = false);
      _showMessage('تعذر إعادة إرسال الرمز: $error');
    }
  }

  Future<void> _confirm() async {
    if (_isSubmitting) return;
    final otp = _controllers.map((controller) => controller.text).join();
    if (!RegExp(r'^\d{6}$').hasMatch(otp)) {
      _showMessage('أدخل رمز التحقق كاملًا');
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      final credential = PhoneAuthProvider.credential(
        verificationId: _verificationId,
        smsCode: otp,
      );
      final result = await FirebaseAuth.instance.signInWithCredential(credential);
      final idToken = await result.user?.getIdToken();
      if (idToken == null || idToken.isEmpty) {
        throw StateError('لم يتم الحصول على رمز Firebase');
      }

      final response = await _apiClient.post(
        '/rider/verify',
        body: {
          'phone': _localPhone,
          'firebase_id_token': idToken,
        },
      );

      final rawToken = response['token'];
      final rawUser = response['user'];
      if (rawToken is! String || rawToken.isEmpty || rawUser is! Map) {
        throw StateError('استجابة تسجيل الدخول من الخادم غير مكتملة');
      }
      final user = Map<String, dynamic>.from(rawUser);
      await RiderSessionStore.save(token: rawToken, user: user);
      ProfileState.instance.updateFromApi(user);

      if (!mounted) return;
      Navigator.pushReplacementNamed(context, AppRouter.initialLocation);
    } on FirebaseAuthException catch (error) {
      _showMessage(error.message ?? 'رمز التحقق غير صحيح');
    } on ApiException catch (error) {
      _showMessage(error.message);
    } catch (error) {
      _showMessage('تعذر إكمال تسجيل الدخول: $error');
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  String get _formattedTime {
    final minutes = (_secondsRemaining ~/ 60).toString().padLeft(2, '0');
    final seconds = (_secondsRemaining % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final screenHeight = MediaQuery.sizeOf(context).height;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final topSafeArea = MediaQuery.paddingOf(context).top;
    final bottomSafeArea = MediaQuery.paddingOf(context).bottom;
    final availableHeight = screenHeight - topSafeArea - bottomSafeArea - bottomInset;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        resizeToAvoidBottomInset: true,
        body: Container(
          width: double.infinity,
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0xFF111111),
                Color(0xFF050505),
                Color(0xFF000000),
              ],
            ),
          ),
          child: SafeArea(
            child: SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(24, 18, 24, 18),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: (availableHeight - 36).clamp(0.0, double.infinity),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        IconButton(
                          onPressed: () => Navigator.of(context).maybePop(),
                          style: IconButton.styleFrom(
                            backgroundColor: const Color(0xFF191919).withValues(alpha: 0.9),
                          ),
                          icon: const Icon(Icons.arrow_forward_rounded),
                        ),
                        Expanded(
                          child: Text(
                            'التحقق من الرمز',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        const SizedBox(width: 48),
                      ],
                    ),
                    const SizedBox(height: 28),
                    const Icon(
                      Icons.phonelink_lock_rounded,
                      size: 72,
                      color: Color(0xFF0829FA),
                    ),
                    const SizedBox(height: 24),
                    Text(
                      'أدخل رمز التحقق',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.displaySmall?.copyWith(
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'أدخل رمز التحقق للرقم\n$_internationalPhone',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: const Color(0xFF979797),
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 24),
                    Row(
                      children: List.generate(_otpLength, (index) {
                        return Expanded(
                          child: Padding(
                            padding: EdgeInsets.only(
                              left: index == _otpLength - 1 ? 0 : 6,
                            ),
                            child: SizedBox(
                              height: 64,
                              child: TextField(
                                controller: _controllers[index],
                                focusNode: _focusNodes[index],
                                autofocus: index == 0,
                                textAlign: TextAlign.center,
                                textDirection: TextDirection.ltr,
                                keyboardType: TextInputType.number,
                                textInputAction: index == _otpLength - 1
                                    ? TextInputAction.done
                                    : TextInputAction.next,
                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly,
                                  LengthLimitingTextInputFormatter(1),
                                ],
                                decoration: InputDecoration(
                                  counterText: '',
                                  filled: true,
                                  fillColor: const Color(0xFF191919),
                                  contentPadding: EdgeInsets.zero,
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(18),
                                    borderSide: const BorderSide(
                                      color: Color(0xFF2A2A2A),
                                    ),
                                  ),
                                ),
                                onChanged: (value) => _handleOtpChanged(value, index),
                              ),
                            ),
                          ),
                        );
                      }),
                    ),
                    const SizedBox(height: 28),
                    Text(
                      _canResend
                          ? 'يمكنك الآن إعادة إرسال الرمز'
                          : 'يمكنك إعادة الإرسال بعد $_formattedTime',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: const Color(0xFF979797),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextButton(
                      onPressed: _canResend && !_isResending && !_isSubmitting
                          ? _resendCode
                          : null,
                      child: Text(
                        _isResending ? 'جارٍ إعادة الإرسال...' : 'إعادة إرسال الرمز',
                      ),
                    ),
                    const SizedBox(height: 40),
                    SizedBox(
                      height: 58,
                      child: ElevatedButton.icon(
                        onPressed: _isSubmitting ? null : _confirm,
                        icon: _isSubmitting
                            ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                            : const Icon(Icons.verified_rounded),
                        label: Text(_isSubmitting ? 'جارٍ التحقق...' : 'تأكيد الرمز'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF0829FA),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
