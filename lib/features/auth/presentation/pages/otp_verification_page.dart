import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../app/router/app_router.dart';
import '../../../../core/network/api_client.dart';
import '../../../profile/profile_state.dart';
import '../../data/rider_session_store.dart';

class OtpVerificationPage extends StatefulWidget {
  const OtpVerificationPage({
    super.key,
    required this.phoneNumber,
    required this.countryCode,
  });

  final String phoneNumber;
  final String countryCode;

  @override
  State<OtpVerificationPage> createState() => _OtpVerificationPageState();
}

class _OtpVerificationPageState extends State<OtpVerificationPage> {
  static const int _otpLength = 4;
  static const int _initialSeconds = 60;

  final ApiClient _apiClient = ApiClient();
  late final List<TextEditingController> _controllers;
  late final List<FocusNode> _focusNodes;
  Timer? _timer;
  int _secondsRemaining = _initialSeconds;
  bool _isSubmitting = false;

  bool get _canResend => _secondsRemaining == 0;

  @override
  void initState() {
    super.initState();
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
    setState(() => _secondsRemaining = _initialSeconds);
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_secondsRemaining == 0) {
        timer.cancel();
        return;
      }
      if (mounted) {
        setState(() => _secondsRemaining--);
      }
    });
  }

  void _handleOtpChanged(String value, int index) {
    if (value.isEmpty) {
      if (index > 0) {
        _focusNodes[index - 1].requestFocus();
      }
      return;
    }

    _controllers[index].text = value.characters.last;
    _controllers[index].selection = TextSelection.fromPosition(
      TextPosition(offset: _controllers[index].text.length),
    );

    if (index < _otpLength - 1) {
      _focusNodes[index + 1].requestFocus();
    } else {
      _focusNodes[index].unfocus();
    }
  }

  Future<void> _resendCode() async {
    if (!_canResend) {
      return;
    }

    try {
      await _apiClient.post('/rider/login', body: {'phone': widget.phoneNumber});
      for (final controller in _controllers) {
        controller.clear();
      }
      _focusNodes.first.requestFocus();
      _startTimer();
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تمت إعادة إرسال الرمز على واتساب')),
      );
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message)),
      );
    }
  }

  Future<void> _confirm() async {
    final otp = _controllers.map((controller) => controller.text).join();
    if (otp.length != _otpLength) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('أدخل رمز التحقق كاملًا')),
      );
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      final response = await _apiClient.post(
        '/rider/verify',
        body: {
          'phone': widget.phoneNumber,
          'otp': otp,
        },
      );

      final token = response['token'] as String;
      final user = Map<String, dynamic>.from(
        response['user'] as Map<String, dynamic>,
      );
      await RiderSessionStore.save(token: token, user: user);
      ProfileState.instance.updateFromApi(user);

      if (!mounted) {
        return;
      }

      Navigator.pushReplacementNamed(context, AppRouter.riderHome);
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message)),
      );
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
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
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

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
              padding: EdgeInsets.fromLTRB(24, 18, 24, 18 + bottomInset),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: MediaQuery.of(context).size.height - 60,
                ),
                child: IntrinsicHeight(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          IconButton(
                            onPressed: () => Navigator.of(context).maybePop(),
                            style: IconButton.styleFrom(
                              backgroundColor:
                                  const Color(0xFF191919).withValues(alpha: 0.9),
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
                        'تم إرسال رمز التحقق على واتساب للرقم\n${widget.countryCode} ${widget.phoneNumber}',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: const Color(0xFF979797),
                          height: 1.5,
                        ),
                      ),
                      const SizedBox(height: 24),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: List.generate(_otpLength, (index) {
                          return SizedBox(
                            width: 70,
                            height: 76,
                            child: TextField(
                              controller: _controllers[index],
                              focusNode: _focusNodes[index],
                              autofocus: index == 0,
                              textAlign: TextAlign.center,
                              keyboardType: TextInputType.number,
                              maxLength: 1,
                              decoration: InputDecoration(
                                counterText: '',
                                filled: true,
                                fillColor: const Color(0xFF191919),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(18),
                                  borderSide: const BorderSide(color: Color(0xFF2A2A2A)),
                                ),
                              ),
                              onChanged: (value) => _handleOtpChanged(value, index),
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
                        onPressed: _canResend ? _resendCode : null,
                        child: const Text('إعادة إرسال الرمز'),
                      ),
                      const Spacer(),
                      SizedBox(
                        height: 58,
                        child: ElevatedButton.icon(
                          // onPressed: _isSubmitting ? null : _confirm,
                          onPressed: () {
                            Navigator.pushReplacementNamed(context, AppRouter.riderHome);
                          },
                          icon: _isSubmitting
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Icon(Icons.verified_rounded),
                          label: Text(
                            _isSubmitting ? 'جارٍ التحقق...' : 'تأكيد الرمز',
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF0829FA),
                            foregroundColor: Colors.black,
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
      ),
    );
  }
}
