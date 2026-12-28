import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/theme/app_theme.dart';
import '../models/passenger_models.dart';
import '../state/passenger_controller.dart';
import '../widgets/help_pill_button.dart';
import '../widgets/in_app_payment_sheet.dart';
import '../widgets/vehicle_art.dart';
import 'wallet_screen.dart';

String _formatMonthYear(DateTime? dt) {
  if (dt == null) return 'GoTurant Member';
  const months = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
  return '${months[(dt.month - 1).clamp(0, 11)]} ${dt.year}';
}

String _formatGenderLabel(String g) {
  switch (g) {
    case 'male':
      return 'Male';
    case 'female':
      return 'Female';
    case 'other':
      return 'Other';
    default:
      return 'Prefer not to say';
  }
}

/// 1. Rapido-style Profile Details Screen (Name, Phone, Email, Gender, DOB, Member Since, Emergency Contact)
class ProfileDetailsScreen extends StatelessWidget {
  const ProfileDetailsScreen({super.key});

  Future<void> _editNameDialog(BuildContext context, PassengerController ctrl) async {
    final p = ctrl.profile;
    if (p == null) return;
    final c = TextEditingController(text: p.fullName);
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Update Name'),
        content: TextField(
          controller: c,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Full Name'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              if (c.text.trim().isEmpty) return;
              final err = await ctrl.saveExtendedProfile(
                fullName: c.text.trim(),
                email: p.email,
                gender: p.gender,
                dob: p.dob,
              );
              if (ctx.mounted) Navigator.pop(ctx);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(err ?? 'Name updated!')),
                );
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    c.dispose();
  }

  Future<void> _editEmailDialog(BuildContext context, PassengerController ctrl) async {
    final p = ctrl.profile;
    if (p == null) return;
    final c = TextEditingController(text: p.email);
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Update Email'),
        content: TextField(
          controller: c,
          keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(labelText: 'Email Address'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              final err = await ctrl.saveExtendedProfile(
                fullName: p.fullName,
                email: c.text.trim(),
                gender: p.gender,
                dob: p.dob,
              );
              if (ctx.mounted) Navigator.pop(ctx);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(err ?? 'Email updated!')),
                );
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    c.dispose();
  }

  Future<void> _pickGender(BuildContext context, PassengerController ctrl) async {
    final p = ctrl.profile;
    if (p == null) return;
    final chosen = await showModalBottomSheet<String>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Select Gender', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
            ),
            for (final entry in const [
              ('male', 'Male'),
              ('female', 'Female'),
              ('other', 'Other'),
              ('prefer_not_to_say', 'Prefer not to say'),
            ])
              ListTile(
                title: Text(entry.$2, style: const TextStyle(fontWeight: FontWeight.w700)),
                trailing: p.gender == entry.$1 ? const Icon(Icons.check_circle, color: AppTheme.ecoGreen) : null,
                onTap: () => Navigator.pop(ctx, entry.$1),
              ),
          ],
        ),
      ),
    );
    if (chosen != null) {
      await ctrl.saveExtendedProfile(
        fullName: p.fullName,
        email: p.email,
        gender: chosen,
        dob: p.dob,
      );
    }
  }

  Future<void> _pickDob(BuildContext context, PassengerController ctrl) async {
    final p = ctrl.profile;
    if (p == null) return;
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(2002, 1, 1),
      firstDate: DateTime(1940),
      lastDate: DateTime.now().subtract(const Duration(days: 365 * 13)),
    );
    if (picked == null) return;
    final dd = picked.day.toString().padLeft(2, '0');
    final mm = picked.month.toString().padLeft(2, '0');
    final err = await ctrl.saveExtendedProfile(
      fullName: p.fullName,
      email: p.email,
      gender: p.gender,
      dob: '$dd/$mm/${picked.year}',
    );
    if (context.mounted && err != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = context.watch<PassengerController>();
    final p = ctrl.profile;
    final hasEmergency = (p?.emergencyContactPhone ?? '').isNotEmpty ||
        (p?.emergencyContacts.isNotEmpty ?? false);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Profile'),
        actions: [
          HelpPillButton(
            onPressed: () => showGoTurantHelpSheet(
              context: context,
              supportEmail: ctrl.supportEmail,
              supportPhone: ctrl.supportPhone,
              officeAddress: ctrl.officeAddress,
              sourceScreen: 'passenger_profile_details',
              onSubmitTicket: ctrl.submitSupportTicket,
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: 8),
        children: [
          ListTile(
            leading: const Icon(Icons.person_outline),
            title: const Text('Name', style: TextStyle(fontWeight: FontWeight.w800)),
            subtitle: Text(p?.fullName.isNotEmpty == true ? p!.fullName : 'Add your name'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _editNameDialog(context, ctrl),
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.phone_outlined),
            title: const Text('Phone Number', style: TextStyle(fontWeight: FontWeight.w800)),
            subtitle: Text('+91 ${p?.phone ?? ""}'),
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.email_outlined),
            title: const Text('Email', style: TextStyle(fontWeight: FontWeight.w800)),
            subtitle: Text(p?.email.isNotEmpty == true ? p!.email : 'Add email for ride receipts'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _editEmailDialog(context, ctrl),
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.wc_outlined),
            title: const Text('Gender', style: TextStyle(fontWeight: FontWeight.w800)),
            subtitle: Text(_formatGenderLabel(p?.gender ?? '')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _pickGender(context, ctrl),
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.calendar_today_outlined),
            title: const Text('Date of Birth', style: TextStyle(fontWeight: FontWeight.w800)),
            subtitle: Text(p?.dob.isNotEmpty == true ? p!.dob : 'Add Date of Birth'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _pickDob(context, ctrl),
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.card_membership_outlined),
            title: const Text('Member Since', style: TextStyle(fontWeight: FontWeight.w800)),
            subtitle: Text(_formatMonthYear(p?.createdAt)),
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.emergency_outlined),
            title: const Text('Emergency contact', style: TextStyle(fontWeight: FontWeight.w800)),
            subtitle: Text(
              hasEmergency
                  ? '${p!.emergencyContactName} (+91 ${p.emergencyContactPhone})'
                  : 'Required',
              style: TextStyle(
                color: hasEmergency ? AppTheme.ecoGreen : const Color(0xFFB45309),
                fontWeight: FontWeight.w700,
              ),
            ),
            trailing: TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const EmergencyContactsScreen()),
              ),
              child: Text(
                hasEmergency ? 'Manage' : 'Add',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const EmergencyContactsScreen()),
            ),
          ),
        ],
      ),
    );
  }
}

