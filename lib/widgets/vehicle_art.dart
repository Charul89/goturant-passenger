import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../core/theme/app_theme.dart';
import '../models/passenger_models.dart';

/// Shared website-matched yellow oval brand pill for GoTurant.
class GoTurantOvalBadge extends StatelessWidget {
  final String label;
  final String? sublabel;
  final double fontSize;

  const GoTurantOvalBadge({
    super.key,
    this.label = 'GoTurant',
    this.sublabel,
    this.fontSize = 18,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: sublabel != null ? 16 : 16,
        vertical: sublabel != null ? 6 : 7,
      ),
      decoration: BoxDecoration(
        color: AppTheme.primaryYellow,
        borderRadius: BorderRadius.circular(999),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFFFCA20).withAlpha(80),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: TextStyle(
              color: const Color(0xFF111827),
              fontWeight: FontWeight.w900,
              fontSize: fontSize,
              letterSpacing: -0.5,
              height: 1.05,
            ),
          ),
          if (sublabel != null)
            Text(
              sublabel!,
              style: const TextStyle(
                color: Color(0xFF111827),
                fontWeight: FontWeight.w800,
                fontSize: 9.5,
                letterSpacing: 0.4,
                height: 1.1,
              ),
            ),
        ],
      ),
    );
  }
}

/// 3D-shaded vehicle art matching the GoTurant website Our Services visuals.
class VehicleArt3D extends StatelessWidget {
  final VehicleCategory category;
  final double width;
  final double height;
  final bool podium;

  const VehicleArt3D({
    super.key,
    required this.category,
    this.width = 66,
    this.height = 46,
    this.podium = false,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final art = SvgPicture.asset(
      category.svgAsset,
      width: width,
      height: height,
      fit: BoxFit.contain,
    );
    if (!podium) return art;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E1E24) : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(isDark ? 65 : 14),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: art,
    );
  }
}

/// 3D Cardboard Parcel Box art matching GoTurant Web & Rapido Parcel card.
class ParcelBoxArt3D extends StatelessWidget {
  final double width;
  final double height;

  const ParcelBoxArt3D({
    super.key,
    this.width = 88,
    this.height = 60,
  });

  @override
  Widget build(BuildContext context) {
    return SvgPicture.asset(
      'assets/images/service_parcel.svg',
      width: width,
      height: height,
      fit: BoxFit.contain,
    );
  }
}

/// Crisp 3D-shaded Bus & Train illustrations for Popular Places cards.
class BusArt3D extends StatelessWidget {
  final double width;
  final double height;

  const BusArt3D({super.key, this.width = 72, this.height = 48});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size(width, height),
      painter: _Bus3DPainter(),
    );
  }
}

class TrainArt3D extends StatelessWidget {
  final double width;
  final double height;

  const TrainArt3D({super.key, this.width = 76, this.height = 48});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size(width, height),
      painter: _Train3DPainter(),
    );
  }
}

