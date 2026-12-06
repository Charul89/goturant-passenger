import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/theme/app_theme.dart';

class HelpPillButton extends StatelessWidget {
  final VoidCallback onPressed;

  const HelpPillButton({super.key, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: OutlinedButton.icon(
        style: OutlinedButton.styleFrom(
          foregroundColor: isDark ? Colors.white : const Color(0xFF111827),
          side: BorderSide(
            color: isDark ? Colors.white24 : const Color(0xFFD1D5DB),
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          minimumSize: const Size(0, 34),
        ),
        onPressed: onPressed,
        icon: const Icon(Icons.headset_mic_outlined, size: 16),
        label: const Text(
          'Help',
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
        ),
      ),
    );
  }
}

Future<void> showGoTurantHelpSheet({
  required BuildContext context,
  required String supportEmail,
  required String supportPhone,
  required String officeAddress,
  String? rideCode,
  String? sourceScreen,
  required Future<String?> Function({
    required String subject,
    required String message,
    String? rideCode,
    String? sourceScreen,
  }) onSubmitTicket,
}) async {
  final descCtrl = TextEditingController();
  final topics = [
    if (rideCode != null && rideCode.isNotEmpty) 'Issue with Ride #$rideCode',
    'Fare / Payment Verification',
    'Wallet / Refund Query',
    'Captain / Safety Issue',
    'App / General Support',
  ];
  String selectedTopic = topics.first;
  bool sending = false;

  await showModalBottomSheet(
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
              Row(
                children: [
                  const Icon(Icons.headset_mic, color: AppTheme.accentBlue),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      rideCode != null && rideCode.isNotEmpty
                          ? 'Help for Order #$rideCode'
                          : 'GoTurant 24x7 Support & Contact',
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'GoTurant Office Contact',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                        color: Color(0xFF111827),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => launchUrl(
                              Uri(scheme: 'tel', path: supportPhone),
                              mode: LaunchMode.externalApplication,
                            ),
                            icon: const Icon(Icons.call, size: 15, color: AppTheme.ecoGreen),
                            label: Text(
                              supportPhone,
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => launchUrl(
                              Uri(scheme: 'mailto', path: supportEmail),
                              mode: LaunchMode.externalApplication,
                            ),
                            icon: const Icon(Icons.email_outlined, size: 15, color: AppTheme.accentBlue),
                            label: Text(
                              supportEmail,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      officeAddress,
                      style: const TextStyle(fontSize: 11, color: AppTheme.mutedText),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Select Issue Topic',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final t in topics)
                    ChoiceChip(
                      label: Text(t, style: const TextStyle(fontSize: 11)),
                      selected: selectedTopic == t,
                      onSelected: (_) => setModal(() => selectedTopic = t),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: descCtrl,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Describe your issue (Hindi / English)',
                  hintText: 'Write details here...',
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: sending
                      ? null
                      : () async {
                          final msg = descCtrl.text.trim();
                          if (msg.isEmpty) return;
                          setModal(() => sending = true);
                          final err = await onSubmitTicket(
                            subject: selectedTopic,
                            message: msg,
                            rideCode: rideCode,
                            sourceScreen: sourceScreen,
                          );
                          if (!ctx.mounted) return;
                          setModal(() => sending = false);
                          Navigator.pop(ctx);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                err ?? 'Support ticket submitted! Team will contact you shortly.',
                              ),
                            ),
                          );
                        },
                  icon: const Icon(Icons.send),
                  label: Text(sending ? 'Submitting...' : 'Submit Support Ticket'),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  descCtrl.dispose();
}