/// 2. Rapido-style Payments Screen (Wallet + Add Money + UPI Apps + Pay at Drop + Cash + Passbook)
class PaymentsHubScreen extends StatelessWidget {
  const PaymentsHubScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final ctrl = context.watch<PassengerController>();
    final balance = ctrl.profile?.walletBalance ?? 0;
    final isDark = ctrl.isDark;
    final cardBg = isDark ? AppTheme.darkCard : Colors.white;
    final borderClr = isDark ? Colors.white12 : const Color(0xFFE2E8F0);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Payments'),
        actions: [
          HelpPillButton(
            onPressed: () => showGoTurantHelpSheet(
              context: context,
              supportEmail: ctrl.supportEmail,
              supportPhone: ctrl.supportPhone,
              officeAddress: ctrl.officeAddress,
              sourceScreen: 'passenger_payments_hub',
              onSubmitTicket: ctrl.submitSupportTicket,
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('Wallets', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: borderClr),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.account_balance_wallet_outlined, size: 22),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('GoTurant Wallet',
                              style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
                          Text(
                            balance <= 0
                                ? 'Low Balance: ₹$balance.0'
                                : 'Available Balance: ₹$balance.0',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: balance <= 0 ? AppTheme.dangerRed : AppTheme.ecoGreen,
                            ),
                          ),
                        ],
                      ),
                    ),
                    ChoiceChip(
                      label: const Text('Use Default', style: TextStyle(fontSize: 11)),
                      selected: ctrl.paymentMethod == 'wallet',
                      onSelected: (_) => ctrl.setPaymentMethod('wallet'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                  ),
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => Scaffold(
                        appBar: AppBar(title: const Text('Wallet & Add Money')),
                        body: const WalletScreen(),
                      ),
                    ),
                  ),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Add Money'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          const Text('Pay by any UPI app (PayU Checkout)',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: borderClr),
            ),
            child: Column(
              children: [
                for (final item in const [
                  ('GPay', Color(0xFF1A73E8)),
                  ('PhonePe', Color(0xFF5F259F)),
                  ('Paytm', Color(0xFF00BAF2)),
                  ('BHIM / Any UPI App', Color(0xFF16A34A)),
                ]) ...[
                  ListTile(
                    leading: CircleAvatar(
                      radius: 14,
                      backgroundColor: item.$2.withAlpha(28),
                      child: Text(
                        item.$1[0],
                        style: TextStyle(color: item.$2, fontWeight: FontWeight.w900, fontSize: 12),
                      ),
                    ),
                    title: Text(item.$1, style: const TextStyle(fontWeight: FontWeight.w700)),
                    trailing: ctrl.paymentMethod == 'upi'
                        ? const Icon(Icons.check_circle, color: AppTheme.ecoGreen, size: 19)
                        : const Icon(Icons.radio_button_unchecked, size: 19, color: AppTheme.mutedText),
                    onTap: () {
                      ctrl.setPaymentMethod('upi');
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Online UPI set as your default ride payment.')),
                      );
                    },
                  ),
                  if (item.$1 != 'BHIM / Any UPI App') const Divider(height: 1),
                ],
              ],
            ),
          ),
          const SizedBox(height: 18),
          const Text('Pay Later', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: borderClr),
            ),
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.qr_code_2_rounded, size: 28),
              title: const Text('Pay at drop', style: TextStyle(fontWeight: FontWeight.w900)),
              subtitle: const Text(
                'Go cashless, after ride pay by scanning Captain QR code or in-app UPI.',
                style: TextStyle(fontSize: 12),
              ),
              trailing: ctrl.paymentMethod == 'upi'
                  ? const Icon(Icons.check_circle, color: AppTheme.ecoGreen)
                  : const Icon(Icons.chevron_right),
              onTap: () {
                ctrl.setPaymentMethod('upi');
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Pay at drop (Scan QR / UPI) enabled.')),
                );
              },
            ),
          ),
          const SizedBox(height: 18),
          const Text('Others', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: borderClr),
            ),
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.payments_outlined),
                  title: const Text('Cash', style: TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Text(
                    ctrl.isCodBlocked
                        ? 'Temporarily restricted on account'
                        : 'Pay directly to Captain in Cash after drop',
                    style: const TextStyle(fontSize: 11.5),
                  ),
                  trailing: ctrl.paymentMethod == 'cash'
                      ? const Icon(Icons.check_circle, color: AppTheme.ecoGreen)
                      : null,
                  onTap: () => ctrl.setPaymentMethod('cash'),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.receipt_long_outlined),
                  title: const Text('Show Passbook', style: TextStyle(fontWeight: FontWeight.w800)),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => Scaffold(
                        appBar: AppBar(title: const Text('Wallet Passbook & History')),
                        body: const WalletScreen(),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 3. Rapido-style Safety Toolkit Carousel + Emergency Contacts Hub
class SafetyToolkitScreen extends StatelessWidget {
  const SafetyToolkitScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final ctrl = context.watch<PassengerController>();
    final cards = [
      (
        'Proactive safety checks',
        '112 & 108 instant SOS + live alert dispatch',
        const Color(0xFF1E3A8A),
        Icons.verified_user_rounded,
        () {
          ctrl.triggerSosAlert();
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Safety check triggered & live team notified!')),
          );
        },
      ),
      (
        'Share live location',
        'Send live trip & GPS link via WhatsApp',
        const Color(0xFF047857),
        Icons.share_location_rounded,
        () => ctrl.shareLiveLocationOnWhatsApp(),
      ),
      (
        'Add trusted contacts',
        'Manage SOS contacts for 1-tap ride sharing',
        const Color(0xFFD97706),
        Icons.contact_emergency_rounded,
        () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const EmergencyContactsScreen()),
        ),
      ),
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('Safety toolkit')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'At GoTurant, your safety comes first. Here are practical tools and 24x7 emergency help built into every ride.',
            style: TextStyle(fontSize: 14, height: 1.4),
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 175,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: cards.length,
              separatorBuilder: (_, __) => const SizedBox(width: 12),
              itemBuilder: (_, idx) {
                final item = cards[idx];
                return InkWell(
                  onTap: item.$5,
                  borderRadius: BorderRadius.circular(18),
                  child: Container(
                    width: 225,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [item.$3, item.$3.withAlpha(195)],
                      ),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.white.withAlpha(38),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(item.$4, color: Colors.white, size: 28),
                        ),
                        const Spacer(),
                        Text(
                          item.$1,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w900,
                            fontSize: 15,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          item.$2,
                          style: const TextStyle(color: Colors.white70, fontSize: 11.5),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 22),
          const Text('Settings', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
          const SizedBox(height: 10),
          Card(
            child: ListTile(
              title: const Text('Trusted emergency contacts',
                  style: TextStyle(fontWeight: FontWeight.w800)),
              subtitle: const Text(
                'Share ride trip details with your loved ones in a single tap',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const EmergencyContactsScreen()),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => ctrl.callNumber('112'),
                  icon: const Icon(Icons.local_police, color: AppTheme.dangerRed),
                  label: const Text('Call Police (112)'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => ctrl.callNumber('108'),
                  icon: const Icon(Icons.medical_services, color: AppTheme.dangerRed),
                  label: const Text('Ambulance (108)'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 4. Trusted Emergency Contacts Screen (Search + Add/Select/Delete)
class EmergencyContactsScreen extends StatefulWidget {
  const EmergencyContactsScreen({super.key});

  @override
  State<EmergencyContactsScreen> createState() => _EmergencyContactsScreenState();
}

class _EmergencyContactsScreenState extends State<EmergencyContactsScreen> {
  final _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _showAddContactDialog(BuildContext context, PassengerController ctrl) async {
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    String? err;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => AlertDialog(
          title: const Text('Add Emergency Contact'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Contact Name'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: phoneCtrl,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(
                  labelText: '10-digit Mobile Number',
                  errorText: err,
                  errorMaxLines: 2,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                final res = await ctrl.addEmergencyContact(nameCtrl.text, phoneCtrl.text);
                if (res == null) {
                  if (ctx.mounted) Navigator.pop(ctx);
                } else {
                  setModal(() => err = res);
                }
              },
              child: const Text('Save Contact'),
            ),
          ],
        ),
      ),
    );
    nameCtrl.dispose();
    phoneCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = context.watch<PassengerController>();
    final p = ctrl.profile;
    final list = <Map<String, String>>[
      ...(p?.emergencyContacts ?? []),
    ];
    if (list.isEmpty && (p?.emergencyContactPhone ?? '').isNotEmpty) {
      list.add({
        'name': p!.emergencyContactName.isNotEmpty ? p.emergencyContactName : 'Primary SOS Contact',
        'phone': p.emergencyContactPhone,
      });
    }
    final filtered = list.where((c) {
      if (_query.trim().isEmpty) return true;
      final q = _query.trim().toLowerCase();
      return (c['name'] ?? '').toLowerCase().contains(q) ||
          (c['phone'] ?? '').toLowerCase().contains(q);
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Emergency Contacts'),
        actions: [
          HelpPillButton(
            onPressed: () => showGoTurantHelpSheet(
              context: context,
              supportEmail: ctrl.supportEmail,
              supportPhone: ctrl.supportPhone,
              officeAddress: ctrl.officeAddress,
              sourceScreen: 'passenger_emergency_contacts',
              onSubmitTicket: ctrl.submitSupportTicket,
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppTheme.primaryYellow,
        foregroundColor: AppTheme.charcoal,
        onPressed: () => _showAddContactDialog(context, ctrl),
        icon: const Icon(Icons.person_add),
        label: const Text('Add Contact', style: TextStyle(fontWeight: FontWeight.w800)),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _searchCtrl,
            onChanged: (v) => setState(() => _query = v),
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              hintText: 'Search contacts',
              suffixIcon: _query.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () {
                        _searchCtrl.clear();
                        setState(() => _query = '');
                      },
                    )
                  : null,
            ),
          ),
          const SizedBox(height: 14),
          const Text('Trusted emergency contacts',
              style: TextStyle(fontWeight: FontWeight.w700, color: AppTheme.mutedText)),
          const SizedBox(height: 8),
          if (filtered.isEmpty)
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: AppTheme.primaryYellow.withAlpha(28),
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Text(
                'No emergency contacts added yet. Tap "Add Contact" below so you can share ride details in 1 tap during emergencies.',
                style: TextStyle(fontSize: 13),
              ),
            )
          else
            for (int i = 0; i < filtered.length; i++)
              Card(
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: AppTheme.primaryYellow.withAlpha(65),
                    child: Text(
                      (filtered[i]['name'] ?? 'E').isNotEmpty
                          ? filtered[i]['name']![0].toUpperCase()
                          : 'E',
                      style: const TextStyle(fontWeight: FontWeight.w900, color: AppTheme.charcoal),
                    ),
                  ),
                  title: Text(filtered[i]['name'] ?? '', style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Text('+91 ${filtered[i]['phone'] ?? ''}'),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline, color: AppTheme.dangerRed),
                    onPressed: () {
                      final raw = p?.emergencyContacts ?? [];
                      final idx = raw.indexWhere(
                        (e) =>
                            e['phone'] == filtered[i]['phone'] &&
                            e['name'] == filtered[i]['name'],
                      );
                      ctrl.removeEmergencyContact(idx >= 0 ? idx : i);
                    },
                  ),
                ),
              ),
        ],
      ),
    );
  }
}

