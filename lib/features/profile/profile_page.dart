import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/router/app_router.dart';
import '../../core/models/app_settings.dart';
import '../../core/network/api_client.dart';
import '../auth/data/rider_session_store.dart';
import '../notifications/notifications_page.dart';
import 'account_settings_page.dart';
import 'profile_state.dart';
import 'trip_history_page.dart';
import 'wallet_page.dart';

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  final ApiClient _apiClient = ApiClient();

  @override
  void initState() {
    super.initState();
    _loadRideStats();
  }

  Future<void> _loadRideStats() async {
    final token = await RiderSessionStore.token();
    if (token == null || token.isEmpty) {
      return;
    }

    try {
      final response = await _apiClient.get('/rides/history', token: token);
      final rides =
          (response['rides'] as List<dynamic>).cast<Map<String, dynamic>>();
      final completedRideCount =
          rides.where((ride) => ride['status'] == 'completed').length;

      ProfileState.instance.updateRideStats(
        rideCount: rides.length,
        completedRideCount: completedRideCount,
      );
    } on ApiException {
      // Keep the current values when the server request fails.
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: ProfileState.instance,
      builder: (context, _) {
        return ListView(
          padding: const EdgeInsets.fromLTRB(10, 12, 10, 20),
          children: [
            const _ProfileHeader(),
            const SizedBox(height: 18),
            const _ProfileCard(),
            const SizedBox(height: 22),
            const _SectionLabel('إعدادات الحساب'),
            const SizedBox(height: 10),
            const _SettingsGroup(
              items: [
                _SettingsItemData(
                  'إعدادات الحساب',
                  Icons.person_rounded,
                  opensAccountSettings: true,
                ),
                _SettingsItemData(
                  'إعدادات الإشعارات',
                  Icons.notifications_rounded,
                  opensNotifications: true,
                ),
                _SettingsItemData(
                  'سجل طلباتك',
                  Icons.history_rounded,
                  opensTripHistory: true,
                ),
              ],
            ),
            const SizedBox(height: 18),
            const _SectionLabel('الدعم والمساعدة'),
            const SizedBox(height: 10),
            const _SettingsGroup(
              items: [
                _SettingsItemData(
                  'تقييم شركتنا',
                  Icons.info_rounded,
                  opensCompanyRating: true,
                ),
              ],
            ),
            const SizedBox(height: 18),
            const _SectionLabel('معلومات أخرى'),
            const SizedBox(height: 10),
            const _SettingsGroup(
              items: [
                _SettingsItemData(
                  'عن التطبيق',
                  Icons.info_rounded,
                  opensAboutApp: true,
                ),
                _SettingsItemData(
                  'تقييم التطبيق',
                  Icons.star_rounded,
                  opensAppRating: true,
                ),
                _SettingsItemData(
                  'تواصل معنا',
                  Icons.mail_rounded,
                  opensContactUs: true,
                ),
              ],
            ),
            const SizedBox(height: 18),
            const _LogoutButton(),
            const SizedBox(height: 16),
            const _NivexFooter(),
          ],
        );
      },
    );
  }
}

class _ProfileHeader extends StatelessWidget {
  const _ProfileHeader();

  @override
  Widget build(BuildContext context) {
    return AppBar(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      automaticallyImplyLeading: false,
      centerTitle: true,
      title: const Text(
        'الملف الشخصي',
        style: TextStyle(
          color: Colors.white,
          fontSize: 20,
          fontWeight: FontWeight.w800,
        ),
      ),
      actions: [
        Container(
          width: 38,
          height: 38,
          margin: const EdgeInsetsDirectional.only(end: 6),
          decoration: BoxDecoration(
            color: const Color(0xFF171717),
            shape: BoxShape.circle,
            border: Border.all(color: const Color(0x22FF8A2B)),
          ),
          child: const Icon(
            Icons.arrow_forward_ios_rounded,
            color: Colors.white,
            size: 16,
          ),
        ),
      ],
    );
  }
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard();

