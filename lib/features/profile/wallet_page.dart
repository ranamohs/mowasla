import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/models/app_settings.dart';
import '../../core/network/api_client.dart';
import '../auth/data/rider_session_store.dart';
import 'profile_state.dart';

class WalletPage extends StatefulWidget {
  const WalletPage({super.key});

  @override
  State<WalletPage> createState() => _WalletPageState();
}

class _WalletPageState extends State<WalletPage> {
  final ProfileState _profileState = ProfileState.instance;
  final ApiClient _apiClient = ApiClient();
  final ImagePicker _imagePicker = ImagePicker();
  final TextEditingController _amountController = TextEditingController(
    text: '50',
  );
  late final Future<AppSettings> _settingsFuture = _loadSettings();
  Timer? _requestPollTimer;

  String _selectedMethod = 'إنستا باي';
  bool _isSubmitting = false;
  XFile? _receiptImage;
  String? _lastHandledRequestStatusKey;

  Future<AppSettings> _loadSettings() async {
    final response = await _apiClient.get('/settings');
    return AppSettings.fromJson(response['settings'] as Map<String, dynamic>);
  }

  @override
  void initState() {
    super.initState();
    _pollTopupRequests(showDecisionSnack: false);
    _requestPollTimer = Timer.periodic(
      const Duration(seconds: 6),
      (_) => _pollTopupRequests(showDecisionSnack: true),
    );
  }

  @override
  void dispose() {
    _requestPollTimer?.cancel();
    _amountController.dispose();
    super.dispose();
  }

  Future<void> _pickReceiptImage() async {
    final image = await _imagePicker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
    );