/// 5. Rapido-style Refer Friends Screen + Copy Code + T&Cs + Searchable FAQs
class ReferFriendsScreen extends StatelessWidget {
  const ReferFriendsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final ctrl = context.watch<PassengerController>();
    final code = ctrl.profile?.referralCode ?? 'GT50';
    final bonus = ctrl.referralBonusAmount;
    final reqRides = ctrl.referralRequiredRides;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Refer Friends'),
        actions: [
          TextButton.icon(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const ReferFaqsScreen()),
            ),
            icon: const Icon(Icons.help_outline, size: 17),
            label: const Text('FAQs', style: TextStyle(fontWeight: FontWeight.w800)),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF0F766E), Color(0xFF115E59)],
              ),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Earn up to ₹$bonus per friend you invite to GoTurant',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 14),
                InkWell(
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: code));
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Referral code $code copied!')),
                    );
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: Colors.black26,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.white30),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          code,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w900,
                            fontSize: 16,
                            letterSpacing: 1.2,
                          ),
                        ),
                        const SizedBox(width: 10),
                        const Icon(Icons.copy, color: Colors.white, size: 17),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              const Text('HOW IT WORKS?',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900, color: AppTheme.mutedText)),
              const Spacer(),
              TextButton(
                onPressed: () {
                  showDialog<void>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('Referral T&Cs'),
                      content: Text(
                        'Your friend must enter code $code during signup. Once they complete $reqRides ride(s), both accounts automatically receive ₹$bonus reward.',
                      ),
                      actions: [
                        ElevatedButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK')),
                      ],
                    ),
                  );
                },
                child: const Text('T&Cs'),
              ),
            ],
          ),
          Card(
            child: ListTile(
              title: Text(
                'Your friend completes $reqRides ride${reqRides == 1 ? '' : 's'}',
                style: const TextStyle(fontWeight: FontWeight.w900),
              ),
              subtitle: const Text('Automatically credited upon trip completion'),
              trailing: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: AppTheme.ecoGreen.withAlpha(28),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '₹$bonus',
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 16,
                    color: AppTheme.ecoGreen,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 22),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () {
                final msg = Uri.encodeComponent(
                  'Join GoTurant for fast & affordable E-Rickshaw, Auto, Bike & Cab rides! Use my referral code $code when signing up (get ₹$bonus reward after $reqRides rides)!\n\nDownload / Book: https://goturant.dpdns.org/?ref=$code',
                );
                launchUrl(Uri.parse('https://wa.me/?text=$msg'),
                    mode: LaunchMode.externalApplication);
              },
              icon: const Icon(Icons.share),
              label: const Text('Refer Now via WhatsApp'),
            ),
          ),
        ],
      ),
    );
  }
}