  @override
  Widget build(BuildContext context) {
    final profileState = ProfileState.instance;
    final File? imageFile = profileState.imageFile;

    return Column(
      children: [
        Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            Container(
              width: 108,
              height: 108,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const LinearGradient(
                  colors: [Color(0xFFFF8A2B), Color(0xFFE0761E)],
                ),
                border: Border.all(color: const Color(0xFFFF8A2B), width: 2),
              ),
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Container(
                  decoration: const BoxDecoration(
                    color: Color(0xFFF5E9D7),
                    shape: BoxShape.circle,
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: imageFile != null && imageFile.existsSync()
                      ? Image.file(
                          imageFile,
                          fit: BoxFit.cover,
                        )
                      : const Icon(
                          Icons.person_rounded,
                          size: 52,
                          color: Color(0xFF7B5730),
                        ),
                ),
              ),
            ),
            Positioned(
              bottom: 2,
              right: 2,
              child: InkWell(
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const AccountSettingsPage(),
                    ),
                  );
                },
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: const Color(0xFFFF8A2B),
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.black, width: 2),
                  ),
                  child: const Icon(
                    Icons.edit_rounded,
                    size: 14,
                    color: Colors.black,
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          profileState.name,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 22,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          profileState.phone,
          style: const TextStyle(
            color: Color(0xFF8A8A8A),
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 14),
        InkWell(
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const WalletPage(),
              ),
            );
          },
          borderRadius: BorderRadius.circular(30),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFFFFA347), Color(0xFFFF8A2B)],
              ),
              borderRadius: BorderRadius.circular(30),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFFFF8A2B).withValues(alpha: 0.18),
                  blurRadius: 18,
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.account_balance_wallet_rounded,
                  color: Colors.black,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Text(
                  '${profileState.walletBalance.toStringAsFixed(2)} جنيه',
                  style: const TextStyle(
                    color: Colors.black,
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          profileState.city,
          style: const TextStyle(
            color: Color(0xFF666666),
            fontSize: 11,
          ),
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            Expanded(
              child: _ProfileMetricCard(
                value: '${profileState.rideCount}',
                label: 'إجمالي الطلبات',
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _ProfileMetricCard(
                value: '${profileState.completedRideCount}',
                label: 'الرحلات المكتملة',
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _ProfileMetricCard extends StatelessWidget {
  const _ProfileMetricCard({
    required this.value,
    required this.label,
  });

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF171717),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFF232323)),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: const TextStyle(
              color: Color(0xFFFF8A2B),
              fontSize: 20,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Color(0xFF8A8A8A),
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerRight,
      child: Text(
        title,
        style: const TextStyle(
          color: Color(0xFF7A7A7A),
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _SettingsGroup extends StatelessWidget {
  const _SettingsGroup({
    required this.items,
  });

  final List<_SettingsItemData> items;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF191919),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFF232323)),
      ),
      child: Column(
        children: List.generate(items.length, (index) {
          final item = items[index];
          return Column(
            children: [
              _SettingsTile(item: item),
              if (index != items.length - 1)
                const Divider(
                  height: 1,
                  thickness: 1,
                  color: Color(0xFF242424),
                ),
            ],
          );
        }),
      ),
    );
  }
}

class _SettingsTile extends StatelessWidget {
  const _SettingsTile({
    required this.item,
  });

  final _SettingsItemData item;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: () => _handleTap(context),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
        child: Row(
          children: [
            const Icon(
              Icons.arrow_forward_ios_rounded,
              color: Color(0xFF666666),
              size: 14,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                item.title,
                textAlign: TextAlign.right,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: const Color(0x22FF8A2B),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(
                item.icon,
                color: const Color(0xFFFF8A2B),
                size: 17,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _handleTap(BuildContext context) async {
    if (item.opensAccountSettings) {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => const AccountSettingsPage(),
        ),
      );
      return;
    }

    if (item.opensTripHistory) {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => const TripHistoryPage(),
        ),
      );
      return;
    }

    if (item.opensCompanyRating) {
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => const _RatingDialog(
          title: 'تقييم شركتنا',
          description: 'اختار عدد النجوم المناسب لتقييمك',
        ),
      );
      return;
    }