class _Bus3DPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Ground drop shadow
    canvas.drawOval(
      Rect.fromCenter(center: Offset(w * 0.5, h * 0.88), width: w * 0.82, height: h * 0.16),
      Paint()..color = Colors.black.withAlpha(38),
    );

    // 3D Top roof perspective highlight
    final roof = Path()
      ..moveTo(w * 0.16, h * 0.24)
      ..lineTo(w * 0.30, h * 0.13)
      ..lineTo(w * 0.86, h * 0.13)
      ..lineTo(w * 0.78, h * 0.24)
      ..close();
    canvas.drawPath(
      roof,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFFFFE566), Color(0xFFFFCA20)],
        ).createShader(Rect.fromLTWH(0, 0, w, h)),
    );

    // Side dark depth panel
    final sidePanel = Path()
      ..moveTo(w * 0.78, h * 0.24)
      ..lineTo(w * 0.86, h * 0.13)
      ..lineTo(w * 0.88, h * 0.65)
      ..lineTo(w * 0.78, h * 0.78)
      ..close();
    canvas.drawPath(sidePanel, Paint()..color = const Color(0xFFD97706));

    // Main front/left 3D bus body
    final bodyRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.12, h * 0.23, w * 0.67, h * 0.55),
      const Radius.circular(8),
    );
    canvas.drawRRect(
      bodyRect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFFCA20), Color(0xFFF59E0B)],
        ).createShader(Rect.fromLTWH(0, h * 0.2, w, h * 0.6)),
    );

    // Blue accent stripe
    canvas.drawRect(
      Rect.fromLTWH(w * 0.12, h * 0.57, w * 0.67, h * 0.09),
      Paint()..color = const Color(0xFF1D4ED8),
    );

    // Windows
    final winPaint = Paint()..color = const Color(0xFF0F172A);
    for (int i = 0; i < 3; i++) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(w * (0.17 + i * 0.19), h * 0.29, w * 0.15, h * 0.22),
          const Radius.circular(3),
        ),
        winPaint,
      );
    }

    // Headlight & wheels
    canvas.drawCircle(Offset(w * 0.17, h * 0.69), w * 0.032, Paint()..color = Colors.white);
    for (final wx in [0.27, 0.66]) {
      canvas.drawCircle(Offset(w * wx, h * 0.79), w * 0.085, Paint()..color = const Color(0xFF111827));
      canvas.drawCircle(Offset(w * wx, h * 0.79), w * 0.038, Paint()..color = const Color(0xFFE5E7EB));
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _Train3DPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Track rail base
    canvas.drawLine(
      Offset(w * 0.08, h * 0.87),
      Offset(w * 0.92, h * 0.76),
      Paint()
        ..color = const Color(0xFF475569)
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round,
    );

    // 3D train top & side perspective body
    final roof = Path()
      ..moveTo(w * 0.16, h * 0.25)
      ..lineTo(w * 0.56, h * 0.14)
      ..lineTo(w * 0.90, h * 0.18)
      ..lineTo(w * 0.48, h * 0.28)
      ..close();
    canvas.drawPath(roof, Paint()..color = const Color(0xFFCBD5E1));

    final side = Path()
      ..moveTo(w * 0.48, h * 0.28)
      ..lineTo(w * 0.90, h * 0.18)
      ..lineTo(w * 0.90, h * 0.66)
      ..lineTo(w * 0.48, h * 0.78)
      ..close();
    canvas.drawPath(
      side,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFF2563EB), Color(0xFF1E3A8A)],
        ).createShader(Rect.fromLTWH(w * 0.45, 0, w * 0.5, h)),
    );

    // Sleek yellow/orange stripe along side
    final stripe = Path()
      ..moveTo(w * 0.48, h * 0.54)
      ..lineTo(w * 0.90, h * 0.43)
      ..lineTo(w * 0.90, h * 0.50)
      ..lineTo(w * 0.48, h * 0.62)
      ..close();
    canvas.drawPath(stripe, Paint()..color = const Color(0xFFFFCA20));

    // Aerodynamic Train Nose (Front 3D curve)
    final nose = Path()
      ..moveTo(w * 0.12, h * 0.72)
      ..quadraticBezierTo(w * 0.10, h * 0.34, w * 0.22, h * 0.24)
      ..lineTo(w * 0.48, h * 0.28)
      ..lineTo(w * 0.48, h * 0.78)
      ..close();
    canvas.drawPath(
      nose,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFF8FAFC), Color(0xFF94A3B8)],
        ).createShader(Rect.fromLTWH(w * 0.1, h * 0.2, w * 0.4, h * 0.6)),
    );

    // Front cockpit windshield
    final shield = Path()
      ..moveTo(w * 0.19, h * 0.36)
      ..lineTo(w * 0.43, h * 0.32)
      ..lineTo(w * 0.43, h * 0.50)
      ..lineTo(w * 0.17, h * 0.52)
      ..close();
    canvas.drawPath(shield, Paint()..color = const Color(0xFF0F172A));

    // Side passenger windows
    for (int i = 0; i < 3; i++) {
      final wx = w * (0.54 + i * 0.11);
      final wy = h * (0.34 - i * 0.03);
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(wx, wy, w * 0.08, h * 0.13), const Radius.circular(2)),
        Paint()..color = const Color(0xFFE0F2FE),
      );
    }

    // LED headlight
    canvas.drawCircle(Offset(w * 0.24, h * 0.66), w * 0.04, Paint()..color = const Color(0xFFFFCA20));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
