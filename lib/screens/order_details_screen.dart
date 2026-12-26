import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/theme/app_theme.dart';
import '../state/passenger_controller.dart';
import '../widgets/help_pill_button.dart';

class OrderDetailsScreen extends StatelessWidget {
  final Map<String, dynamic> ride;

  const OrderDetailsScreen({super.key, required this.ride});

  String _formatDateTime(String? raw) {
    final dt = DateTime.tryParse(raw ?? '')?.toLocal();
    if (dt == null) return '';
    final hr = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final min = dt.minute.toString().padLeft(2, '0');
    final ap = dt.hour >= 12 ? 'pm' : 'am';
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '$hr:$min $ap | ${dt.day} ${months[dt.month - 1]}, ${dt.year}';
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = context.watch<PassengerController>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final rideCode = (ride['ride_code'] ?? '').toString();
    final isParcel = (ride['booking_type'] ?? 'ride') == 'parcel';
    final catRaw = (ride['vehicle_category'] ?? 'e_rickshaw').toString();
    final catLabel = switch (catRaw) {
      'e_rickshaw' => 'E-Rickshaw',
      'auto' => 'Auto',
      'bike' => 'Bike',
      'cab_non_ac' => 'Cab Non-AC',
      'cab' => 'Cab AC',
      'cab_suv' => 'Cab SUV',
      _ => 'Ride',
    };
    final status = (ride['status'] ?? 'completed').toString();
    final statusCap = status.isEmpty
        ? 'Completed'
        : '${status[0].toUpperCase()}${status.substring(1)}';
    final fare = (ride['final_fare'] as num? ?? 0).toInt();
    final km = (ride['actual_distance_km'] ?? ride['distance_km'] ?? 0).toDouble();
    final dur = (ride['duration_min'] as num? ?? 0).toInt();
    final mins = dur > 0 ? dur : (km * 3).round().clamp(2, 180);
    final pickupKm = (ride['pickup_distance_km'] as num? ?? 0.5).toDouble();
    final pm = (ride['payment_method'] ?? 'cash').toString().toUpperCase();
    final ps = (ride['payment_status'] ?? 'pending').toString().toUpperCase();
    final dtLabel = _formatDateTime((ride['completed_at'] ?? ride['created_at'])?.toString());

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '$catLabel ${isParcel ? 'Parcel' : 'Order'} details',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
            ),
            if (dtLabel.isNotEmpty)
              Text(
                dtLabel,
                style: const TextStyle(fontSize: 11, color: AppTheme.mutedText, fontWeight: FontWeight.w600),
              ),
          ],
        ),
        actions: [
          HelpPillButton(
            onPressed: () => showGoTurantHelpSheet(
              context: context,
              supportEmail: ctrl.supportEmail,
              supportPhone: ctrl.supportPhone,
              officeAddress: ctrl.officeAddress,
              rideCode: rideCode,
              sourceScreen: 'passenger_order_details',
              onSubmitTicket: ctrl.submitSupportTicket,
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          Card(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Order ID : #$rideCode',
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                      ),
                      if (isParcel)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: AppTheme.primaryYellow.withAlpha(65),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Text(
                            'PARCEL',
                            style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    statusCap,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 14,
                      color: status == 'cancelled' ? AppTheme.dangerRed : AppTheme.ecoGreen,
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Total Fare',
                    style: TextStyle(fontSize: 13, color: AppTheme.mutedText, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '₹$fare',
                    style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${km.toStringAsFixed(2)} km  •  $mins min',
                    style: const TextStyle(fontSize: 13, color: AppTheme.mutedText, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      const Icon(Icons.check_circle, color: AppTheme.ecoGreen, size: 18),
                      const SizedBox(width: 6),
                      Text(
                        'Zero Surge • $pm ($ps)',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.ecoGreen,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Estimated Route',
                    style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Column(
                        children: [
                          Icon(Icons.circle, size: 10, color: isDark ? Colors.white : Colors.black87),
                          Container(width: 1.5, height: 42, color: Colors.grey.shade400),
                          Icon(Icons.arrow_downward, size: 14, color: isDark ? Colors.white : Colors.black87),
                        ],
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Pickup ${pickupKm.toStringAsFixed(1)} km',
                              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                            ),
                            Text(
                              (ride['pickup_name'] ?? '').toString(),
                              style: const TextStyle(fontSize: 13, color: AppTheme.mutedText),
                            ),
                            if ((ride['pickup_landmark'] ?? '').toString().trim().isNotEmpty)
                              Text(
                                'Landmark: ${ride['pickup_landmark']}',
                                style: const TextStyle(fontSize: 11, color: AppTheme.accentBlue, fontWeight: FontWeight.w700),
                              ),
                            const SizedBox(height: 16),
                            Text(
                              'Drop ${km.toStringAsFixed(2)} km',
                              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                            ),
                            Text(
                              (ride['drop_name'] ?? '').toString(),
                              style: const TextStyle(fontSize: 13, color: AppTheme.mutedText),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (isParcel) ...[
            const SizedBox(height: 12),
            Card(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Parcel Details', style: TextStyle(fontWeight: FontWeight.w900)),
                    const SizedBox(height: 6),
                    Text('Receiver: ${ride['receiver_name'] ?? '-'} (${ride['receiver_phone'] ?? '-'})'),
                    Text('Weight: ${ride['parcel_weight_kg'] ?? 0} kg • Payer: ${(ride['parcel_payer'] ?? 'sender').toString().toUpperCase()}'),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () {
                    final receipt = [
                      'GoTurant Trip Receipt',
                      'Order: #$rideCode ($catLabel ${isParcel ? 'Parcel' : 'Ride'})',
                      'Date: $dtLabel',
                      'Status: $statusCap',
                      'From: ${ride['pickup_name'] ?? ''}',
                      'To: ${ride['drop_name'] ?? ''}',
                      'Distance: ${km.toStringAsFixed(2)} km',
                      'Total Fare: ₹$fare ($pm - $ps)',
                      'Zero Surge • Support: ${ctrl.supportPhone}',
                    ].join('\n');
                    Clipboard.setData(ClipboardData(text: receipt));
                    final wa = Uri.parse(
                        'https://wa.me/?text=${Uri.encodeComponent(receipt)}');
                    launchUrl(wa, mode: LaunchMode.externalApplication);
                  },
                  icon: const Icon(Icons.receipt_long_outlined),
                  label: const Text('Share Receipt'),
                ),
              ),
              const SizedBox(width: 10),
              if (ride['pickup_lat'] != null &&
                  ride['pickup_lng'] != null &&
                  ride['drop_lat'] != null &&
                  ride['drop_lng'] != null)
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () async {
                      await ctrl.setPickupPlace(
                        (ride['pickup_name'] ?? 'Pickup').toString(),
                        LatLng(
                          (ride['pickup_lat'] as num).toDouble(),
                          (ride['pickup_lng'] as num).toDouble(),
                        ),
                      );
                      await ctrl.setDropPlace(
                        (ride['drop_name'] ?? 'Drop').toString(),
                        LatLng(
                          (ride['drop_lat'] as num).toDouble(),
                          (ride['drop_lng'] as num).toDouble(),
                        ),
                      );
                      if (context.mounted) {
                        Navigator.of(context).popUntil((r) => r.isFirst);
                      }
                    },
                    icon: const Icon(Icons.repeat),
                    label: const Text('Rebook Trip'),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