    if (item.opensAboutApp) {
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => const _RemoteInfoDialog(
          mode: _RemoteInfoMode.aboutApp,
        ),
      );
      return;
    }

    if (item.opensAppRating) {
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => const _RatingDialog(
          title: 'تقييم التطبيق',
          description: 'اختار عدد النجوم المناسب لتقييم التطبيق',
        ),
      );
      return;
    }

    if (item.opensContactUs) {
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => const _RemoteInfoDialog(
          mode: _RemoteInfoMode.contactUs,
        ),
      );
      return;
    }

    if (!item.opensNotifications) {
      return;
    }

    final bool? allowsNotifications = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: const Color(0xFF171717),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: Color(0xFF2A2A2A)),
          ),
          title: const Text(
            'إعدادات الإشعارات',
            textAlign: TextAlign.right,
            style: TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
          content: const Text(
            'هل تريد السماح بالإشعارات؟',
            textAlign: TextAlign.right,
            style: TextStyle(
              color: Color(0xFFBDBDBD),
              fontSize: 14,
            ),
          ),
          actionsAlignment: MainAxisAlignment.start,
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(dialogContext).pop(false);
              },
              child: const Text(
                'رفض',
                style: TextStyle(
                  color: Color(0xFFFF6A6A),
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.of(dialogContext).pop(true);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFFF8A2B),
                foregroundColor: Colors.black,
                elevation: 0,
              ),
              child: const Text(
                'سماح',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ],
        );
      },
    );

    if (!context.mounted || allowsNotifications == null) {
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          allowsNotifications
              ? 'تم السماح بالإشعارات'
              : 'تم رفض الإشعارات',
        ),
      ),
    );

    if (allowsNotifications) {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => const NotificationsPage(),
        ),
      );
    }
  }
}

class _LogoutButton extends StatelessWidget {
  const _LogoutButton();

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => _confirmLogout(context),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        decoration: BoxDecoration(
          color: const Color(0xFF260909),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFF4A1010)),
        ),
        child: const Row(
          children: [
            Icon(
              Icons.logout_rounded,
              color: Color(0xFFFF6A6A),
              size: 20,
            ),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'تسجيل الخروج',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Color(0xFFFF6A6A),
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmLogout(BuildContext context) async {
    final bool? shouldLogout = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: const Color(0xFF171717),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: Color(0xFF2A2A2A)),
          ),
          title: const Text(
            'تسجيل الخروج',
            textAlign: TextAlign.right,
            style: TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
          content: const Text(
            'أنت متأكد أنك عاوز تطلع؟',
            textAlign: TextAlign.right,
            style: TextStyle(
              color: Color(0xFFBDBDBD),
              fontSize: 14,
            ),
          ),
          actionsAlignment: MainAxisAlignment.start,
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(dialogContext).pop(false);
              },
              child: const Text(
                'لا',
                style: TextStyle(
                  color: Colors.white70,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.of(dialogContext).pop(true);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFFF8A2B),
                foregroundColor: Colors.black,
                elevation: 0,
              ),
              child: const Text(
                'أيوه',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ],
        );
      },
    );

    if (shouldLogout != true || !context.mounted) {
      return;
    }

    await RiderSessionStore.clear();
    if (!context.mounted) {
      return;
    }

    Navigator.of(context).pushNamedAndRemoveUntil(
      AppRouter.login,
      (route) => false,
    );
  }
}

class _RatingDialog extends StatefulWidget {
  const _RatingDialog({
    required this.title,
    required this.description,
  });

  final String title;
  final String description;

  @override
  State<_RatingDialog> createState() => _RatingDialogState();
}

class _RatingDialogState extends State<_RatingDialog> {
  int _selectedRating = 0;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: const Color(0xFF171717),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: Color(0xFF2A2A2A)),
      ),
      title: Text(
        widget.title,
        textAlign: TextAlign.right,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 18,
          fontWeight: FontWeight.w800,
        ),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            widget.description,
            textAlign: TextAlign.right,
            style: const TextStyle(
              color: Color(0xFFBDBDBD),
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(5, (index) {
              final int starNumber = index + 1;
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: InkWell(
                  onTap: () {
                    setState(() {
                      _selectedRating = starNumber;
                    });
                  },
                  borderRadius: BorderRadius.circular(20),
                  child: Icon(
                    Icons.star_rounded,
                    size: 34,
                    color: starNumber <= _selectedRating
                        ? const Color(0xFFFF8A2B)
                        : const Color(0xFF555555),
                  ),
                ),
              );
            }),
          ),
        ],
      ),
      actionsAlignment: MainAxisAlignment.start,
      actions: [
        ElevatedButton(
          onPressed: () {
            Navigator.of(context).pop();
          },
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFFFF8A2B),
            foregroundColor: Colors.black,
            elevation: 0,
          ),
          child: const Text(
            'إرسال',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
      ],
    );
  }
}

enum _RemoteInfoMode { aboutApp, contactUs }

