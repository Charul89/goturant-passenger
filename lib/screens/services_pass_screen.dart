import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/theme/app_theme.dart';
import '../models/passenger_models.dart';
import '../state/passenger_controller.dart';
import '../widgets/in_app_payment_sheet.dart';
import '../widgets/vehicle_art.dart';

/// Rapido-style 3D All Services & Power Pass screen matching goturant_web.
class ServicesPassScreen extends StatelessWidget {
  final VoidCallback onGoToRide;

  const ServicesPassScreen({super.key, required this.onGoToRide});

  @override
  Widget build(BuildContext context) {
    final ctrl = context.watch<PassengerController>();
    final coins = ctrl.profile?.coins ?? 0;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Our Services',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
        ),
        Container(
          margin: const EdgeInsets.only(top: 4, bottom: 14),
          width: 44,
          height: 4,
          decoration: BoxDecoration(
            color: AppTheme.primaryYellow,
            borderRadius: BorderRadius.circular(99),
          ),
        ),
        _ServiceTile(
          title: 'Shared E-Rickshaw',
          subtitle: 'Save 35% on daily local rides',
          category: VehicleCategory.eRickshaw,
          badge: 'POPULAR',
          onTap: () {
            ctrl.selectCategory(VehicleCategory.eRickshaw);
            ctrl.setSharedERickshaw(true);
            onGoToRide();
          },
        ),
        _ServiceTile(
          title: 'Private E-Rickshaw',
          subtitle: 'Full seat comfort for family & bags',
          category: VehicleCategory.eRickshaw,
          onTap: () {
            ctrl.selectCategory(VehicleCategory.eRickshaw);
            ctrl.setSharedERickshaw(false);
            onGoToRide();
          },
        ),
        _ServiceTile(
          title: 'Auto Rickshaw',
          subtitle: 'Everyday autos, made easy',
          category: VehicleCategory.auto,
          onTap: () {
            ctrl.selectCategory(VehicleCategory.auto);
            onGoToRide();
          },
        ),
        _ServiceTile(
          title: 'Bike-Taxi',
          subtitle: 'Beat traffic, ride quicker',
          category: VehicleCategory.bike,
          onTap: () {
            ctrl.selectCategory(VehicleCategory.bike);
            onGoToRide();
          },
        ),
        _ServiceTile(
          title: 'Cab Non-AC (Without AC)',
          subtitle: 'Budget 4-seater Hatchback • Lowest cab fare',
          category: VehicleCategory.cabNonAc,
          onTap: () {
            ctrl.setBookingType('ride');
            ctrl.selectCategory(VehicleCategory.cabNonAc);
            onGoToRide();
          },
        ),
        _ServiceTile(
          title: 'Cab AC (Hatchback / Sedan)',
          subtitle: 'Cool AC cab for every journey & long outstation trips',
          category: VehicleCategory.cab,
          badge: 'AC',
          onTap: () {
            ctrl.setBookingType('ride');
            ctrl.selectCategory(VehicleCategory.cab);
            onGoToRide();
          },
        ),
        _ServiceTile(
          title: 'Cab SUV (6-7 Seater AC)',
          subtitle: 'Spacious Ertiga / Innova for families & extra luggage',
          category: VehicleCategory.cabSuv,
          badge: 'SUV',
          onTap: () {
            ctrl.setBookingType('ride');
            ctrl.selectCategory(VehicleCategory.cabSuv);
            onGoToRide();
          },
        ),
        _ServiceTile(
          title: 'Parcel Delivery (Bike • Auto • E-Rickshaw)',
          subtitle: 'Send small (5 kg), medium (25 kg) & large boxes (50 kg) with live GPS tracking',
          category: VehicleCategory.bike,
          artOverride: const ParcelBoxArt3D(width: 88, height: 60),
          badge: 'NEW',
          onTap: () {
            ctrl.setBookingType('parcel');
            ctrl.selectCategory(VehicleCategory.bike);
            onGoToRide();
          },
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: AppTheme.accentBlue,
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: AppTheme.accentBlue.withAlpha(60),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.confirmation_number, color: AppTheme.primaryYellow),
                  SizedBox(width: 8),
                  Text(
                    'GoTurant Power Pass',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              const Text(
                'Flat 20% OFF on daily E-Rickshaw & Auto commutes for 30 days at just ₹99.',
                style: TextStyle(color: Colors.white70, fontSize: 13),
              ),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: () async {
                  final res = await ctrl.createOnlinePaymentOrder(
                    amount: 99,
                    purpose: 'passenger_wallet_topup',
                  );
                  if (res.error != null) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context)
                          .showSnackBar(SnackBar(content: Text(res.error!)));
                    }
                    return;
                  }
                  if (res.paymentUrl != null && context.mounted) {
                    await InAppPaymentScreen.open(
                      context,
                      paymentUrl: res.paymentUrl!,
                      title: 'GoTurant Power Pass • ₹99',
                    );
                    if (context.mounted) {
                      await ctrl.autoVerifyPendingPayments();
                    }
                  }
                },
                child: const Text('Buy Power Pass • ₹99'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Card(
          child: ListTile(
            leading: const CircleAvatar(
              backgroundColor: AppTheme.primaryYellow,
              child: Icon(Icons.monetization_on, color: AppTheme.charcoal),
            ),
            title: const Text('GoTurant Loyalty Coins',
                style: TextStyle(fontWeight: FontWeight.w800)),
            subtitle: const Text('Earn coins on every completed ride'),
            trailing: Text(
              '$coins Coins',
              style: const TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 16,
                  color: AppTheme.ecoGreen),
            ),
          ),
        ),
      ],
    );
  }
}

class _ServiceTile extends StatelessWidget {
  final String title;
  final String subtitle;
  final VehicleCategory category;
  final Widget? artOverride;
  final String? badge;
  final VoidCallback onTap;

  const _ServiceTile({
    required this.title,
    required this.subtitle,
    required this.category,
    this.artOverride,
    this.badge,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        decoration: BoxDecoration(
          color: isDark ? AppTheme.darkCard : const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isDark
                ? AppTheme.primaryYellow.withAlpha(70)
                : const Color(0xFFE2E8F0),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withAlpha(isDark ? 55 : 10),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          title,
                          style: const TextStyle(
                              fontWeight: FontWeight.w900, fontSize: 17),
                        ),
                      ),
                      if (badge != null) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: AppTheme.ecoGreen.withAlpha(30),
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Text(
                            badge!,
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w900,
                              color: AppTheme.ecoGreen,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: const TextStyle(
                        fontSize: 13, color: AppTheme.mutedText),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            artOverride ?? VehicleArt3D(category: category, width: 88, height: 60),
          ],
        ),
      ),
    );
  }
}
