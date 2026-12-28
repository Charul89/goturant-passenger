import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/theme/app_theme.dart';
import '../models/passenger_models.dart';
import '../state/passenger_controller.dart';
import '../widgets/vehicle_art.dart';
import 'place_search_screen.dart';

/// Direct Rapido-style Parcel tab (replaces Wallet in bottom nav; Wallet moves into Profile).
class ParcelTabScreen extends StatelessWidget {
  final VoidCallback onGoToRideBooking;

  const ParcelTabScreen({super.key, required this.onGoToRideBooking});

  Future<void> _openLocationPicker(
    BuildContext context, {
    required bool isPickup,
  }) async {
    final ctrl = context.read<PassengerController>();
    final picked = await Navigator.push<dynamic>(
      context,
      MaterialPageRoute(
        builder: (_) => PlaceSearchScreen(isPickup: isPickup),
      ),
    );
    if (picked == 'pick_on_map') {
      ctrl.setBookingType('parcel');
      if (ctrl.selectedCategory == VehicleCategory.cab ||
          ctrl.selectedCategory == VehicleCategory.cabNonAc ||
          ctrl.selectedCategory == VehicleCategory.cabSuv) {
        ctrl.selectCategory(VehicleCategory.bike);
      }
      onGoToRideBooking();
      return;
    }
    if (!isPickup && (picked != null || ctrl.dropLatLng != null)) {
      ctrl.setBookingType('parcel');
      if (ctrl.selectedCategory == VehicleCategory.cab ||
          ctrl.selectedCategory == VehicleCategory.cabNonAc ||
          ctrl.selectedCategory == VehicleCategory.cabSuv) {
        ctrl.selectCategory(VehicleCategory.bike);
      }
      onGoToRideBooking();
    }
  }