    if (image == null || !mounted) return;
    setState(() => _receiptImage = image);
  }

  Future<void> _pollTopupRequests({required bool showDecisionSnack}) async {
    final token = await RiderSessionStore.token();
    if (token == null || token.isEmpty || !mounted) {
      return;
    }

    try {
      final response = await _apiClient.get(
        '/wallet/topup/requests',
        token: token,
      );
      final user = Map<String, dynamic>.from(
        (response['user'] as Map<String, dynamic>?) ?? <String, dynamic>{},
      );
      if (user.isNotEmpty) {
        _profileState.updateFromApi(user);
        await RiderSessionStore.save(token: token, user: user);
      }

      final requests =
          (response['requests'] as List<dynamic>? ?? const <dynamic>[])
              .cast<Map<String, dynamic>>();
      if (requests.isEmpty || !showDecisionSnack || !mounted) {
        return;
      }

      final latest = requests.first;
      final status = (latest['status'] as String? ?? '').trim();
      if (status != 'approved' && status != 'rejected') {
        return;
      }

      final requestId = (latest['id'] as num?)?.toInt() ?? 0;
      final statusKey = '$requestId:$status';
      if (_lastHandledRequestStatusKey == statusKey) {
        return;
      }
      _lastHandledRequestStatusKey = statusKey;

      final message = status == 'approved'
          ? 'تمت الموافقة على طلب الشحن وإضافة الرصيد إلى محفظتك.'
          : 'تم رفض طلب الشحن. يرجى مراجعة الإيصال وإعادة الإرسال.';
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    } on ApiException {
      // Silent during polling.
    }
  }

  Future<void> _addFunds() async {
    final double? amount = double.tryParse(_amountController.text.trim());

    if (amount == null || amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('اكتب مبلغًا صحيحًا لإضافة الرصيد')),
      );
      return;
    }

    if (_receiptImage == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('ارفع إيصال الدفع أولًا')));
      return;
    }

    final token = await RiderSessionStore.token();
    if (token == null || token.isEmpty) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('سجل الدخول أولًا')));
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      final paymentMethod = _selectedMethod == 'فودافون كاش'
          ? 'vodafone_cash'
          : 'instapay';
      await _apiClient.postWithImage(
        '/wallet/topup',
        token: token,
        body: {'amount': amount, 'payment_method': paymentMethod},
        imageFile: File(_receiptImage!.path),
      );

      if (!mounted) {
        return;
      }

      final messenger = ScaffoldMessenger.of(context);
      messenger.showSnackBar(
        const SnackBar(
          content: Text('تم إرسال طلب الشحن بنجاح وسيتم مراجعته من الإدارة.'),
        ),
      );
      setState(() => _receiptImage = null);
      _pollTopupRequests(showDecisionSnack: false);
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.message)));
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _profileState,
      builder: (context, _) {
        final File? imageFile = _profileState.imageFile;

        return Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(
            backgroundColor: Colors.black,
            surfaceTintColor: Colors.transparent,
            centerTitle: true,
            title: const Text('المحفظة'),
          ),
          body: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0829FA),
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Column(
                    children: [
                      CircleAvatar(
                        radius: 36,
                        backgroundColor: const Color(0xFFF5E9D7),
                        backgroundImage:
                            imageFile != null && imageFile.existsSync()
                            ? FileImage(imageFile)
                            : null,
                        child: imageFile == null || !imageFile.existsSync()
                            ? const Icon(
                                Icons.person_rounded,
                                size: 36,
                                color: Color(0xFF7B5730),
                              )
                            : null,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        _profileState.name,
                        style: const TextStyle(
                          color: Colors.black,
                          fontSize: 22,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Column(
                          children: [
                            const Text(
                              'الرصيد الحالي',
                              style: TextStyle(
                                color: Colors.black87,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              '${_profileState.walletBalance.toStringAsFixed(2)} جنيه',
                              style: const TextStyle(
                                color: Colors.black,
                                fontSize: 24,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                FutureBuilder<AppSettings>(
                  future: _settingsFuture,
                  builder: (context, snapshot) {
                    final settings = snapshot.data;
                    final methods = [
                      (
                        'إنستا باي',
                        settings?.instapayNumber.trim().isNotEmpty == true
                            ? settings!.instapayNumber.trim()
                            : 'mowasla@instapay',
                        Icons.account_balance_rounded,
                      ),
                      (
                        'فودافون كاش',
                        settings?.vodafoneCashNumber.trim().isNotEmpty == true
                            ? settings!.vodafoneCashNumber.trim()
                            : '01012345678',
                        Icons.phone_android_rounded,
                      ),
                    ];

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(
                          'اختر طريقة الشحن',
                          textAlign: TextAlign.right,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 14),
                        ...methods.map(
                          (method) => Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: _WalletMethodTile(
                              title: method.$1,
                              subtitle: method.$2,
                              icon: method.$3,
                              isSelected: _selectedMethod == method.$1,
                              onTap: () =>
                                  setState(() => _selectedMethod = method.$1),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 12),
                const Text(
                  'قيمة الشحن',
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFF181818),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: const Color(0xFF2A2A2A)),
                  ),
                  child: TextField(
                    controller: _amountController,
                    keyboardType: TextInputType.number,
                    textAlign: TextAlign.right,
                    style: const TextStyle(color: Colors.white, fontSize: 16),
                    decoration: const InputDecoration(
                      hintText: 'اكتب المبلغ',
                      hintStyle: TextStyle(color: Color(0xFF757575)),
                      suffixIcon: Icon(
                        Icons.payments_rounded,
                        color: Color(0xFF0829FA),
                      ),
                      border: InputBorder.none,
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 18,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                const Text(
                  'إيصال الدفع',
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                InkWell(
                  onTap: _pickReceiptImage,
                  borderRadius: BorderRadius.circular(18),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFF181818),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: _receiptImage == null
                            ? const Color(0xFF2A2A2A)
                            : const Color(0xFF0829FA),
                      ),
                    ),
                    child: _receiptImage == null
                        ? const Row(
                            children: [
                              Icon(
                                Icons.camera_alt_rounded,
                                color: Color(0xFF0829FA),
                              ),
                              SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'اضغط لرفع صورة إيصال الدفع',
                                  textAlign: TextAlign.right,
                                  style: TextStyle(
                                    color: Colors.white70,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          )
                        : ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Image.file(
                              File(_receiptImage!.path),
                              height: 180,
                              width: double.infinity,
                              fit: BoxFit.cover,
                            ),
                          ),
                  ),
                ),
                const SizedBox(height: 22),
                SizedBox(
                  height: 56,
                  child: ElevatedButton(
                    onPressed: _isSubmitting ? null : _addFunds,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0829FA),
                      foregroundColor: Colors.black,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                      ),
                    ),
                    child: Text(
                      _isSubmitting ? 'جارٍ إرسال الطلب...' : 'إضافة رصيد',
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _WalletMethodTile extends StatelessWidget {
  const _WalletMethodTile({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.isSelected,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0x22FF8A2B) : const Color(0xFF181818),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: isSelected
                ? const Color(0xFF0829FA)
                : const Color(0xFF2A2A2A),
          ),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              color: isSelected ? const Color(0xFF0829FA) : Colors.white70,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    title,
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      color: isSelected
                          ? const Color(0xFF0829FA)
                          : Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      color: isSelected
                          ? const Color(0xFFFFD09A)
                          : Colors.white60,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