class ReferFaqsScreen extends StatefulWidget {
  const ReferFaqsScreen({super.key});

  @override
  State<ReferFaqsScreen> createState() => _ReferFaqsScreenState();
}

class _ReferFaqsScreenState extends State<ReferFaqsScreen> {
  final Set<int> _helpfulIndices = {};

  static const _faqs = [
    (
      'How do I refer a friend to GoTurant?',
      'Share your unique referral code from the Refer Friends screen. When your friend enters it during profile setup and completes their first ride(s), rewards credit automatically.',
    ),
    (
      'When do I receive GoTurant Coins or Referral Bonus?',
      'Every completed ride automatically awards +2 GoTurant Coins to your profile. Referral bonuses are credited automatically right when your referred friend finishes the required completed ride.',
    ),
    (
      'How can I track my referral credits?',
      'Open Profile → Payment & Wallet → Show Passbook to inspect every credited bonus and wallet transaction.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final ctrl = context.watch<PassengerController>();
    return Scaffold(
      appBar: AppBar(
        title: const Text('FAQs'),
        actions: [
          HelpPillButton(
            onPressed: () => showGoTurantHelpSheet(
              context: context,
              supportEmail: ctrl.supportEmail,
              supportPhone: ctrl.supportPhone,
              officeAddress: ctrl.officeAddress,
              sourceScreen: 'passenger_faqs',
              onSubmitTicket: ctrl.submitSupportTicket,
            ),
          ),
        ],
      ),
      body: ListView.builder(
        padding: const EdgeInsets.all(14),
        itemCount: _faqs.length,
        itemBuilder: (_, idx) {
          final item = _faqs[idx];
          return Card(
            child: ExpansionTile(
              title: Text(item.$1, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(item.$2, style: const TextStyle(fontSize: 13, height: 1.45)),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          const Text('Was this helpful?',
                              style: TextStyle(fontSize: 12, color: AppTheme.mutedText)),
                          const Spacer(),
                          IconButton(
                            icon: Icon(
                              Icons.thumb_up_alt_outlined,
                              size: 18,
                              color: _helpfulIndices.contains(idx) ? AppTheme.ecoGreen : null,
                            ),
                            onPressed: () {
                              setState(() => _helpfulIndices.add(idx));
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Thanks for your feedback!')),
                              );
                            },
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// 6. Rapido-style Power Pass Screen (Real 30-day 15% Discount Pass)
class PowerPassDetailScreen extends StatefulWidget {
  final VoidCallback onBookRide;

  const PowerPassDetailScreen({super.key, required this.onBookRide});

  @override
  State<PowerPassDetailScreen> createState() => _PowerPassDetailScreenState();
}

class _PowerPassDetailScreenState extends State<PowerPassDetailScreen> {
  int _selectedTab = 0; // 0: Bike, 1: Auto, 2: E-Rickshaw
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final ctrl = context.watch<PassengerController>();
    final p = ctrl.profile;
    final hasPass = p?.hasActivePowerPass == true;
    final completedCount = ctrl.rideHistory.where((r) => r['status'] == 'completed').length;
    final progress = (completedCount.clamp(0, 1)).toDouble();

    final cats = [
      (VehicleCategory.bike, 'Bike'),
      (VehicleCategory.auto, 'Auto'),
      (VehicleCategory.eRickshaw, 'E-Rickshaw'),
    ];
    final currentCat = cats[_selectedTab];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Power Pass'),
        actions: [
          HelpPillButton(
            onPressed: () => showGoTurantHelpSheet(
              context: context,
              supportEmail: ctrl.supportEmail,
              supportPhone: ctrl.supportPhone,
              officeAddress: ctrl.officeAddress,
              sourceScreen: 'passenger_power_pass',
              onSubmitTicket: ctrl.submitSupportTicket,
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF1E3A8A), Color(0xFF0F172A)],
              ),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  hasPass
                      ? 'GoTurant Power Pass ACTIVE ✓'
                      : 'Save 15% on local rides with Power Pass!',
                  style: const TextStyle(
                    color: AppTheme.primaryYellow,
                    fontSize: 19,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  hasPass && p?.powerPassExpiry != null
                      ? 'Valid until ${p!.powerPassExpiry!.toLocal().toString().substring(0, 10)} across Bike, Auto & E-Rickshaw.'
                      : 'Flat 15% OFF automatically applied on every Bike, Auto & E-Rickshaw ride for 30 days at just ₹99.',
                  style: const TextStyle(color: Colors.white70, fontSize: 13),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              for (int i = 0; i < cats.length; i++)
                Expanded(
                  child: InkWell(
                    onTap: () => setState(() => _selectedTab = i),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(
                        border: Border(
                          bottom: BorderSide(
                            color: _selectedTab == i
                                ? (ctrl.isDark ? AppTheme.primaryYellow : AppTheme.charcoal)
                                : Colors.transparent,
                            width: 3,
                          ),
                        ),
                      ),
                      child: Center(
                        child: Text(
                          cats[i].$2,
                          style: TextStyle(
                            fontWeight: _selectedTab == i ? FontWeight.w900 : FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 20),
          Center(child: VehicleArt3D(category: currentCat.$1, width: 110, height: 76)),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: hasPass ? 1.0 : progress,
              minHeight: 10,
              backgroundColor: const Color(0xFFE5E7EB),
              color: AppTheme.primaryYellow,
            ),
          ),
          const SizedBox(height: 6),
          const Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('0', style: TextStyle(fontWeight: FontWeight.w800)),
              Text('1 Ride Milestone', style: TextStyle(fontWeight: FontWeight.w800)),
            ],
          ),
          const SizedBox(height: 18),
          if (!hasPass) ...[
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _busy
                    ? null
                    : () async {
                        setState(() => _busy = true);
                        final res = await ctrl.createOnlinePaymentOrder(
                          amount: 99,
                          purpose: 'power_pass_purchase',
                        );
                        if (!context.mounted) return;
                        setState(() => _busy = false);
                        if (res.error != null) {
                          ScaffoldMessenger.of(context)
                              .showSnackBar(SnackBar(content: Text(res.error!)));
                          return;
                        }
                        if (res.paymentUrl != null) {
                          await InAppPaymentScreen.open(
                            context,
                            paymentUrl: res.paymentUrl!,
                            title: 'GoTurant Power Pass • ₹99',
                          );
                          if (res.orderRef != null && res.orderRef!.isNotEmpty) {
                            await ctrl.verifyPaymentOrder(orderRef: res.orderRef);
                          }
                          await ctrl.autoVerifyPendingPayments();
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  ctrl.profile?.hasActivePowerPass == true
                                      ? 'Power Pass activated for 30 days!'
                                      : 'Payment synced — pull down or tap refresh if still pending.',
                                ),
                              ),
                            );
                          }
                        }
                      },
                child: Text(_busy ? 'Opening Checkout...' : 'Activate 30-Day Power Pass • ₹99 (UPI)'),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: _busy
                    ? null
                    : () async {
                        setState(() => _busy = true);
                        final err = await ctrl.activatePowerPassWithWallet(price: 99);
                        if (!context.mounted) return;
                        setState(() => _busy = false);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(err ?? 'Power Pass activated for 30 days via Wallet!'),
                          ),
                        );
                      },
                child: Text('Pay ₹99 from Wallet (Bal: ₹${p?.walletBalance ?? 0})'),
              ),
            ),
          ],
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed: () {
                ctrl.setBookingType('ride');
                ctrl.selectCategory(currentCat.$1);
                Navigator.pop(context);
                widget.onBookRide();
              },
              child: const Text('Continue to Book Ride →'),
            ),
          ),
        ],
      ),
    );
  }
}