class _RemoteInfoDialog extends StatefulWidget {
  const _RemoteInfoDialog({
    required this.mode,
  });

  final _RemoteInfoMode mode;

  @override
  State<_RemoteInfoDialog> createState() => _RemoteInfoDialogState();
}

class _RemoteInfoDialogState extends State<_RemoteInfoDialog> {
  final ApiClient _apiClient = ApiClient();
  late final Future<AppSettings> _settingsFuture = _loadSettings();

  Future<AppSettings> _loadSettings() async {
    final response = await _apiClient.get('/settings');
    return AppSettings.fromJson(response['settings'] as Map<String, dynamic>);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: const Color(0xFF171717),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: Color(0xFF2A2A2A)),
      ),
      title: Text(
        widget.mode == _RemoteInfoMode.aboutApp ? 'عن التطبيق' : 'تواصل معنا',
        textAlign: TextAlign.right,
      ),
      titleTextStyle: const TextStyle(
        color: Colors.white,
        fontSize: 18,
        fontWeight: FontWeight.w800,
      ),
      titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
      content: FutureBuilder<AppSettings>(
        future: _settingsFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const SizedBox(
              height: 90,
              child: Center(child: CircularProgressIndicator()),
            );
          }

          if (snapshot.hasError || !snapshot.hasData) {
            return const Text(
              'تعذر تحميل البيانات من السيرفر.',
              textAlign: TextAlign.right,
              style: TextStyle(
                color: Color(0xFFBDBDBD),
                fontSize: 14,
              ),
            );
          }

          final settings = snapshot.data!;
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (widget.mode == _RemoteInfoMode.aboutApp)
                Text(
                  settings.aboutApp,
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                    color: Color(0xFFBDBDBD),
                    fontSize: 14,
                    height: 1.7,
                  ),
                )
              else
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _ContactInfoTile(
                      label: 'رقم الشركة',
                      value: settings.supportPhone,
                      icon: Icons.phone_rounded,
                    ),
                    const SizedBox(height: 12),
                    _ContactInfoTile(
                      label: 'البريد الإلكتروني',
                      value: settings.supportEmail,
                      icon: Icons.mail_rounded,
                    ),
                  ],
                ),
            ],
          );
        },
      ),
      actionsAlignment: MainAxisAlignment.start,
      actions: [
        ElevatedButton(
          onPressed: () {
            Navigator.of(context).pop();
          },
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFFFF8A2B),
            foregroundColor: Colors.black,
            elevation: 0,
          ),
          child: const Text(
            'إغلاق',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
      ],
    );
  }
}

class _ContactInfoTile extends StatelessWidget {
  const _ContactInfoTile({
    required this.label,
    required this.value,
    required this.icon,
  });

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onLongPress: () async {
        await Clipboard.setData(ClipboardData(text: value));
        if (!context.mounted) {
          return;
        }

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('تم نسخ $value'),
          ),
        );
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        decoration: BoxDecoration(
          color: const Color(0xFF202020),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFF2A2A2A)),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              color: const Color(0xFFFF8A2B),
              size: 18,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    label,
                    textAlign: TextAlign.right,
                    style: const TextStyle(
                      color: Color(0xFF8F8F8F),
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    value,
                    textAlign: TextAlign.right,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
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

class _SettingsItemData {
  const _SettingsItemData(
    this.title,
    this.icon, {
    this.opensAccountSettings = false,
    this.opensNotifications = false,
    this.opensTripHistory = false,
    this.opensCompanyRating = false,
    this.opensAboutApp = false,
    this.opensAppRating = false,
    this.opensContactUs = false,
  });

  final String title;
  final IconData icon;
  final bool opensAccountSettings;
  final bool opensNotifications;
  final bool opensTripHistory;
  final bool opensCompanyRating;
  final bool opensAboutApp;
  final bool opensAppRating;
  final bool opensContactUs;
}

class _NivexFooter extends StatelessWidget {
  const _NivexFooter();

  static final Uri _nivexUri = Uri.parse('https://nivex.com.eg');

  Future<void> _openWebsite() async {
    await launchUrl(_nivexUri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          const Text(
            'صنع من خلال ',
            style: TextStyle(
              color: Color(0xFF7A7A7A),
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          GestureDetector(
            onTap: _openWebsite,
            child: const Text(
              'Nivex',
              style: TextStyle(
                color: Color(0xFFFF8A2B),
                fontSize: 13,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
