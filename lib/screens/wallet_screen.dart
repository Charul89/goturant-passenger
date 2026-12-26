import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/theme/app_theme.dart';
import '../state/passenger_controller.dart';
import '../widgets/help_pill_button.dart';
import '../widgets/in_app_payment_sheet.dart';

class WalletScreen extends StatefulWidget {
  const WalletScreen({super.key});

  @override
  State<WalletScreen> createState() => _WalletScreenState();
}

class _WalletScreenState extends State<WalletScreen> {
  final _customAmountCtrl = TextEditingController();
  String? _amountError;
  bool _verifying = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final credited =
          await context.read<PassengerController>().autoVerifyPendingPayments();
      if (credited > 0 && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Payment verified automatically! Wallet balance credited.'),
          ),
        );
      }
    });
  }

  @override
  void dispose() {
    _customAmountCtrl.dispose();
    super.dispose();
  }

  Future<void> _addAmount(int amount) async {
    if (amount < 10 || amount > 10000) {
      setState(() {
        _amountError = 'Enter amount between ₹10 and ₹10,000.';
      });
      return;
    }
    setState(() => _amountError = null);
    final ctrl = context.read<PassengerController>();
    final res = await ctrl.createOnlinePaymentOrder(
      amount: amount,
      purpose: 'passenger_wallet_topup',
    );
    if (!mounted) return;
    if (res.error != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(res.error!)),
      );
      return;
    }
    if (res.paymentUrl != null) {
      await InAppPaymentScreen.open(
        context,
        paymentUrl: res.paymentUrl!,
        title: 'Add ₹$amount to Wallet',
      );
      if (mounted) {
        await _verifyLastOrder();
      }
    }
  }

  Future<void> _verifyLastOrder() async {
    setState(() => _verifying = true);
    final ctrl = context.read<PassengerController>();
    final credited = await ctrl.autoVerifyPendingPayments();
    final paid = credited > 0 || await ctrl.verifyPaymentOrder();
    if (!mounted) return;
    setState(() => _verifying = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          paid
              ? 'Payment verified! Wallet balance credited.'
              : 'Payment still pending verification at gateway.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = context.watch<PassengerController>();
    final balance = ctrl.profile?.walletBalance ?? 0;

    return RefreshIndicator(
      onRefresh: ctrl.refreshHistoryAndWallet,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Wallet & Payments',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
                ),
              ),
              HelpPillButton(
                onPressed: () => showGoTurantHelpSheet(
                  context: context,
                  supportEmail: ctrl.supportEmail,
                  supportPhone: ctrl.supportPhone,
                  officeAddress: ctrl.officeAddress,
                  sourceScreen: 'passenger_wallet',
                  onSubmitTicket: ctrl.submitSupportTicket,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: ctrl.isDark ? AppTheme.darkCard : AppTheme.charcoal,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: AppTheme.primaryYellow.withAlpha(ctrl.isDark ? 140 : 40),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'GoTurant Wallet Balance',
                  style: TextStyle(color: Colors.white70, fontSize: 13),
                ),
                const SizedBox(height: 6),
                Text(
                  '₹$balance',
                  style: const TextStyle(
                    color: AppTheme.primaryYellow,
                    fontSize: 34,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final amt in [100, 200, 500])
                      ElevatedButton(
                        onPressed: () => _addAmount(amt),
                        child: Text('+ ₹$amt'),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                const Text(
                  'Custom Amount (Min ₹10 – Max ₹10,000)',
                  style: TextStyle(
                      color: Colors.white70,
                      fontSize: 12,
                      fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _customAmountCtrl,
                        keyboardType: TextInputType.number,
                        style: const TextStyle(
                            color: AppTheme.charcoal,
                            fontWeight: FontWeight.w800),
                        decoration: InputDecoration(
                          prefixText: '₹ ',
                          prefixStyle: const TextStyle(
                            color: AppTheme.charcoal,
                            fontWeight: FontWeight.w900,
                            fontSize: 16,
                          ),
                          hintText: 'e.g. 150',
                          hintStyle: const TextStyle(
                            color: Colors.black38,
                            fontWeight: FontWeight.w500,
                          ),
                          fillColor: Colors.white,
                          errorText: _amountError,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      onPressed: () {
                        final parsed =
                            int.tryParse(_customAmountCtrl.text.trim()) ?? 0;
                        _addAmount(parsed);
                      },
                      child: const Text('Add Money'),
                    ),
                  ],
                ),
                if (ctrl.activePaymentGateway == 'manual') ...[
                  const SizedBox(height: 10),
                  const Text(
                    'Pay securely via UPI, Cards, or NetBanking to add money anytime, or pay Captains directly in cash.',
                    style: TextStyle(color: Colors.amberAccent, fontSize: 11),
                  ),
                ],
                if (ctrl.lastPaymentOrderRef.isNotEmpty || ctrl.pendingOnlinePayments.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: AppTheme.primaryYellow),
                      ),
                      onPressed: _verifying ? null : _verifyLastOrder,
                      icon: const Icon(Icons.verified_outlined, size: 17),
                      label: Text(_verifying
                          ? 'Checking Status...'
                          : 'Verify Latest Payment Status (${ctrl.pendingOnlinePayments.isNotEmpty ? ctrl.pendingOnlinePayments.length : 1})'),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 18),
          const Text(
            'Wallet Transactions',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          if (ctrl.walletTxns.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text('No wallet transactions yet.'),
              ),
            )
          else
            for (final tx in ctrl.walletTxns)
              Card(
                child: ListTile(
                  leading: Icon(
                    tx['tx_type'] == 'credit'
                        ? Icons.arrow_downward
                        : Icons.arrow_upward,
                    color: tx['tx_type'] == 'credit'
                        ? AppTheme.ecoGreen
                        : AppTheme.dangerRed,
                  ),
                  title: Text((tx['title'] ?? '').toString(),
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  trailing: Text(
                    '${tx['tx_type'] == 'credit' ? '+' : '-'}₹${tx['amount']}',
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      color: tx['tx_type'] == 'credit'
                          ? AppTheme.ecoGreen
                          : AppTheme.dangerRed,
                    ),
                  ),
                ),
              ),
        ],
      ),
    );
  }
}