/// 7. Rapido-style GoTurant Coins Screen (1 Coin = ₹1 + Always use Coins toggle + History)
class CoinsScreen extends StatelessWidget {
  const CoinsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final ctrl = context.watch<PassengerController>();
    final p = ctrl.profile;
    final coins = p?.coins ?? 0;
    final alwaysUse = p?.alwaysUseCoins == true;
    final coinTrips = ctrl.rideHistory
        .where((r) => (r['status'] == 'completed') || ((r['coins_used'] as num? ?? 0) > 0))
        .take(15)
        .toList();

    return Scaffold(
      appBar: AppBar(title: const Text('GoTurant Coins')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: ctrl.isDark
                    ? const [Color(0xFF27272A), Color(0xFF18181B)]
                    : const [Color(0xFFFEF9C3), Color(0xFFFFFBEB)],
              ),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppTheme.primaryYellowDark),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Use GoTurant Coins & get discounts on rides!',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 10),
                const Row(
                  children: [
                    Icon(Icons.monetization_on, color: AppTheme.primaryYellowDark, size: 20),
                    SizedBox(width: 8),
                    Text('1 Coin equals ₹1 (Up to ₹15 off per trip)',
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                  ],
                ),
                const SizedBox(height: 6),
                const Row(
                  children: [
                    Icon(Icons.local_offer_outlined, color: AppTheme.ecoGreen, size: 20),
                    SizedBox(width: 8),
                    Text('Works alongside Promo Coupons • +2 Coins per ride',
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('GoTurant Coin Balance',
                          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                      Row(
                        children: [
                          Text(
                            '$coins',
                            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 22),
                          ),
                          const SizedBox(width: 6),
                          const Icon(Icons.monetization_on, color: AppTheme.primaryYellowDark),
                        ],
                      ),
                    ],
                  ),
                  const Divider(height: 20),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Always use GoTurant Coins',
                        style: TextStyle(fontWeight: FontWeight.w800)),
                    subtitle: const Text(
                      'Automatically apply Coin discount when booking your rides',
                      style: TextStyle(fontSize: 12),
                    ),
                    value: alwaysUse,
                    onChanged: (v) => ctrl.toggleAlwaysUseCoins(v),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          const Text('COIN TRANSACTIONS',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: AppTheme.mutedText)),
          const SizedBox(height: 8),
          if (coinTrips.isEmpty)
            const Card(
              child: ListTile(
                title: Text('No coin activity yet'),
                subtitle: Text('Complete your first ride to automatically earn +2 GoTurant Coins!'),
              ),
            )
          else
            for (final r in coinTrips)
              Card(
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: ((r['coins_used'] as num? ?? 0) > 0)
                        ? AppTheme.accentBlue.withAlpha(30)
                        : AppTheme.ecoGreen.withAlpha(30),
                    child: Icon(
                      Icons.monetization_on,
                      color: ((r['coins_used'] as num? ?? 0) > 0)
                          ? AppTheme.accentBlue
                          : AppTheme.ecoGreen,
                    ),
                  ),
                  title: Text('Ride ${r['ride_code']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Text('${r['pickup_name']} → ${r['drop_name']}', maxLines: 1, overflow: TextOverflow.ellipsis),
                  trailing: Text(
                    ((r['coins_used'] as num? ?? 0) > 0)
                        ? '-${r['coins_used']} Coins'
                        : '+2 Coins',
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      color: ((r['coins_used'] as num? ?? 0) > 0)
                          ? AppTheme.accentBlue
                          : AppTheme.ecoGreen,
                    ),
                  ),
                ),
              ),
        ],
      ),
    );
  }
}