  void _showProhibitedItemsDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: AppTheme.dangerRed),
            SizedBox(width: 8),
            Expanded(child: Text('Prohibited Parcel Items')),
          ],
        ),
        content: const SingleChildScrollView(
          child: Text(
            'GoTurant Captains cannot carry:\n\n'
            '• Illegal goods, narcotics, weapons, explosives or fireworks\n'
            '• High-value cash, gold jewellery, blank cheques or bearer bonds\n'
            '• Live animals, hazardous chemicals or flammable liquids\n'
            '• Unsealed leaking liquids or items heavier than vehicle limit\n\n'
            'Weight Limits: Bike ≤ 5 kg • Auto ≤ 25 kg • E-Rickshaw ≤ 50 kg.',
            style: TextStyle(fontSize: 13, height: 1.45),
          ),
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Understood'),
          ),
        ],
      ),
    );
  }

  void _showParcelTermsDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('GoTurant Parcel T&Cs'),
        content: const SingleChildScrollView(
          child: Text(
            '1. Sender is responsible for accurate receiver mobile number and safe packaging.\n\n'
            '2. Captain verifies Pickup OTP at pickup and 4-digit Smart Drop PIN / GPS at delivery.\n\n'
            '3. Payment can be settled by Sender (Cash/Online/Wallet) or Receiver at drop.\n\n'
            '4. Live GPS route tracking and Support tickets remain active throughout delivery.',
            style: TextStyle(fontSize: 13, height: 1.45),
          ),
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = context.watch<PassengerController>();
    final p = ctrl.profile;
    final isDark = ctrl.isDark;
    final cardColor = isDark ? AppTheme.darkCard : Colors.white;
    final borderColor =
        isDark ? AppTheme.primaryYellow.withAlpha(75) : const Color(0xFFE2E8F0);
    final senderLine = '${p?.fullName.isNotEmpty == true ? p!.fullName : "Sender"} (${p?.phone ?? ""})';

    return SingleChildScrollView(
      child: Column(
        children: [
          // Top Rapido-style Parcel Hero Banner blended with GoTurant Yellow/Blue theme
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(20, 22, 20, 28),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: isDark
                    ? const [Color(0xFF1E293B), Color(0xFF0F172A)]
                    : const [Color(0xFFDBEAFE), Color(0xFFEFF6FF)],
              ),
            ),
            child: Column(
              children: [
                Text(
                  'Send Anything. Anytime. Anywhere',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: isDark ? Colors.white70 : const Color(0xFF1E293B),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'PARCEL',
                  style: TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.5,
                    color: isDark ? AppTheme.primaryYellow : const Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 12),
                const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    ParcelBoxArt3D(width: 96, height: 64),
                    SizedBox(width: 14),
                    VehicleArt3D(category: VehicleCategory.bike, width: 92, height: 64),
                  ],
                ),
              ],
            ),
          ),

          // Pickup Card -> Switch Pill -> Drop Card
          Transform.translate(
            offset: const Offset(0, -14),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: cardColor,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: borderColor),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withAlpha(isDark ? 65 : 14),
                          blurRadius: 14,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              margin: const EdgeInsets.only(top: 4),
                              width: 10,
                              height: 10,
                              decoration: const BoxDecoration(
                                color: AppTheme.ecoGreen,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Pickup from current location',
                                    style: TextStyle(
                                        fontWeight: FontWeight.w900,
                                        fontSize: 15),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    ctrl.pickupName,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        color: AppTheme.mutedText,
                                        fontSize: 13),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: 'Edit pickup location',
                              icon: const Icon(Icons.edit_outlined, size: 20),
                              onPressed: () =>
                                  _openLocationPicker(context, isPickup: true),
                            ),
                          ],
                        ),
                        const Divider(height: 18),
                        Padding(
                          padding: const EdgeInsets.only(left: 22),
                          child: Text(
                            senderLine,
                            style: const TextStyle(
                                fontWeight: FontWeight.w800, fontSize: 13.5),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Switch Button overlapping between cards
                  Align(
                    alignment: Alignment.centerRight,
                    child: Padding(
                      padding: const EdgeInsets.only(right: 14, top: 8, bottom: 8),
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          backgroundColor: cardColor,
                          foregroundColor:
                              isDark ? AppTheme.primaryYellow : AppTheme.charcoal,
                          side: BorderSide(color: borderColor),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(999)),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 8),
                        ),
                        onPressed: () async {
                          if (ctrl.dropLatLng == null) {
                            await _openLocationPicker(context, isPickup: false);
                          } else {
                            await ctrl.swapPickupAndDrop();
                          }
                        },
                        icon: const Icon(Icons.swap_vert_rounded, size: 18),
                        label: const Text('Switch',
                            style: TextStyle(fontWeight: FontWeight.w800)),
                      ),
                    ),
                  ),

                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: cardColor,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: borderColor),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withAlpha(isDark ? 65 : 14),
                          blurRadius: 14,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 10,
                              height: 10,
                              decoration: const BoxDecoration(
                                color: AppTheme.dangerRed,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 12),
                            const Text(
                              'Drop to',
                              style: TextStyle(
                                  fontWeight: FontWeight.w900, fontSize: 15),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () =>
                              _openLocationPicker(context, isPickup: false),
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 14),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: isDark
                                    ? AppTheme.primaryYellow
                                    : const Color(0xFF2563EB),
                                width: 1.5,
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.search,
                                  size: 20,
                                  color: isDark
                                      ? AppTheme.primaryYellow
                                      : AppTheme.charcoal,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    ctrl.dropName.isNotEmpty
                                        ? ctrl.dropName
                                        : 'Search drop address',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w700,
                                      color: ctrl.dropName.isNotEmpty
                                          ? (isDark
                                              ? Colors.white
                                              : AppTheme.charcoal)
                                          : AppTheme.mutedText,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (ctrl.dropLatLng != null) ...[
                          const SizedBox(height: 12),
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton(
                              onPressed: () {
                                ctrl.setBookingType('parcel');
                                if (ctrl.selectedCategory == VehicleCategory.cab ||
                                    ctrl.selectedCategory ==
                                        VehicleCategory.cabNonAc ||
                                    ctrl.selectedCategory ==
                                        VehicleCategory.cabSuv) {
                                  ctrl.selectCategory(VehicleCategory.bike);
                                }
                                onGoToRideBooking();
                              },
                              child: const Text('Continue to Parcel Booking'),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),

          Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 24),
            child: Column(
              children: [
                Wrap(
                  alignment: WrapAlignment.center,
                  children: [
                    const Text('Read about ',
                        style: TextStyle(
                            fontSize: 12.5, color: AppTheme.mutedText)),
                    GestureDetector(
                      onTap: () => _showProhibitedItemsDialog(context),
                      child: const Text(
                        'prohibited items',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: Color(0xFF2563EB),
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Wrap(
                  alignment: WrapAlignment.center,
                  children: [
                    const Text('By continuing, you agree to our ',
                        style: TextStyle(
                            fontSize: 12.5, color: AppTheme.mutedText)),
                    GestureDetector(
                      onTap: () => _showParcelTermsDialog(context),
                      child: const Text(
                        'T&Cs',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: Color(0xFF2563EB),
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
