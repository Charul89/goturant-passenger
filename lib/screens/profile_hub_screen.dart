import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/theme/app_theme.dart';
import '../services/native_bridge_service.dart';
import '../services/permission_service.dart';
import '../state/passenger_controller.dart';
import '../widgets/help_pill_button.dart';
import 'order_details_screen.dart';

class ProfileHubScreen extends StatelessWidget {
  final VoidCallback onOpenWallet;
  final VoidCallback onOpenServices;

  const ProfileHubScreen({
    super.key,
    required this.onOpenWallet,
    required this.onOpenServices,
  });

  @override
  Widget build(BuildContext context) {
    final ctrl = context.watch<PassengerController>();
    final p = ctrl.profile;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Profile',
          style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900),
        ),
        const SizedBox(height: 12),

        // User Card + Rating (Rapido-style)
        Card(
          child: Column(
            children: [
              ListTile(
                leading: const CircleAvatar(
                  backgroundColor: AppTheme.primaryYellow,
                  child: Icon(Icons.person, color: AppTheme.charcoal),
                ),
                title: Text(
                  p?.fullName ?? 'Passenger',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                subtitle: Text(p?.phone ?? ''),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const _SettingsScreen()),
                ),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.star, color: AppTheme.primaryYellowDark),
                title: Text(
                  '${(p?.rating ?? 5.0).toStringAsFixed(2)}  My Rating',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                trailing: const Icon(Icons.chevron_right),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),

        _MenuRow(
          icon: Icons.help_outline,
          title: 'Help',
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const _HelpSupportScreen()),
          ),
        ),
        _MenuRow(
          icon: Icons.rate_review_outlined,
          title: 'Share App Feedback',
          subtitle: 'Rate your experience or suggest improvements',
          onTap: () => _showFeedbackSheet(context, ctrl),
        ),
        _MenuRow(
          icon: Icons.account_balance_wallet_outlined,
          title: 'Payment & Wallet',
          onTap: onOpenWallet,
        ),
        _MenuRow(
          icon: Icons.history,
          title: 'My Rides',
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const _MyRidesScreen()),
          ),
        ),
        _MenuRow(
          icon: Icons.verified_user_outlined,
          title: 'Safety & SOS Contacts',
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const _SettingsScreen()),
          ),
        ),
        _MenuRow(
          icon: Icons.card_giftcard,
          title: 'Refer and Earn',
          subtitle:
              'Get ₹${ctrl.referralBonusAmount} after ${ctrl.referralRequiredRides} ride(s) • Code: ${p?.referralCode ?? "GT50"}',
          onTap: () {
            final code = p?.referralCode ?? 'GT50';
            final msg = Uri.encodeComponent(
              'Join GoTurant for affordable E-Rickshaw, Auto, Bike & Cab rides! Use my referral code $code when signing up (₹${ctrl.referralBonusAmount} reward on completing ${ctrl.referralRequiredRides} rides)!\n\nBook Online / Download App: https://goturant.dpdns.org/?ref=$code',
            );
            launchUrl(Uri.parse('https://wa.me/?text=$msg'),
                mode: LaunchMode.externalApplication);
          },
        ),
        _MenuRow(
          icon: Icons.emoji_events_outlined,
          title: 'My Rewards & Coupons',
          onTap: () => _showRewardsDialog(context, ctrl),
        ),
        _MenuRow(
          icon: Icons.confirmation_number_outlined,
          title: 'Power Pass',
          onTap: onOpenServices,
        ),
        _MenuRow(
          icon: Icons.monetization_on_outlined,
          title: 'GoTurant Coins (${p?.coins ?? 0})',
          onTap: onOpenServices,
        ),
        _MenuRow(
          icon: Icons.shield_outlined,
          title: 'Claims',
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => const _HelpSupportScreen(initialTopic: 'Claims & Trip Insurance'),
            ),
          ),
        ),
        _MenuRow(
          icon: Icons.support_agent_outlined,
          title: 'Contact Us (${ctrl.supportPhone})',
          subtitle: '${ctrl.supportEmail} • ${ctrl.officeAddress}',
          onTap: () => showGoTurantHelpSheet(
            context: context,
            supportEmail: ctrl.supportEmail,
            supportPhone: ctrl.supportPhone,
            officeAddress: ctrl.officeAddress,
            sourceScreen: 'passenger_profile_contact',
            onSubmitTicket: ctrl.submitSupportTicket,
          ),
        ),
        _MenuRow(
          icon: Icons.settings_outlined,
          title: 'Settings',
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const _SettingsScreen()),
          ),
        ),
      ],
    );
  }

  void _showRewardsDialog(BuildContext context, PassengerController ctrl) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Active Promo Coupons'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (ctrl.availablePromos.isEmpty)
              const Text('No active promo coupons right now.')
            else
              for (final pr in ctrl.availablePromos)
                ListTile(
                  leading: const Icon(Icons.local_offer,
                      color: AppTheme.ecoGreen),
                  title: Text((pr['code'] ?? '').toString(),
                      style: const TextStyle(fontWeight: FontWeight.w900)),
                  subtitle: Text(
                      '${pr['discount_percent']}% OFF up to ₹${pr['max_discount']}'),
                ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
        ],
      ),
    );
  }

  void _showFeedbackSheet(BuildContext context, PassengerController ctrl) {
    int stars = 5;
    final cats = ['Booking & Rides', 'Parcel Delivery', 'App Speed & UI', 'Captain Support', 'Suggestion'];
    String selectedCat = cats.first;
    final commentCtrl = TextEditingController();
    bool submitting = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Padding(
          padding: EdgeInsets.fromLTRB(
            18,
            18,
            18,
            MediaQuery.of(ctx).viewInsets.bottom + 20,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.rate_review, color: AppTheme.primaryYellowDark),
                    SizedBox(width: 8),
                    Text(
                      'Share GoTurant Feedback',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                const Text('Rate your experience',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                Row(
                  children: List.generate(5, (i) {
                    final s = i + 1;
                    return IconButton(
                      onPressed: () => setModal(() => stars = s),
                      icon: Icon(
                        s <= stars ? Icons.star : Icons.star_border,
                        color: AppTheme.primaryYellowDark,
                        size: 30,
                      ),
                    );
                  }),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: cats.map((c) {
                    return ChoiceChip(
                      label: Text(c, style: const TextStyle(fontSize: 11)),
                      selected: selectedCat == c,
                      onSelected: (_) => setModal(() => selectedCat = c),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: commentCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Your Feedback / Suggestion',
                    hintText: 'Tell us what worked well or what we can improve...',
                  ),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: submitting
                        ? null
                        : () async {
                            setModal(() => submitting = true);
                            final err = await ctrl.submitFeedback(
                              stars: stars,
                              category: selectedCat,
                              comment: commentCtrl.text,
                            );
                            if (ctx.mounted) {
                              setModal(() => submitting = false);
                              if (err == null) {
                                Navigator.pop(ctx);
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('Thank you! Feedback submitted to GoTurant.'),
                                    ),
                                  );
                                }
                              } else {
                                ScaffoldMessenger.of(ctx).showSnackBar(
                                  SnackBar(content: Text(err)),
                                );
                              }
                            }
                          },
                    child: Text(submitting ? 'Submitting...' : 'Submit Feedback'),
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

class _MenuRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;

  const _MenuRow({
    required this.icon,
    required this.title,
    this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        ListTile(
          leading: Icon(icon, color: AppTheme.charcoal),
          title: Text(title,
              style:
                  const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
          subtitle: subtitle != null
              ? Text(subtitle!,
                  style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.accentBlue))
              : null,
          trailing: const Icon(Icons.chevron_right, color: AppTheme.mutedText),
          onTap: onTap,
        ),
        const Divider(height: 1),
      ],
    );
  }
}

class _MyRidesScreen extends StatelessWidget {
  const _MyRidesScreen();

  @override
  Widget build(BuildContext context) {
    final ctrl = context.watch<PassengerController>();
    return Scaffold(
      appBar: AppBar(
        title: const Text('My Rides & Orders'),
        actions: [
          HelpPillButton(
            onPressed: () => showGoTurantHelpSheet(
              context: context,
              supportEmail: ctrl.supportEmail,
              supportPhone: ctrl.supportPhone,
              officeAddress: ctrl.officeAddress,
              sourceScreen: 'passenger_my_rides',
              onSubmitTicket: ctrl.submitSupportTicket,
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: ctrl.refreshHistoryAndWallet,
        child: ctrl.rideHistory.isEmpty
            ? const Center(child: Text('No rides booked yet.'))
            : ListView.builder(
                padding: const EdgeInsets.all(14),
                itemCount: ctrl.rideHistory.length,
                itemBuilder: (_, idx) {
                  final r = ctrl.rideHistory[idx];
                  final isParcel = r['booking_type'] == 'parcel';
                  return Card(
                    child: ListTile(
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => OrderDetailsScreen(ride: r),
                        ),
                      ),
                      title: Text(
                        '${isParcel ? '📦 ' : ''}${r['pickup_name']} → ${r['drop_name']}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        '${r['ride_code']} • ${r['distance_km']} km • ${r['status'].toString().toUpperCase()}',
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '₹${r['final_fare']}',
                            style: const TextStyle(
                                fontWeight: FontWeight.w900, fontSize: 16),
                          ),
                          const SizedBox(width: 4),
                          const Icon(Icons.chevron_right, size: 18, color: AppTheme.mutedText),
                        ],
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }
}

class _HelpSupportScreen extends StatefulWidget {
  final String? initialTopic;
  const _HelpSupportScreen({this.initialTopic});

  @override
  State<_HelpSupportScreen> createState() => _HelpSupportScreenState();
}

class _HelpSupportScreenState extends State<_HelpSupportScreen> {
  final _descCtrl = TextEditingController();
  late String _topic;
  bool _sending = false;

  static const _topics = [
    'Ride fare related Issues',
    'Captain and Vehicle related issues',
    'Pass and Payment related Issues',
    'Claims & Trip Insurance',
    'Other Topics',
  ];

  @override
  void initState() {
    super.initState();
    _topic = widget.initialTopic ?? _topics.first;
  }

  @override
  void dispose() {
    _descCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = context.watch<PassengerController>();

    return Scaffold(
      appBar: AppBar(title: const Text('Help & Support Tickets')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('Raise a Support Ticket',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            value: _topics.contains(_topic) ? _topic : _topics.last,
            items: _topics
                .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                .toList(),
            onChanged: (v) {
              if (v != null) setState(() => _topic = v);
            },
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _descCtrl,
            maxLines: 3,
            decoration:
                const InputDecoration(hintText: 'Describe your issue...'),
          ),
          const SizedBox(height: 12),
          ElevatedButton(
            onPressed: _sending
                ? null
                : () async {
                    setState(() => _sending = true);
                    final err = await ctrl.submitSupportTicket(
                      topic: _topic,
                      description: _descCtrl.text,
                    );
                    if (mounted) {
                      setState(() => _sending = false);
                      if (err == null) _descCtrl.clear();
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                            content: Text(
                                err ?? 'Ticket sent to GoTurant Office Admin!')),
                      );
                    }
                  },
            child: Text(_sending ? 'Sending...' : 'Submit Ticket'),
          ),
          const SizedBox(height: 20),
          const Text('Your Tickets',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          for (final t in ctrl.supportTickets)
            Card(
              child: ListTile(
                title: Text((t['topic'] ?? '').toString(),
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(
                    '${t['description']}\n${(t['admin_note'] ?? '').toString().isNotEmpty ? 'Admin: ${t['admin_note']}' : ''}'),
                trailing: Text(
                  t['status'].toString().toUpperCase(),
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: t['status'] == 'resolved'
                        ? AppTheme.ecoGreen
                        : AppTheme.primaryYellowDark,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _SettingsScreen extends StatefulWidget {
  const _SettingsScreen();

  @override
  State<_SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<_SettingsScreen> {
  final _nameCtrl = TextEditingController();
  final _emgNameCtrl = TextEditingController();
  final _emgPhoneCtrl = TextEditingController();
  bool _loaded = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emgNameCtrl.dispose();
    _emgPhoneCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = context.watch<PassengerController>();
    final p = ctrl.profile;
    if (p != null && !_loaded) {
      _nameCtrl.text = p.fullName;
      _emgNameCtrl.text = p.emergencyContactName;
      _emgPhoneCtrl.text = p.emergencyContactPhone;
      _loaded = true;
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Settings & Safety')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('GENERAL',
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.mutedText)),
          const SizedBox(height: 8),
          TextField(
            controller: _nameCtrl,
            decoration: const InputDecoration(labelText: 'Full Name'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _emgNameCtrl,
            decoration: const InputDecoration(labelText: 'SOS Contact Name'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _emgPhoneCtrl,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(labelText: 'SOS Contact Phone'),
          ),
          const SizedBox(height: 12),
          ElevatedButton(
            onPressed: () async {
              final err = await ctrl.saveProfile(
                fullName: _nameCtrl.text,
                gender: p?.gender ?? 'male',
                emergencyName: _emgNameCtrl.text,
                emergencyPhone: _emgPhoneCtrl.text,
              );
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(err ?? 'Profile & SOS updated!')),
                );
              }
            },
            child: const Text('Save Profile & Emergency Contact'),
          ),
          const SizedBox(height: 18),
          const Text('FAVOURITE LOCATIONS',
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.mutedText)),
          const SizedBox(height: 6),
          if (ctrl.favoritePlaces.isEmpty)
            const Text('No favourite locations saved yet.',
                style: TextStyle(color: AppTheme.mutedText, fontSize: 13))
          else
            for (final fav in ctrl.favoritePlaces)
              Card(
                child: ListTile(
                  leading:
                      const Icon(Icons.favorite, color: AppTheme.dangerRed),
                  title: Text(fav.name),
                  subtitle: Text(fav.area, maxLines: 1),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () =>
                        ctrl.toggleFavoritePlace(fav.name, fav.area, fav.point),
                  ),
                ),
              ),
          const SizedBox(height: 16),
          const Text('OTHERS',
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.mutedText)),
          const SizedBox(height: 6),
          ListTile(
            leading: const Icon(Icons.notifications_active_outlined),
            title: const Text('Top Call-Style Ride Alerts'),
            subtitle: const Text(
              'Allow display over other apps for instant background ride alerts',
            ),
            trailing: const Icon(Icons.open_in_new, size: 18),
            onTap: () => NativeBridgeService.requestOverlayPermission(),
          ),
          ListTile(
            leading: const Icon(Icons.info_outline),
            title: const Text('About GoTurant'),
            trailing: Text('v${ctrl.latestVersion}'),
          ),
          ListTile(
            leading: const Icon(Icons.security),
            title: const Text('Check Permissions (Location / Storage)'),
            onTap: AppPermissionService.requestPassengerPermissions,
          ),
          ListTile(
            leading: const Icon(Icons.logout),
            title: const Text('Logout'),
            onTap: () async {
              final confirm = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Logout of GoTurant?'),
                  content: const Text(
                      'Are you sure you want to logout from your Passenger account?'),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('Cancel'),
                    ),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.dangerRed,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('Yes, Logout'),
                    ),
                  ],
                ),
              );
              if (confirm == true) {
                if (context.mounted) Navigator.pop(context);
                await ctrl.logout();
              }
            },
          ),
          ListTile(
            leading: const Icon(Icons.delete_forever, color: AppTheme.dangerRed),
            title: const Text('Delete Account',
                style: TextStyle(color: AppTheme.dangerRed)),
            onTap: () async {
              final ok = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Delete Account?'),
                  content: const Text(
                      'This will permanently remove your GoTurant profile.'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('Cancel')),
                    ElevatedButton(
                        style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.dangerRed,
                            foregroundColor: Colors.white),
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('Delete')),
                  ],
                ),
              );
              if (ok == true) {
                if (context.mounted) Navigator.pop(context);
                await ctrl.deleteMyAccount();
              }
            },
          ),
        ],
      ),
    );
  }
}
