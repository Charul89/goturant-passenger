import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import '../core/localization/app_strings.dart';
import '../core/theme/app_theme.dart';
import '../models/passenger_models.dart';
import '../services/native_bridge_service.dart';
import '../services/osm_service.dart';
import '../state/passenger_controller.dart';
import '../widgets/in_app_payment_sheet.dart';
import '../widgets/vehicle_art.dart';
import 'place_search_screen.dart';

class PassengerHomeScreen extends StatefulWidget {
  const PassengerHomeScreen({super.key});

  @override
  State<PassengerHomeScreen> createState() => _PassengerHomeScreenState();
}

class _PassengerHomeScreenState extends State<PassengerHomeScreen>
    with WidgetsBindingObserver {
  static bool _overlayPromptedThisSession = false;
  final MapController _mapController = MapController();
  final _promoCtrl = TextEditingController();
  final _landmarkCtrl = TextEditingController();
  final _parcelRecvNameCtrl = TextEditingController();
  final _parcelRecvPhoneCtrl = TextEditingController();
  final _parcelWeightCtrl = TextEditingController(text: '3');
  final _parcelDescCtrl = TextEditingController();
  bool _booking = false;
  bool _pickingOnMap = false;
  bool _parcelSafeAck = false;
  bool _verifyingPay = false;
  int _ratingStars = 5;
  final _reviewCtrl = TextEditingController();
  String _lastUnavailablePromptKey = '';
  bool _showingSearchExpiredDialog = false;
  String _shownCaptainConfirmRideId = '';
  bool _canFullScreen = true;
  LatLng? _lastCenteredPickup;
  String _lastFittedBoundsKey = '';

  void _maybeShowCaptainConfirmDialog(PassengerController ctrl) {
    final ride = ctrl.activeRide;
    if (ride == null ||
        ride.status != 'accepted' ||
        ride.passengerConfirmed ||
        ride.assignedCaptain == null) {
      _shownCaptainConfirmRideId = '';
      return;
    }
    if (ride.id == _shownCaptainConfirmRideId) return;
    _shownCaptainConfirmRideId = ride.id;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => Consumer<PassengerController>(
          builder: (_, liveCtrl, __) {
            final r = liveCtrl.activeRide;
            if (r == null ||
                r.id != ride.id ||
                r.status != 'accepted' ||
                r.passengerConfirmed ||
                r.assignedCaptain == null) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (ctx.mounted && Navigator.of(ctx).canPop()) {
                  Navigator.of(ctx).pop();
                }
              });
            }
            final cap = r?.assignedCaptain ?? ride.assignedCaptain!;
            return AlertDialog(
              backgroundColor: const Color(0xFF18181B),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(22),
                side: const BorderSide(color: AppTheme.primaryYellow, width: 2),
              ),
              title: Row(
                children: [
                  const CircleAvatar(
                    backgroundColor: AppTheme.primaryYellow,
                    child: Icon(Icons.notifications_active, color: AppTheme.charcoal),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'CAPTAIN FOUND!',
                          style: TextStyle(
                            color: AppTheme.primaryYellow,
                            fontSize: 12,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        Text(
                          cap.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 17,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: AppTheme.dangerRed,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      '00:${liveCtrl.confirmSecondsLeft.toString().padLeft(2, '0')}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${cap.vehicleModel} • ${cap.vehicleNumber}',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${liveCtrl.captainDistanceKm} km away (~${liveCtrl.captainEtaFormatted}) • Fare ₹${r?.finalFare ?? ride.finalFare}',
                    style: const TextStyle(color: Color(0xFF86EFAC), fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'Confirm now to lock your pickup OTP and prevent auto-cancellation.',
                    style: TextStyle(color: Color(0xFFD4D4D8), fontSize: 12),
                  ),
                ],
              ),
              actions: [
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFFCA5A5),
                    side: const BorderSide(color: Color(0xFFFCA5A5)),
                  ),
                  onPressed: () {
                    liveCtrl.cancelActiveRide();
                    if (ctx.mounted && Navigator.of(ctx).canPop()) {
                      Navigator.of(ctx).pop();
                    }
                  },
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.ecoGreen,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () async {
                    await liveCtrl.confirmAcceptedRide();
                    if (ctx.mounted && Navigator.of(ctx).canPop()) {
                      Navigator.of(ctx).pop();
                    }
                  },
                  child: const Text(
                    'Confirm Ride',
                    style: TextStyle(fontWeight: FontWeight.w900),
                  ),
                ),
              ],
            );
          },
        ),
      );
    });
  }

  void _openSavePlaceDialog(String initialSlot, PassengerController ctrl) {
    String slot = initialSlot;
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Saved Places (1-Tap Drop)',
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
                    ),
                  ),
                  ChoiceChip(
                    label: const Text('Home'),
                    selected: slot == 'home',
                    onSelected: (_) => setModal(() => slot = 'home'),
                  ),
                  const SizedBox(width: 6),
                  ChoiceChip(
                    label: const Text('Work'),
                    selected: slot == 'work',
                    onSelected: (_) => setModal(() => slot = 'work'),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const CircleAvatar(
                  backgroundColor: AppTheme.primaryYellow,
                  child: Icon(Icons.my_location, color: AppTheme.charcoal),
                ),
                title: Text('Use Current Location (${ctrl.pickupName})', maxLines: 2, overflow: TextOverflow.ellipsis),
                onTap: () async {
                  Navigator.pop(ctx);
                  await ctrl.savePlaceLabel(
                    slot,
                    SavedPlace(
                      name: ctrl.pickupName,
                      area: ctrl.pickupName,
                      lat: ctrl.pickupLatLng.latitude,
                      lng: ctrl.pickupLatLng.longitude,
                    ),
                  );
                },
              ),
              if (ctrl.dropLatLng != null)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.place, color: AppTheme.ecoGreen),
                  title: Text('Use Selected Drop (${ctrl.dropName})', maxLines: 1, overflow: TextOverflow.ellipsis),
                  onTap: () async {
                    Navigator.pop(ctx);
                    await ctrl.savePlaceLabel(
                      slot,
                      SavedPlace(
                        name: ctrl.dropName,
                        area: ctrl.dropName,
                        lat: ctrl.dropLatLng!.latitude,
                        lng: ctrl.dropLatLng!.longitude,
                      ),
                    );
                  },
                ),
              for (final rec in ctrl.recentPlaces.take(3))
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.history),
                  title: Text(rec.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text(rec.area, maxLines: 1, overflow: TextOverflow.ellipsis),
                  onTap: () async {
                    Navigator.pop(ctx);
                    await ctrl.savePlaceLabel(slot, rec);
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showSearchExpiredDialog(
    PassengerController ctrl,
    Map<String, String> prompt,
  ) async {
    if (!mounted) {
      _showingSearchExpiredDialog = false;
      return;
    }
    final retry = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            const Icon(Icons.schedule_outlined, color: Color(0xFFEA580C)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                prompt['title'] ?? 'No Captain Available',
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
              ),
            ),
          ],
        ),
        content: Text(
          prompt['reason'] ??
              'Captains are currently busy or unavailable right now. Please retry or cancel.',
          style: const TextStyle(fontSize: 13.5, height: 1.4),
        ),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.primaryYellow,
              foregroundColor: AppTheme.charcoal,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text(
              'Retry Ride',
              style: TextStyle(fontWeight: FontWeight.w900),
            ),
          ),
        ],
      ),
    );
    ctrl.clearSearchExpiredPrompt();
    _showingSearchExpiredDialog = false;
    if (retry == true && mounted) {
      final err = await ctrl.retryLastTimedOutRide();
      if (err != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(err), backgroundColor: AppTheme.dangerRed),
        );
      }
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      _checkOverlayPermission();
      final fs = await NativeBridgeService.canUseFullScreenIntent();
      if (mounted && !fs) {
        setState(() => _canFullScreen = fs);
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      final ctrl = context.read<PassengerController>();
      ctrl.refreshLocationOnResume();
      ctrl.refreshActiveRide();
      ctrl.autoVerifyPendingPayments();
    }
  }

  void _showServiceUnavailableDialog() {
    if (!mounted) return;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        contentPadding: const EdgeInsets.fromLTRB(22, 24, 22, 22),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.warning_amber_rounded,
              color: Color(0xFFEA580C),
              size: 46,
            ),
            const SizedBox(height: 12),
            const Text(
              'Service unavailable',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 8),
            const Text(
              'Fare could not be calculated as no services are found for this route or location.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13.5, color: AppTheme.mutedText, height: 1.4),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: 150,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primaryYellow,
                  foregroundColor: AppTheme.charcoal,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Got it!', style: TextStyle(fontWeight: FontWeight.w900)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _checkOverlayPermission() async {
    if (_overlayPromptedThisSession || !mounted) return;
    final hasOverlay = await NativeBridgeService.hasOverlayPermission();
    if (!hasOverlay && mounted) {
      _overlayPromptedThisSession = true;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.notifications_active, color: AppTheme.primaryYellowDark),
              SizedBox(width: 8),
              Expanded(child: Text('Enable Top Call-Style Ride Alerts')),
            ],
          ),
          content: const Text(
            'Allow "Display over other apps" so incoming ride confirmations and Captain arrival alerts pop up on top even when GoTurant is in the background.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Later'),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(ctx);
                NativeBridgeService.requestOverlayPermission();
              },
              child: const Text('Enable Now'),
            ),
          ],
        ),
      );
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _promoCtrl.dispose();
    _landmarkCtrl.dispose();
    _parcelRecvNameCtrl.dispose();
    _parcelRecvPhoneCtrl.dispose();
    _parcelWeightCtrl.dispose();
    _parcelDescCtrl.dispose();
    _reviewCtrl.dispose();
    super.dispose();
  }

  Future<void> _openSearch({
    required bool isPickup,
    String? initialQuery,
    bool startVoice = false,
  }) async {
    final res = await Navigator.push<dynamic>(
      context,
      MaterialPageRoute(
        builder: (_) => PlaceSearchScreen(
          isPickup: isPickup,
          initialQuery: initialQuery,
          startVoiceOnOpen: startVoice,
        ),
      ),
    );
    if (!mounted) return;
    if (res == 'pick_on_map') {
      setState(() => _pickingOnMap = true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Tap anywhere on the map to set Drop location.'),
        ),
      );
    } else if (res is LatLng) {
      _mapController.move(res, 14.5);
    }
  }

  void _openFareBreakupSheet(PassengerController ctrl) {
    final rule = ctrl.pricingRuleFor(ctrl.selectedCategory);
    final finalFare = ctrl.estimateFareFor(ctrl.selectedCategory);
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.verified_outlined, color: AppTheme.ecoGreen),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Transparent Fare • Zero Surge',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
                  ),
                ),
                Text('₹$finalFare',
                    style: const TextStyle(
                        fontSize: 20, fontWeight: FontWeight.w900)),
              ],
            ),
            const SizedBox(height: 12),
            if (rule != null) ...[
              Text('Base Fare: ₹${rule.baseFare}'),
              Text(
                  'Distance (${ctrl.distanceKm} km × ₹${rule.perKmRate}/km): ₹${(ctrl.distanceKm * rule.perKmRate).round()}'),
              Text('Platform Fee: ₹${rule.platformFee}'),
              if (ctrl.selectedCategory == VehicleCategory.eRickshaw &&
                  ctrl.isSharedERickshaw)
                const Text('Shared E-Rickshaw Discount: -35%',
                    style: TextStyle(
                        color: AppTheme.ecoGreen, fontWeight: FontWeight.w700)),
              if (ctrl.promoDiscountAmount > 0)
                Text(
                    'Promo (${ctrl.appliedPromoCode}): -₹${ctrl.promoDiscountAmount}',
                    style: const TextStyle(
                        color: AppTheme.ecoGreen, fontWeight: FontWeight.w700)),
            ],
            const Divider(height: 20),
            const Text(
              'Zero Surge Guarantee: GoTurant keeps fixed transparent rates even during peak hours & rain.',
              style: TextStyle(fontSize: 12, color: AppTheme.mutedText),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickScheduleTime(PassengerController ctrl) async {
    final now = DateTime.now();
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(now.add(const Duration(minutes: 30))),
    );
    if (time == null) return;
    var dt = DateTime(now.year, now.month, now.day, time.hour, time.minute);
    if (dt.isBefore(now)) dt = dt.add(const Duration(days: 1));
    ctrl.setScheduledFor(dt);
  }

  void _openBookForOtherDialog(PassengerController ctrl) {
    final nameCtrl = TextEditingController(text: ctrl.riderName);
    final phoneCtrl = TextEditingController(text: ctrl.riderPhone);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Book Ride for Someone Else'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: 'Rider Full Name'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: phoneCtrl,
              keyboardType: TextInputType.phone,
              maxLength: 10,
              decoration: const InputDecoration(
                labelText: 'Rider Mobile Number',
                prefixText: '+91 ',
                counterText: '',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              ctrl.setRiderForOther('', '');
              Navigator.pop(ctx);
            },
            child: const Text('Book for Myself'),
          ),
          ElevatedButton(
            onPressed: () {
              ctrl.setRiderForOther(nameCtrl.text, phoneCtrl.text);
              Navigator.pop(ctx);
            },
            child: const Text('Save Rider'),
          ),
        ],
      ),
    );
  }

  void _openPaymentsSheet() {
    final ctrl = context.read<PassengerController>();
    final fare = ctrl.estimateFareFor(ctrl.selectedCategory);

    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Text(
                  'Payments',
                  style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900),
                ),
                const Spacer(),
                if (fare > 0)
                  Text(
                    'Total Fare ₹$fare',
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w900),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppTheme.primaryYellow.withAlpha(45),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Text(
                'Pay directly through Cash, GoTurant Wallet, or any UPI app.',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
              ),
            ),
            const SizedBox(height: 10),
            ListTile(
              enabled: !ctrl.isCodBlocked,
              leading: Icon(
                Icons.payments_outlined,
                color: ctrl.isCodBlocked ? Colors.grey : null,
              ),
              title: Text(
                ctrl.isCodBlocked ? 'Cash (Disabled — COD Blocked)' : 'Cash',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: ctrl.isCodBlocked ? Colors.grey : null,
                ),
              ),
              subtitle: ctrl.isCodBlocked
                  ? const Text(
                      'Cash disabled due to repeat cancellations. Use UPI or Wallet.',
                      style: TextStyle(fontSize: 11, color: AppTheme.dangerRed),
                    )
                  : null,
              trailing: ctrl.isCodBlocked
                  ? const Icon(Icons.lock_outline, color: AppTheme.dangerRed, size: 18)
                  : Radio<String>(
                      value: 'cash',
                      groupValue: ctrl.paymentMethod,
                      onChanged: (v) {
                        ctrl.setPaymentMethod('cash');
                        Navigator.pop(ctx);
                      },
                    ),
              onTap: ctrl.isCodBlocked
                  ? null
                  : () {
                      ctrl.setPaymentMethod('cash');
                      Navigator.pop(ctx);
                    },
            ),
            ListTile(
              leading: const Icon(Icons.account_balance_wallet_outlined),
              title: Text(
                'GoTurant Wallet (₹${ctrl.profile?.walletBalance ?? 0})',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              trailing: Radio<String>(
                value: 'wallet',
                groupValue: ctrl.paymentMethod,
                onChanged: (v) {
                  ctrl.setPaymentMethod('wallet');
                  Navigator.pop(ctx);
                },
              ),
              onTap: () {
                ctrl.setPaymentMethod('wallet');
                Navigator.pop(ctx);
              },
            ),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 6),
              child: Text(
                'UPI — Pay by any UPI app (GPay / PhonePe / Paytm)',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
              ),
            ),
            for (final appName in ['GPay', 'PhonePe', 'Paytm', 'Any UPI App'])
              ListTile(
                dense: true,
                leading: const Icon(Icons.qr_code_2, color: AppTheme.accentBlue),
                title: Text(appName,
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                trailing: Radio<String>(
                  value: 'upi',
                  groupValue: ctrl.paymentMethod,
                  onChanged: (v) {
                    ctrl.setPaymentMethod('upi');
                    Navigator.pop(ctx);
                  },
                ),
                onTap: () {
                  ctrl.setPaymentMethod('upi');
                  Navigator.pop(ctx);
                },
              ),
          ],
        ),
      ),
    );
  }

  void _openSosSheet() {
    final ctrl = context.read<PassengerController>();
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.shield, color: AppTheme.dangerRed, size: 28),
                SizedBox(width: 8),
                Text(
                  'Emergency SOS & Safety Help',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                    color: AppTheme.dangerRed,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ListTile(
              leading: const CircleAvatar(
                backgroundColor: Color(0xFFFEE2E2),
                child: Icon(Icons.local_police, color: AppTheme.dangerRed),
              ),
              title: const Text('Call Police Helpline (112)',
                  style: TextStyle(fontWeight: FontWeight.w800)),
              onTap: () => ctrl.callNumber('112'),
            ),
            ListTile(
              leading: const CircleAvatar(
                backgroundColor: Color(0xFFFEE2E2),
                child: Icon(Icons.medical_services, color: AppTheme.dangerRed),
              ),
              title: const Text('Call Ambulance (108)',
                  style: TextStyle(fontWeight: FontWeight.w800)),
              onTap: () => ctrl.callNumber('108'),
            ),
            ListTile(
              leading: const CircleAvatar(
                backgroundColor: Color(0xFFDCFCE7),
                child: Icon(Icons.share_location, color: AppTheme.ecoGreen),
              ),
              title: const Text('Share Live Ride on WhatsApp',
                  style: TextStyle(fontWeight: FontWeight.w800)),
              subtitle: Text(
                ctrl.profile?.emergencyContactPhone.isNotEmpty == true
                    ? 'To: ${ctrl.profile!.emergencyContactName} (${ctrl.profile!.emergencyContactPhone})'
                    : 'Choose contact in WhatsApp',
              ),
              onTap: () => ctrl.shareLiveLocationOnWhatsApp(),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.dangerRed,
                  foregroundColor: Colors.white,
                ),
                onPressed: () async {
                  await ctrl.triggerSosAlert();
                  if (ctx.mounted) {
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        backgroundColor: AppTheme.dangerRed,
                        content: Text(
                            'SOS Alert sent to GoTurant Office Admin with your live GPS!'),
                      ),
                    );
                  }
                },
                icon: const Icon(Icons.warning_amber_rounded),
                label: const Text('Send SOS Alert to Office Admin'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = context.watch<PassengerController>();
    final lang = ctrl.language;
    final activeRide = ctrl.activeRide;
    final unpaidDone = ctrl.pendingPaymentCompletedRide;
    _maybeShowCaptainConfirmDialog(ctrl);

    final expiredPrompt = ctrl.searchExpiredPrompt;
    if (expiredPrompt != null && !_showingSearchExpiredDialog) {
      _showingSearchExpiredDialog = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _showSearchExpiredDialog(ctrl, expiredPrompt);
      });
    }

    // 1. Rapido Home Dashboard (when no drop selected yet and no active/unpaid ride)
    if (activeRide == null &&
        unpaidDone == null &&
        ctrl.dropLatLng == null &&
        !_pickingOnMap) {
      return _buildRapidoDashboard(ctrl, lang);
    }

    // 2. Map + Booking / Active Ride / Over-KM Payment Screen
    final markers = <Marker>[
      Marker(
        point: activeRide?.pickupLatLng ??
            unpaidDone?.pickupLatLng ??
            ctrl.pickupLatLng,
        width: 112,
        height: 64,
        alignment: Alignment.center,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(
                color: const Color(0xFF15803D),
                borderRadius: BorderRadius.circular(999),
                boxShadow: const [
                  BoxShadow(color: Color(0x33000000), blurRadius: 6, offset: Offset(0, 2)),
                ],
              ),
              child: const Text(
                'Pickup Point',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(height: 3),
            Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFF16A34A), width: 3.5),
                boxShadow: const [
                  BoxShadow(color: Color(0x35000000), blurRadius: 6, offset: Offset(0, 2)),
                ],
              ),
              child: Center(
                child: Container(
                  width: 9,
                  height: 9,
                  decoration: const BoxDecoration(
                    color: Color(0xFF1D4ED8),
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      if (activeRide != null || unpaidDone != null || ctrl.dropLatLng != null)
        Marker(
          point: activeRide?.dropLatLng ??
              unpaidDone?.dropLatLng ??
              ctrl.dropLatLng!,
          width: 40,
          height: 40,
          child:
              const Icon(Icons.location_on, color: AppTheme.dangerRed, size: 36),
        ),
      if (activeRide == null)
        for (final cap in ctrl.freeCaptains)
          Marker(
            point: cap.location,
            width: 40,
            height: 40,
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                border: Border.all(color: AppTheme.primaryYellow, width: 2),
                boxShadow: const [
                  BoxShadow(color: Color(0x40000000), blurRadius: 8, offset: Offset(0, 3)),
                ],
              ),
              child: VehicleArt3D(category: cap.category, width: 26, height: 20),
            ),
          ),
      if (activeRide?.assignedCaptain != null)
        Marker(
          point: activeRide!.assignedCaptain!.location,
          width: 52,
          height: 52,
          child: Container(
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              border: Border.all(color: AppTheme.ecoGreen, width: 3),
              boxShadow: const [
                BoxShadow(color: Color(0x55000000), blurRadius: 10, offset: Offset(0, 4)),
              ],
            ),
            child: VehicleArt3D(
                category: activeRide.category, width: 34, height: 26),
          ),
        ),
    ];

    return Column(
      children: [
        Expanded(
          flex: (activeRide == null && unpaidDone == null) ? 4 : 5,
          child: Stack(
            children: [
              Builder(builder: (_) {
                if (activeRide == null &&
                    unpaidDone == null &&
                    ctrl.dropLatLng == null &&
                    (_lastCenteredPickup == null ||
                        OsmService.haversineKm(
                                _lastCenteredPickup!, ctrl.pickupLatLng) >
                            0.15)) {
                  final target = ctrl.pickupLatLng;
                  _lastCenteredPickup = target;
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (!mounted) return;
                    try {
                      _mapController.move(target, 14.8);
                    } catch (_) {}
                  });
                } else if (activeRide != null ||
                    unpaidDone != null ||
                    ctrl.dropLatLng != null) {
                  final fitPts = <LatLng>[];
                  late final String fitKey;
                  if (activeRide != null) {
                    fitPts.add(activeRide.pickupLatLng);
                    fitPts.add(activeRide.dropLatLng);
                    if (activeRide.assignedCaptain != null) {
                      fitPts.add(activeRide.assignedCaptain!.location);
                    }
                    if (ctrl.routePoints.length > 2) {
                      fitPts.add(ctrl.routePoints[ctrl.routePoints.length ~/ 2]);
                    }
                    if (ctrl.captainApproachRoute.length > 2) {
                      fitPts.add(ctrl.captainApproachRoute[
                          ctrl.captainApproachRoute.length ~/ 2]);
                    }
                    fitKey =
                        'ride|${activeRide.id}|${activeRide.status}|${ctrl.routePoints.length > 2 ? 1 : 0}|${ctrl.captainApproachRoute.length > 2 ? 1 : 0}';
                  } else if (unpaidDone != null) {
                    fitPts.add(unpaidDone.pickupLatLng);
                    fitPts.add(unpaidDone.dropLatLng);
                    fitKey = 'done|${unpaidDone.id}';
                  } else {
                    fitPts.add(ctrl.pickupLatLng);
                    fitPts.add(ctrl.dropLatLng!);
                    if (ctrl.routePoints.length > 2) {
                      fitPts.add(ctrl.routePoints[ctrl.routePoints.length ~/ 2]);
                    }
                    fitKey =
                        'book|${ctrl.pickupLatLng.latitude.toStringAsFixed(4)},${ctrl.pickupLatLng.longitude.toStringAsFixed(4)}|${ctrl.dropLatLng!.latitude.toStringAsFixed(4)},${ctrl.dropLatLng!.longitude.toStringAsFixed(4)}|${ctrl.routePoints.length}';
                  }
                  if (fitPts.length >= 2 && fitKey != _lastFittedBoundsKey) {
                    _lastFittedBoundsKey = fitKey;
                    final topPad =
                        (activeRide == null && unpaidDone == null) ? 132.0 : 62.0;
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (!mounted) return;
                      try {
                        _mapController.fitCamera(
                          CameraFit.bounds(
                            bounds: LatLngBounds.fromPoints(fitPts),
                            padding: EdgeInsets.fromLTRB(44, topPad, 44, 44),
                            maxZoom: 16.5,
                          ),
                        );
                      } catch (_) {}
                    });
                  }
                }
                return Container(
                  color: const Color(0xFFF3F4F6),
                  child: FlutterMap(
                    mapController: _mapController,
                    options: MapOptions(
                      initialCenter: ctrl.pickupLatLng,
                      initialZoom: 14.8,
                      onTap: (activeRide != null || unpaidDone != null)
                          ? null
                          : (_, LatLng point) async {
                              setState(() => _pickingOnMap = false);
                              final label = await OsmService.reverseGeocode(
                                point,
                                googlePlacesApiKey: ctrl.googlePlacesApiKey,
                              );
                              await ctrl.setDropPlace(label, point);
                            },
                    ),
                    children: [
                      TileLayer(
                        urlTemplate:
                            'https://mt{s}.google.com/vt/lyrs=m&hl=en&x={x}&y={y}&z={z}',
                        subdomains: const ['0', '1', '2', '3'],
                        maxZoom: 20,
                        userAgentPackageName: 'in.goturant.passenger',
                      ),
                  if ((activeRide != null || ctrl.dropLatLng != null) &&
                      ctrl.routePoints.isNotEmpty)
                    PolylineLayer(
                      polylines: [
                        Polyline(
                          points: ctrl.routePoints,
                          strokeWidth: 8.5,
                          color: const Color(0xFF1E3A8A),
                        ),
                        Polyline(
                          points: ctrl.routePoints,
                          strokeWidth: 5.0,
                          color: const Color(0xFF2563EB),
                        ),
                      ],
                    ),
                  if (ctrl.captainApproachRoute.isNotEmpty)
                    PolylineLayer(
                      polylines: [
                        Polyline(
                          points: ctrl.captainApproachRoute,
                          strokeWidth: 7.5,
                          color: const Color(0xFF065F46),
                        ),
                        Polyline(
                          points: ctrl.captainApproachRoute,
                          strokeWidth: 4.5,
                          color: AppTheme.ecoGreen,
                        ),
                      ],
                    ),
                  MarkerLayer(markers: markers),
                ],
              ),
              );
            }),

              if (activeRide != null)
                Positioned(
                  top: 12,
                  left: 12,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 7),
                    decoration: BoxDecoration(
                      color: ctrl.isDark
                          ? const Color(0xEE181A20)
                          : const Color(0xF5FFFFFF),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: activeRide.status == 'started'
                            ? const Color(0xFF2563EB)
                            : (activeRide.status == 'accepted' ||
                                    activeRide.status == 'arriving')
                                ? AppTheme.ecoGreen
                                : AppTheme.primaryYellow,
                        width: 1.5,
                      ),
                      boxShadow: const [
                        BoxShadow(
                            color: Color(0x28000000),
                            blurRadius: 8,
                            offset: Offset(0, 2)),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          activeRide.status == 'started'
                              ? Icons.navigation_rounded
                              : (activeRide.status == 'accepted' ||
                                      activeRide.status == 'arriving')
                                  ? Icons.two_wheeler_rounded
                                  : Icons.route_rounded,
                          size: 16,
                          color: activeRide.status == 'started'
                              ? const Color(0xFF2563EB)
                              : (activeRide.status == 'accepted' ||
                                      activeRide.status == 'arriving')
                                  ? AppTheme.ecoGreen
                                  : AppTheme.charcoal,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          (activeRide.status == 'accepted' ||
                                  activeRide.status == 'arriving')
                              ? 'Arriving in ${ctrl.captainEtaFormatted} • ${ctrl.captainDistanceKm.toStringAsFixed(1)} km'
                              : activeRide.status == 'started'
                                  ? 'On Trip • ${(ctrl.activeRemainingKm > 0 ? ctrl.activeRemainingKm : activeRide.distanceKm).toStringAsFixed(1)} km to Drop'
                                  : 'Finding Captain • ${(ctrl.activeRemainingKm > 0 ? ctrl.activeRemainingKm : activeRide.distanceKm).toStringAsFixed(1)} km',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color:
                                ctrl.isDark ? Colors.white : AppTheme.charcoal,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

              if (activeRide == null &&
                  unpaidDone == null &&
                  ctrl.dropLatLng != null &&
                  ctrl.routePoints.isNotEmpty)
                Positioned(
                  bottom: 14,
                  left: 12,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 11, vertical: 6),
                    decoration: BoxDecoration(
                      color: ctrl.isDark
                          ? const Color(0xEE181A20)
                          : const Color(0xF5FFFFFF),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                          color: const Color(0xFF2563EB), width: 1.4),
                      boxShadow: const [
                        BoxShadow(
                            color: Color(0x22000000),
                            blurRadius: 6,
                            offset: Offset(0, 2)),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.alt_route_rounded,
                            size: 15, color: Color(0xFF2563EB)),
                        const SizedBox(width: 5),
                        Text(
                          'Route • ${ctrl.distanceKm.toStringAsFixed(1)} km',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color:
                                ctrl.isDark ? Colors.white : AppTheme.charcoal,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

              if (activeRide == null && unpaidDone == null)
                Positioned(
                  top: 10,
                  left: 10,
                  right: 10,
                  child: Material(
                    elevation: 4,
                    borderRadius: BorderRadius.circular(16),
                    color: ctrl.isDark ? AppTheme.darkCard : Colors.white,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            children: [
                              IconButton(
                                icon: const Icon(Icons.arrow_back, size: 20),
                                onPressed: () {
                                  setState(() => _pickingOnMap = false);
                                  ctrl.clearDropPlace();
                                },
                              ),
                              Expanded(
                                child: InkWell(
                                  onTap: () => _openSearch(isPickup: true),
                                  child: Row(
                                    children: [
                                      const Icon(Icons.circle,
                                          color: AppTheme.ecoGreen, size: 10),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          ctrl.pickupName,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                              fontSize: 13),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const Divider(height: 8),
                          InkWell(
                            onTap: () => _openSearch(isPickup: false),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 4),
                              child: Row(
                                children: [
                                  const Icon(Icons.location_on,
                                      color: AppTheme.dangerRed, size: 15),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      ctrl.dropName.isEmpty
                                          ? 'Tap anywhere on map or search drop...'
                                          : ctrl.dropName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13),
                                    ),
                                  ),
                                  const Icon(Icons.search, size: 18),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

              Positioned(
                bottom: 12,
                right: 12,
                child: Column(
                  children: [
                    if (activeRide?.status == 'started') ...[
                      FloatingActionButton.small(
                        heroTag: 'sos_fab',
                        backgroundColor: AppTheme.dangerRed,
                        foregroundColor: Colors.white,
                        onPressed: _openSosSheet,
                        child: const Icon(Icons.sos),
                      ),
                      const SizedBox(height: 8),
                    ],
                    FloatingActionButton.small(
                      heroTag: 'gps_fab',
                      backgroundColor:
                          ctrl.isDark ? AppTheme.darkCard : Colors.white,
                      foregroundColor:
                          ctrl.isDark ? AppTheme.primaryYellow : AppTheme.charcoal,
                      onPressed: () async {
                        await ctrl.detectCurrentGpsPickup(userInitiated: true);
                        _mapController.move(ctrl.pickupLatLng, 15);
                      },
                      child: const Icon(Icons.my_location),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        Expanded(
          flex: (activeRide == null && unpaidDone == null) ? 7 : 6,
          child: Container(
            width: double.infinity,
            decoration: BoxDecoration(
              color: ctrl.isDark ? AppTheme.darkBg : Colors.white,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(24)),
              boxShadow: const [
                BoxShadow(color: Color(0x1A000000), blurRadius: 10),
              ],
            ),
            child: unpaidDone != null
                ? _buildCompletedPaymentPanel(ctrl, unpaidDone)
                : (activeRide != null
                    ? _buildActiveRidePanel(ctrl, activeRide)
                    : _buildBookingPanel(ctrl, lang)),
          ),
        ),
      ],
    );
  }

  Widget _buildRapidoDashboard(PassengerController ctrl, AppLanguage lang) {
    final lastRecent = ctrl.recentPlaces.isNotEmpty ? ctrl.recentPlaces.first : null;
    final pickupBan = ctrl.activePickupBanReason;

    return RefreshIndicator(
      onRefresh: ctrl.loadDashboardData,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (!_canFullScreen) ...[
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF3C7),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppTheme.primaryYellowDark),
              ),
              child: Row(
                children: [
                  const Icon(Icons.notifications_active_outlined, color: Color(0xFFB45309)),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Enable Full-Screen Ride Alerts so Captain-Found call popups appear when phone is locked.',
                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Color(0xFF78350F)),
                    ),
                  ),
                  TextButton(
                    onPressed: () => NativeBridgeService.openFullScreenIntentSettings(),
                    child: const Text('Enable'),
                  ),
                ],
              ),
            ),
          ],
          if (pickupBan != null) ...[
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF2F2),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppTheme.dangerRed),
              ),
              child: Row(
                children: [
                  const Icon(Icons.gpp_bad_outlined, color: AppTheme.dangerRed),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Area Service Suspended: $pickupBan',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF991B1B)),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (ctrl.gpsDisabled && !ctrl.gpsBannerDismissed) ...[
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.primaryYellow.withAlpha(45),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppTheme.primaryYellowDark),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.gps_off, color: AppTheme.primaryYellowDark),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Phone GPS is OFF. Turn ON location for accurate live pickup.',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: ctrl.dismissGpsBanner,
                        child: const Text('Not now'),
                      ),
                      const SizedBox(width: 6),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: ctrl.openDeviceLocationSettings,
                        child: const Text('Turn On'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
          // Top Search Pill ("Where are you going?") with dedicated Voice Mic button
          if (ctrl.rideNotice != null) ...[
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.dangerRed.withAlpha(30),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppTheme.dangerRed),
              ),
              child: Row(
                children: [
                  const Icon(Icons.info_outline, color: AppTheme.dangerRed),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      ctrl.rideNotice!,
                      style: const TextStyle(
                          fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: ctrl.clearRideNotice,
                  ),
                ],
              ),
            ),
          ],
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: ctrl.isDark ? AppTheme.darkCard : Colors.white,
              borderRadius: BorderRadius.circular(30),
              border: Border.all(
                color: ctrl.isDark
                    ? AppTheme.primaryYellow.withAlpha(110)
                    : const Color(0xFFE5E7EB),
              ),
              boxShadow: const [
                BoxShadow(color: Color(0x12000000), blurRadius: 8),
              ],
            ),
            child: Row(
              children: [
                Expanded(
                  child: InkWell(
                    onTap: () => _openSearch(isPickup: false),
                    borderRadius: BorderRadius.circular(24),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          Icon(Icons.search,
                              color: ctrl.isDark
                                  ? AppTheme.primaryYellow
                                  : AppTheme.charcoal,
                              size: 22),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              lang == AppLanguage.hi
                                  ? 'कहाँ जाना है?'
                                  : 'Where are you going?',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                InkWell(
                  onTap: () => _openSearch(isPickup: false, startVoice: true),
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryYellow,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.mic,
                            size: 17, color: AppTheme.charcoal),
                        const SizedBox(width: 4),
                        Text(
                          lang == AppLanguage.hi ? 'बोलें' : 'Speak',
                          style: const TextStyle(
                              color: AppTheme.charcoal,
                              fontWeight: FontWeight.w800,
                              fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          InkWell(
            onTap: () => _openSearch(isPickup: true),
            child: Row(
              children: [
                const Icon(Icons.my_location,
                    size: 15, color: AppTheme.ecoGreen),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    ctrl.pickupName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 12, color: AppTheme.mutedText),
                  ),
                ),
                const Icon(Icons.keyboard_arrow_down,
                    size: 16, color: AppTheme.mutedText),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Saved Home & Work + Ask GoTurant AI Row
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                ActionChip(
                  avatar: const Icon(Icons.home_outlined, size: 17, color: AppTheme.charcoal),
                  backgroundColor: ctrl.savedHome != null
                      ? AppTheme.primaryYellow.withAlpha(70)
                      : null,
                  label: Text(
                    ctrl.savedHome != null ? 'Home • 1-Tap' : 'Set Home',
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
                  ),
                  onPressed: () {
                    final home = ctrl.savedHome;
                    if (home != null) {
                      ctrl.setDropPlace(home.name, home.point, area: home.area);
                    } else {
                      _openSavePlaceDialog('home', ctrl);
                    }
                  },
                ),
                const SizedBox(width: 8),
                ActionChip(
                  avatar: const Icon(Icons.work_outline, size: 17, color: AppTheme.charcoal),
                  backgroundColor: ctrl.savedWork != null
                      ? AppTheme.accentBlue.withAlpha(35)
                      : null,
                  label: Text(
                    ctrl.savedWork != null ? 'Work • 1-Tap' : 'Set Work',
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
                  ),
                  onPressed: () {
                    final work = ctrl.savedWork;
                    if (work != null) {
                      ctrl.setDropPlace(work.name, work.point, area: work.area);
                    } else {
                      _openSavePlaceDialog('work', ctrl);
                    }
                  },
                ),
                if (ctrl.savedHome != null || ctrl.savedWork != null) ...[
                  const SizedBox(width: 6),
                  IconButton(
                    tooltip: 'Edit Home/Work',
                    icon: const Icon(Icons.edit_location_alt_outlined, size: 19),
                    onPressed: () => _openSavePlaceDialog('home', ctrl),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Daily Commute 1-Tap Repeat Card (GoTurant signature!)
          if (lastRecent != null) ...[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppTheme.primaryYellow.withAlpha(45),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppTheme.primaryYellowDark),
              ),
              child: Row(
                children: [
                  const CircleAvatar(
                    backgroundColor: AppTheme.primaryYellow,
                    child: Icon(Icons.repeat, color: AppTheme.charcoal),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          '1-Tap Daily Ride',
                          style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.mutedText),
                        ),
                        Text(
                          lastRecent.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontWeight: FontWeight.w800, fontSize: 15),
                        ),
                      ],
                    ),
                  ),
                  ElevatedButton(
                    onPressed: () =>
                        ctrl.setDropPlace(lastRecent.name, lastRecent.point),
                    child: const Text('Book'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],

          // Popular Places (Bus Stand, Railway Station, plus Admin Popular Landmarks)
          const Text(
            'Popular Places',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _PopularPlaceCard(
                  title: 'Bus Stand',
                  icon: Icons.directions_bus_rounded,
                  color: const Color(0xFF1E3A8A),
                  onTap: () =>
                      _openSearch(isPickup: false, initialQuery: 'Bus Stand'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _PopularPlaceCard(
                  title: 'Railway Station',
                  icon: Icons.train_rounded,
                  color: const Color(0xFFEAB308),
                  onTap: () => _openSearch(
                      isPickup: false, initialQuery: 'Railway Station'),
                ),
              ),
            ],
          ),

          if (ctrl.popularPlaces.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final pl in ctrl.popularPlaces)
                  ActionChip(
                    avatar: const Icon(Icons.location_on,
                        size: 16, color: AppTheme.dangerRed),
                    label: Text(pl.name,
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    onPressed: () => ctrl.setDropPlace(pl.name, pl.point,
                        area: pl.displayName),
                  ),
              ],
            ),
          ],

          const SizedBox(height: 16),
          // Live Free Captains Counter Banner (3D vehicle podium + SOS)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: ctrl.isDark ? AppTheme.darkCard : Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: ctrl.isDark
                    ? AppTheme.primaryYellow.withAlpha(80)
                    : const Color(0xFFE2E8F0),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withAlpha(ctrl.isDark ? 45 : 10),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              children: [
                const VehicleArt3D(
                  category: VehicleCategory.eRickshaw,
                  width: 46,
                  height: 32,
                  podium: true,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        ctrl.freeCaptains.isNotEmpty
                            ? '${ctrl.freeCaptains.length} Captains Available Nearby'
                            : 'No Available Captain Nearby',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      const Text(
                        'Save 35% with Shared E-Rickshaw • Instant OTP & Verified Ride',
                        style:
                            TextStyle(fontSize: 12, color: AppTheme.mutedText),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Promo Banner
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF1E3A8A), Color(0xFF2563EB)],
              ),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: AppTheme.primaryYellow,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Text(
                          'USE CODE: FIRST20',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w900,
                            color: AppTheme.charcoal,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Save 20% on your first E-Rickshaw or Auto ride!',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.local_offer,
                    color: AppTheme.primaryYellow, size: 44),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBookingPanel(PassengerController ctrl, AppLanguage lang) {
    final freeMatching = ctrl.freeCaptainsFor(ctrl.selectedCategory);
    final fare = ctrl.estimateFareFor(ctrl.selectedCategory);
    final hasRoute = ctrl.dropLatLng != null;
    final serviceAvail = ctrl.isServiceAvailableNearby;
    final visibleVehicles = VehicleCategory.values
        .where((c) => !(ctrl.isParcelMode &&
            (c == VehicleCategory.cab ||
                c == VehicleCategory.cabNonAc ||
                c == VehicleCategory.cabSuv)))
        .toList();

    if (hasRoute && !serviceAvail) {
      final promptKey =
          '${ctrl.pickupLatLng.latitude.toStringAsFixed(4)}:${ctrl.dropLatLng!.latitude.toStringAsFixed(4)}:${ctrl.isParcelMode}';
      if (_lastUnavailablePromptKey != promptKey) {
        _lastUnavailablePromptKey = promptKey;
        WidgetsBinding.instance.addPostFrameCallback((_) => _showServiceUnavailableDialog());
      }
    } else if (!hasRoute) {
      _lastUnavailablePromptKey = '';
    }

    return Column(
      children: [
        if (ctrl.activeRouteBanReason != null)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.fromLTRB(14, 10, 14, 0),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFFFEF2F2),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppTheme.dangerRed),
            ),
            child: Text(
              'Service Restricted Here: ${ctrl.activeRouteBanReason}',
              style: const TextStyle(
                color: Color(0xFF991B1B),
                fontWeight: FontWeight.w800,
                fontSize: 12,
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
          child: Row(
            children: [
              ChoiceChip(
                visualDensity: VisualDensity.compact,
                avatar: const Icon(Icons.directions_car, size: 14),
                label: const Text('Ride',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                selected: !ctrl.isParcelMode,
                onSelected: (_) => ctrl.setBookingType('ride'),
              ),
              const SizedBox(width: 6),
              ChoiceChip(
                visualDensity: VisualDensity.compact,
                avatar: const Icon(Icons.inventory_2_outlined, size: 14),
                label: const Text('Parcel',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                selected: ctrl.isParcelMode,
                onSelected: (_) => ctrl.setBookingType('parcel'),
              ),
              const Spacer(),
              Text(
                ctrl.dropLatLng == null ? 'Drop pin' : '${ctrl.distanceKm} km',
                style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: freeMatching.isNotEmpty
                      ? AppTheme.ecoGreen.withAlpha(30)
                      : AppTheme.dangerRed.withAlpha(25),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  freeMatching.isNotEmpty
                      ? 'Captain Available'
                      : 'No Available Captain',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: freeMatching.isNotEmpty
                        ? AppTheme.ecoGreen
                        : AppTheme.dangerRed,
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
            children: [
              for (final cat in visibleVehicles) ...[
                () {
                  final allowed = ctrl.isVehicleDistanceAllowed(cat);
                  final rule = ctrl.pricingRuleFor(cat);
                  return GestureDetector(
                    onTap: () => ctrl.selectCategory(cat),
                    child: Opacity(
                      opacity: allowed ? 1.0 : 0.60,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        margin: const EdgeInsets.symmetric(vertical: 4),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: ctrl.selectedCategory == cat
                              ? (ctrl.isDark
                                  ? AppTheme.primaryYellow.withAlpha(32)
                                  : const Color(0xFFFFFBEB))
                              : (ctrl.isDark
                                  ? AppTheme.darkCard
                                  : Colors.white),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: ctrl.selectedCategory == cat
                                ? AppTheme.primaryYellow
                                : (ctrl.isDark
                                    ? Colors.white12
                                    : const Color(0xFFE2E8F0)),
                            width: ctrl.selectedCategory == cat ? 2.2 : 1,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withAlpha(
                                ctrl.selectedCategory == cat
                                    ? (ctrl.isDark ? 65 : 18)
                                    : (ctrl.isDark ? 35 : 8),
                              ),
                              blurRadius: ctrl.selectedCategory == cat ? 10 : 5,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: Row(
                          children: [
                            VehicleArt3D(
                              category: cat,
                              width: 62,
                              height: 42,
                              podium: true,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    ctrl.isParcelMode
                                        ? '${cat.displayName} Parcel (≤${(rule?.parcelMaxWeightKg ?? 15).toInt()} kg)'
                                        : cat.displayName,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w900, fontSize: 15),
                                  ),
                                  Text(
                                    () {
                                      if (!allowed) {
                                        return 'Max ${rule?.maxTripDistanceKm.toInt() ?? 50} km — Choose Cab';
                                      }
                                      final list = ctrl.freeCaptainsFor(cat);
                                      if (list.isEmpty) {
                                        return 'No Available Captain';
                                      }
                                      final nearestKm = OsmService.haversineKm(
                                        ctrl.pickupLatLng,
                                        list.first.location,
                                      );
                                      return 'Captain Available (${list.length}) • Nearest $nearestKm km away';
                                    }(),
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: allowed
                                          ? AppTheme.mutedText
                                          : AppTheme.dangerRed,
                                      fontWeight: allowed
                                          ? FontWeight.normal
                                          : FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Text(
                              ctrl.dropLatLng == null || !serviceAvail
                                  ? '--'
                                  : '₹${ctrl.estimateFareFor(cat)}',
                              style: const TextStyle(
                                  fontWeight: FontWeight.w900, fontSize: 17),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }(),
                if (!ctrl.isParcelMode &&
                    cat == VehicleCategory.eRickshaw &&
                    ctrl.selectedCategory == VehicleCategory.eRickshaw)
                  Padding(
                    padding: const EdgeInsets.only(top: 2, bottom: 4),
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          ChoiceChip(
                            visualDensity: VisualDensity.compact,
                            label: const Text('Shared (Save 35%)',
                                style: TextStyle(fontSize: 12)),
                            selected: ctrl.isSharedERickshaw,
                            onSelected: (_) => ctrl.setSharedERickshaw(true),
                          ),
                          const SizedBox(width: 8),
                          ChoiceChip(
                            visualDensity: VisualDensity.compact,
                            label: const Text('Private E-Rickshaw',
                                style: TextStyle(fontSize: 12)),
                            selected: !ctrl.isSharedERickshaw,
                            onSelected: (_) => ctrl.setSharedERickshaw(false),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
              if (ctrl.distanceKm > 80)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    'Long distance (${ctrl.distanceKm} km) — verify Drop location!',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 11,
                      color: AppTheme.dangerRed,
                    ),
                  ),
                ),
              if (!ctrl.isServiceAvailableNearby)
                Container(
                  margin: const EdgeInsets.only(top: 6, bottom: 4),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppTheme.dangerRed.withAlpha(25),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppTheme.dangerRed),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.location_off, color: AppTheme.dangerRed, size: 18),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Service unavailable — 0 free Captains within pickup radius right now. Switch pickup location or check later.',
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      ActionChip(
                        visualDensity: VisualDensity.compact,
                        avatar: Icon(
                          ctrl.surgeEnabled
                              ? Icons.trending_up
                              : Icons.info_outline,
                          size: 15,
                          color: ctrl.surgeEnabled ? AppTheme.dangerRed : null,
                        ),
                        label: Text(
                          ctrl.surgeEnabled
                              ? 'Peak Surge Active • Breakup'
                              : 'Zero Surge • Fare Breakup',
                          style: const TextStyle(fontSize: 11),
                        ),
                        onPressed: () => _openFareBreakupSheet(ctrl),
                      ),
                      const SizedBox(width: 6),
                      ActionChip(
                        visualDensity: VisualDensity.compact,
                        avatar: const Icon(Icons.schedule, size: 15),
                        label: Text(
                          ctrl.scheduledFor == null
                              ? 'Ride Now / Schedule'
                              : 'Scheduled ${ctrl.scheduledFor!.hour.toString().padLeft(2, '0')}:${ctrl.scheduledFor!.minute.toString().padLeft(2, '0')}',
                          style: const TextStyle(fontSize: 11),
                        ),
                        onPressed: () => _pickScheduleTime(ctrl),
                      ),
                      const SizedBox(width: 6),
                      ActionChip(
                        visualDensity: VisualDensity.compact,
                        avatar: const Icon(Icons.person_add_alt_1, size: 15),
                        label: Text(
                          ctrl.riderName.isEmpty
                              ? 'For Someone Else'
                              : 'Rider: ${ctrl.riderName}',
                          style: const TextStyle(fontSize: 11),
                        ),
                        onPressed: () => _openBookForOtherDialog(ctrl),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _landmarkCtrl,
                onChanged: ctrl.setPickupLandmark,
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.flag_outlined, size: 18),
                  hintText: 'Exact Pickup Landmark (e.g. Gate 2 / SBI ATM)',
                ),
              ),
              if (ctrl.isParcelMode) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: ctrl.isDark
                        ? AppTheme.darkCard
                        : const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: ctrl.isDark
                          ? Colors.white12
                          : const Color(0xFFE2E8F0),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Parcel Receiver & Safety Details',
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 12.5,
                          color: ctrl.isDark ? Colors.white : AppTheme.charcoal,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _parcelRecvNameCtrl,
                              onChanged: (v) => ctrl.setParcelDetails(receiverName: v),
                              decoration: const InputDecoration(
                                isDense: true,
                                hintText: 'Receiver Name *',
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: _parcelRecvPhoneCtrl,
                              keyboardType: TextInputType.phone,
                              maxLength: 10,
                              onChanged: (v) => ctrl.setParcelDetails(receiverPhone: v),
                              decoration: const InputDecoration(
                                isDense: true,
                                hintText: 'Receiver Phone *',
                                counterText: '',
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          SizedBox(
                            width: 112,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Weight (kg)',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: ctrl.isDark ? Colors.white70 : AppTheme.mutedText,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                TextField(
                                  controller: _parcelWeightCtrl,
                                  keyboardType: TextInputType.number,
                                  onChanged: (v) => ctrl.setParcelDetails(
                                      weightKg: double.tryParse(v) ?? 3.0),
                                  decoration: const InputDecoration(
                                    isDense: true,
                                    hintText: '3',
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Who Pays',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: ctrl.isDark ? Colors.white70 : AppTheme.mutedText,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                DropdownButtonFormField<String>(
                                  value: ctrl.parcelPayer,
                                  isDense: true,
                                  items: const [
                                    DropdownMenuItem(value: 'sender', child: Text('Sender Pays')),
                                    DropdownMenuItem(value: 'receiver', child: Text('Receiver Pays')),
                                  ],
                                  onChanged: (v) => ctrl.setParcelDetails(payer: v ?? 'sender'),
                                  decoration: const InputDecoration(isDense: true),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _parcelDescCtrl,
                        onChanged: (v) => ctrl.setParcelDetails(description: v),
                        decoration: const InputDecoration(
                          isDense: true,
                          hintText: 'Packet item (e.g. Clothes / Box / Docs)',
                        ),
                      ),
                      const SizedBox(height: 4),
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        controlAffinity: ListTileControlAffinity.leading,
                        title: Text(
                          'I confirm parcel contains NO illegal, cash or hazardous items.',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: ctrl.isDark ? Colors.white70 : AppTheme.charcoal,
                          ),
                        ),
                        value: _parcelSafeAck,
                        onChanged: (v) => setState(() => _parcelSafeAck = v ?? false),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _promoCtrl,
                      decoration: InputDecoration(
                        hintText: ctrl.appliedPromoCode.isEmpty
                            ? 'Promo code (e.g. FIRST20)'
                            : '${ctrl.appliedPromoCode} (-₹${ctrl.promoDiscountAmount})',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: () async {
                      final err = await ctrl.applyPromoCode(_promoCtrl.text);
                      if (err != null && mounted) {
                        ScaffoldMessenger.of(context)
                            .showSnackBar(SnackBar(content: Text(err)));
                      }
                    },
                    child: const Text('Apply'),
                  ),
                ],
              ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          decoration: const BoxDecoration(
            border: Border(top: BorderSide(color: Color(0xFFE5E7EB))),
          ),
          child: Row(
            children: [
              InkWell(
                onTap: _openPaymentsSheet,
                child: Row(
                  children: [
                    Icon(
                      ctrl.paymentMethod == 'cash'
                          ? Icons.payments
                          : (ctrl.paymentMethod == 'upi'
                              ? Icons.qr_code_2
                              : Icons.account_balance_wallet),
                      size: 18,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      ctrl.paymentMethod.toUpperCase(),
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    const Icon(Icons.keyboard_arrow_up, size: 18),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton(
                  style: hasRoute && !serviceAvail
                      ? ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFE2E8F0),
                          foregroundColor: const Color(0xFF475569),
                        )
                      : null,
                  onPressed: _booking
                      ? null
                      : () async {
                          if (hasRoute && !serviceAvail) {
                            _showServiceUnavailableDialog();
                            return;
                          }
                          setState(() => _booking = true);
                          final err = await ctrl.bookRide(
                            parcelSafetyConfirmed: _parcelSafeAck,
                          );
                          if (mounted) {
                            setState(() => _booking = false);
                            if (err != null) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text(err)),
                              );
                            }
                          }
                        },
                  child: Text(
                    !hasRoute
                        ? (ctrl.isParcelMode ? 'Book Parcel' : AppStrings.get(lang, 'bookRide'))
                        : (!serviceAvail
                            ? 'Service unavailable in area'
                            : '${ctrl.isParcelMode ? 'Book Parcel' : AppStrings.get(lang, 'bookRide')} • ₹$fare'),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildActiveRidePanel(PassengerController ctrl, LiveRide ride) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: AppTheme.primaryYellow.withAlpha(70),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  ride.status.toUpperCase(),
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              const Spacer(),
              Text(
                ride.status == 'searching'
                    ? 'Ride Fare • ₹${ride.finalFare}'
                    : '${ride.rideCode} • ₹${ride.finalFare}',
                style:
                    const TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (ride.status == 'searching') ...[
            const LinearProgressIndicator(color: AppTheme.primaryYellowDark),
            const SizedBox(height: 12),
            Row(
              children: [
                const Icon(Icons.radar, color: AppTheme.primaryYellowDark),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Finding nearby ${ride.category.displayName} Captains... (${ctrl.searchingSecondsLeft}s)',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
          ] else if (ride.status == 'accepted' &&
              !ride.passengerConfirmed &&
              ride.assignedCaptain != null) ...[
            // 1-Minute Ride Acceptance Confirmation Panel
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: ctrl.isDark ? AppTheme.darkCard : Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppTheme.primaryYellow, width: 2),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Captain Found! Confirm Your Ride',
                          style: TextStyle(
                              fontWeight: FontWeight.w900, fontSize: 16),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: AppTheme.dangerRed,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          '00:${ctrl.confirmSecondsLeft.toString().padLeft(2, '0')}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w900,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(
                      radius: 26,
                      backgroundColor: const Color(0xFFF8FAFC),
                      backgroundImage: ride
                              .assignedCaptain!.profilePhotoUrl.isNotEmpty
                          ? NetworkImage(ride.assignedCaptain!.profilePhotoUrl)
                          : null,
                      child: ride.assignedCaptain!.profilePhotoUrl.isEmpty
                          ? VehicleArt3D(
                              category: ride.category, width: 34, height: 24)
                          : null,
                    ),
                    title: Text(
                      ride.assignedCaptain!.name,
                      style: const TextStyle(
                          fontWeight: FontWeight.w900, fontSize: 16),
                    ),
                    subtitle: Text(
                      '${ride.assignedCaptain!.vehicleModel} • ${ride.assignedCaptain!.vehicleNumber}\n★ ${ride.assignedCaptain!.rating} • ${ctrl.captainDistanceKm} km away (~${ctrl.captainEtaFormatted})',
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppTheme.dangerRed.withAlpha(25),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppTheme.dangerRed),
                    ),
                    child: const Text(
                      'Note: No refund will be issued once the ride is confirmed.',
                      style: TextStyle(
                        color: AppTheme.dangerRed,
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppTheme.dangerRed,
                            side: const BorderSide(color: AppTheme.dangerRed),
                          ),
                          onPressed: ctrl.cancelActiveRide,
                          child: const Text('Cancel'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.ecoGreen,
                            foregroundColor: Colors.white,
                          ),
                          onPressed: ctrl.confirmAcceptedRide,
                          child: const Text('Confirm Ride'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
          ] else if (ride.assignedCaptain != null) ...[
            if (ride.status == 'accepted' || ride.status == 'arriving') ...[
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 10),
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: AppTheme.ecoGreen.withAlpha(32),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppTheme.ecoGreen),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.timer_outlined,
                        color: AppTheme.ecoGreen, size: 26),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            ride.status == 'arriving' ||
                                    ctrl.captainDistanceKm <= 0.08
                                ? 'Captain has reached / arriving near you!'
                                : 'Captain arriving in ${ctrl.captainEtaFormatted}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 15,
                              color: AppTheme.ecoGreen,
                            ),
                          ),
                          Text(
                            '${ctrl.captainDistanceKm} km away • Live Captain GPS tracking on map',
                            style: const TextStyle(
                                fontSize: 12, color: AppTheme.mutedText),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: AppTheme.ecoGreen,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        ctrl.captainEtaFormatted,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                          fontSize: 15,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(
                radius: 24,
                backgroundColor: const Color(0xFFF8FAFC),
                backgroundImage: ride.assignedCaptain!.profilePhotoUrl.isNotEmpty
                    ? NetworkImage(ride.assignedCaptain!.profilePhotoUrl)
                    : null,
                child: ride.assignedCaptain!.profilePhotoUrl.isEmpty
                    ? VehicleArt3D(
                        category: ride.category, width: 34, height: 24)
                    : null,
              ),
              title: Text(
                ride.assignedCaptain!.name,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              subtitle: Text(
                '${ride.assignedCaptain!.vehicleModel} • ${ride.assignedCaptain!.vehicleNumber} • ★${ride.assignedCaptain!.rating}',
              ),
              trailing: IconButton(
                onPressed: () => ctrl.callNumber(ride.assignedCaptain!.phone),
                icon: const Icon(Icons.call, color: AppTheme.ecoGreen),
              ),
            ),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.charcoal,
                borderRadius: BorderRadius.circular(14),
                border: ride.status == 'started'
                    ? Border.all(color: AppTheme.ecoGreen, width: 1.5)
                    : null,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      ride.status == 'started'
                          ? 'Smart Drop PIN (Updated after Pickup — share only if Captain asks to end ride):'
                          : 'Share this Pickup OTP with Captain to start trip:',
                      style: const TextStyle(color: Colors.white70, fontSize: 12),
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: ride.status == 'started'
                          ? AppTheme.ecoGreen
                          : AppTheme.primaryYellow,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      ride.status == 'started' && ride.dropOtp.isNotEmpty
                          ? ride.dropOtp
                          : ride.otp,
                      style: TextStyle(
                        color: ride.status == 'started'
                            ? Colors.white
                            : AppTheme.charcoal,
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 3,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
          ],
          Text('${ride.pickupName} → ${ride.dropName} (${ride.distanceKm} km)'),
          if (ride.isParcel) ...[
            const SizedBox(height: 4),
            Text(
              'Parcel (${ride.parcelWeightKg} kg) → ${ride.receiverName} (${ride.receiverPhone}) • Payer: ${ride.parcelPayer.toUpperCase()}',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppTheme.accentBlue),
            ),
          ],
          const SizedBox(height: 12),
          if (ride.status != 'searching' &&
              ride.paymentMethod == 'upi' &&
              ride.paymentStatus != 'paid') ...[
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.accentBlue,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: () async {
                  final res = await ctrl.createOnlinePaymentOrder(
                    amount: ride.finalFare,
                    purpose: ride.isParcel ? 'parcel_payment' : 'ride_payment',
                    rideId: ride.id,
                  );
                  if (res.error != null) {
                    if (mounted) {
                      ScaffoldMessenger.of(context)
                          .showSnackBar(SnackBar(content: Text(res.error!)));
                    }
                    return;
                  }
                  if (res.paymentUrl != null && mounted) {
                    await InAppPaymentScreen.open(
                      context,
                      paymentUrl: res.paymentUrl!,
                      title: 'Pay ₹${ride.finalFare}',
                    );
                    if (mounted) {
                      final ok = await ctrl.verifyPaymentOrder(rideId: ride.id);
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(ok
                                ? 'Payment verified! Paid successfully.'
                                : 'Checking payment status — tap Verify again if needed.'),
                          ),
                        );
                      }
                    }
                  }
                },
                icon: const Icon(Icons.qr_code_2),
                label: Text(
                  'Pay ₹${ride.finalFare} Online (In-App)',
                  style: const TextStyle(fontWeight: FontWeight.w900),
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
          if (ride.status == 'started' || ride.status != 'started')
            Row(
              children: [
                if (ride.status == 'started') ...[
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: ctrl.shareLiveLocationOnWhatsApp,
                      icon: const Icon(Icons.share,
                          size: 16, color: AppTheme.ecoGreen),
                      label: const Text('Track Live'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                          foregroundColor: AppTheme.dangerRed),
                      onPressed: _openSosSheet,
                      icon: const Icon(Icons.sos),
                      label: const Text('SOS'),
                    ),
                  ),
                ],
                if (ride.status != 'started')
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.dangerRed,
                        side: const BorderSide(color: AppTheme.dangerRed),
                      ),
                      onPressed: ctrl.cancelActiveRide,
                      icon: const Icon(Icons.close, size: 17),
                      label: const Text('Cancel Ride'),
                    ),
                  ),
              ],
            ),
          if (ride.assignedCaptain != null) ...[
            const SizedBox(height: 12),
            const Text('Quick Chat with Captain',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
            const SizedBox(height: 6),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final msg in [
                    'Main bahar aa raha hoon',
                    'Gate par khada hoon',
                    'Jaldi aaiye please',
                    'Call kijiye',
                  ])
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ActionChip(
                        label: Text(msg, style: const TextStyle(fontSize: 11)),
                        onPressed: () => ctrl.sendQuickChat(msg),
                      ),
                    ),
                ],
              ),
            ),
            if (ride.quickChat.isNotEmpty) ...[
              const SizedBox(height: 6),
              for (final c in ride.quickChat.reversed.take(3))
                Text(
                  '${c['sender'] == 'passenger' ? 'You' : 'Captain'}: ${c['text']}',
                  style: const TextStyle(fontSize: 12, color: AppTheme.mutedText),
                ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildCompletedPaymentPanel(
      PassengerController ctrl, LiveRide ride) {
    final cardBg = ctrl.isDark ? AppTheme.darkCard : const Color(0xFFF8FAFC);
    final borderClr = ctrl.isDark ? Colors.white12 : const Color(0xFFE2E8F0);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.check_circle, color: AppTheme.ecoGreen, size: 26),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Ride Completed • Payment Summary',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w900),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppTheme.primaryYellow.withAlpha(45),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: AppTheme.primaryYellowDark),
                ),
                child: Text(
                  ride.rideCode,
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: borderClr),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Booked Distance', style: TextStyle(fontSize: 12.5, color: AppTheme.mutedText)),
                    Text('${ride.distanceKm} km', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                  ],
                ),
                if (ride.actualDistanceKm != null) ...[
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Actual Distance', style: TextStyle(fontSize: 12.5, color: AppTheme.mutedText)),
                      Text('${ride.actualDistanceKm} km', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                    ],
                  ),
                ],
                if (ride.extraKmFare > 0) ...[
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Over-KM Extra Charge', style: TextStyle(fontSize: 12.5, color: AppTheme.dangerRed, fontWeight: FontWeight.w700)),
                      Text('+₹${ride.extraKmFare}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: AppTheme.dangerRed)),
                    ],
                  ),
                ],
                const Divider(height: 18),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Final Total', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                    Text(
                      '₹${ride.finalFare}',
                      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: AppTheme.ecoGreen),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          const Text(
            'Pay online via Verified Gateway or ask Captain to switch to Cash:',
            style: TextStyle(fontSize: 12, color: AppTheme.mutedText),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () async {
                final res = await ctrl.createOnlinePaymentOrder(
                  amount: ride.finalFare,
                  purpose: ride.isParcel ? 'parcel_payment' : 'ride_payment',
                  rideId: ride.id,
                );
                if (res.error != null) {
                  if (mounted) {
                    ScaffoldMessenger.of(context)
                        .showSnackBar(SnackBar(content: Text(res.error!)));
                  }
                  return;
                }
                if (res.paymentUrl != null && mounted) {
                  await InAppPaymentScreen.open(
                    context,
                    paymentUrl: res.paymentUrl!,
                    title: 'Pay ₹${ride.finalFare}',
                  );
                  if (mounted) {
                    final ok = await ctrl.verifyPaymentOrder(rideId: ride.id);
                    if (mounted && ok) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Payment Verified! Thank you for riding GoTurant.'),
                        ),
                      );
                    }
                  }
                }
              },
              icon: const Icon(Icons.qr_code_scanner),
              label: Text('Pay ₹${ride.finalFare} Online'),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _verifyingPay
                      ? null
                      : () async {
                          setState(() => _verifyingPay = true);
                          final ok = await ctrl.verifyPaymentOrder(rideId: ride.id);
                          if (!mounted) return;
                          setState(() => _verifyingPay = false);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(ok
                                  ? 'Payment Verified! Thank you for riding GoTurant.'
                                  : 'Online payment not verified yet. If paying Cash, tell Captain to switch to Cash.'),
                            ),
                          );
                        },
                  child: Text(_verifyingPay ? 'Checking...' : 'Verify Paid'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: ctrl.dismissCompletedPaymentPanel,
                  icon: const Icon(Icons.home_outlined, size: 17),
                  label: const Text('Back to Home', overflow: TextOverflow.ellipsis),
                ),
              ),
            ],
          ),
          const Divider(height: 16),
          const Text(
            'Rate Your Captain',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              for (int i = 1; i <= 5; i++)
                IconButton(
                  onPressed: () => setState(() => _ratingStars = i),
                  icon: Icon(
                    i <= _ratingStars ? Icons.star : Icons.star_border,
                    color: AppTheme.primaryYellow,
                    size: 28,
                  ),
                ),
            ],
          ),
          TextField(
            controller: _reviewCtrl,
            decoration: const InputDecoration(
              hintText: 'Optional feedback (Safe driving, polite...)',
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed: () async {
                await ctrl.submitRideRating(
                    ride.id, ride.captainId, _ratingStars, _reviewCtrl.text);
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                        content: Text('Thanks for rating your Captain!')),
                  );
                }
              },
              child: const Text('Submit Rating'),
            ),
          ),
        ],
      ),
    );
  }
}

class _PopularPlaceCard extends StatelessWidget {
  final String title;
  final IconData? icon;
  final Widget? artWidget;
  final Color color;
  final VoidCallback onTap;

  const _PopularPlaceCard({
    required this.title,
    this.icon,
    this.artWidget,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: isDark ? AppTheme.darkCard : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isDark
                ? AppTheme.primaryYellow.withAlpha(80)
                : const Color(0xFFE5E7EB),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                        fontWeight: FontWeight.w800, fontSize: 14),
                  ),
                ),
                CircleAvatar(
                  radius: 13,
                  backgroundColor: AppTheme.primaryYellow,
                  child: const Icon(Icons.chevron_right,
                      size: 18, color: AppTheme.charcoal),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              height: 62,
              width: double.infinity,
              decoration: BoxDecoration(
                color: color.withAlpha(25),
                borderRadius: BorderRadius.circular(12),
              ),
              alignment: Alignment.center,
              child: artWidget ?? Icon(icon ?? Icons.place, size: 38, color: color),
            ),
          ],
        ),
      ),
    );
  }
}