/// 8. Notifications Inbox Screen (from Admin Broadcasts)
class NotificationsInboxScreen extends StatelessWidget {
  const NotificationsInboxScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final ctrl = context.watch<PassengerController>();
    final items = ctrl.notifications;
    return Scaffold(
      appBar: AppBar(title: const Text('Notifications')),
      body: RefreshIndicator(
        onRefresh: ctrl.loadNotifications,
        child: items.isEmpty
            ? ListView(
                children: const [
                  SizedBox(height: 120),
                  Center(child: Icon(Icons.notifications_none, size: 48, color: AppTheme.mutedText)),
                  SizedBox(height: 8),
                  Center(child: Text('No notifications yet.')),
                ],
              )
            : ListView.builder(
                padding: const EdgeInsets.all(14),
                itemCount: items.length,
                itemBuilder: (_, idx) {
                  final n = items[idx];
                  return Card(
                    child: ListTile(
                      leading: const CircleAvatar(
                        backgroundColor: AppTheme.primaryYellow,
                        child: Icon(Icons.notifications_active, color: AppTheme.charcoal),
                      ),
                      title: Text((n['title'] ?? 'GoTurant Update').toString(),
                          style: const TextStyle(fontWeight: FontWeight.w800)),
                      subtitle: Text((n['body'] ?? '').toString()),
                    ),
                  );
                },
              ),
      ),
    );
  }
}
