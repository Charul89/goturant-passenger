import 'package:flutter/services.dart';

class NativeBridgeService {
  NativeBridgeService._();

  static const MethodChannel _channel = MethodChannel('in.goturant/native');
  static void Function(String rideId)? _onAcceptRideCallback;
  static bool _handlerRegistered = false;

  static void registerAcceptCallback(void Function(String rideId) cb) {
    _onAcceptRideCallback = cb;
    if (!_handlerRegistered) {
      _handlerRegistered = true;
      _channel.setMethodCallHandler((call) async {
        if (call.method == 'onAcceptRide' && call.arguments is String) {
          _onAcceptRideCallback?.call(call.arguments as String);
        }
      });
    }
  }

  static Future<String> getApkCachePath() async {
    try {
      final path = await _channel.invokeMethod<String>('getApkCachePath');
      return path ?? '';
    } catch (_) {
      return '';
    }
  }

  static Future<bool> canInstallPackages() async {
    try {
      return await _channel.invokeMethod<bool>('canInstallPackages') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<String> installApk(String filePath) async {
    try {
      return await _channel.invokeMethod<String>('installApk', {'path': filePath}) ?? 'error';
    } catch (e) {
      return 'error: $e';
    }
  }

  static Future<void> speakHindi(String text) async {
    try {
      await _channel.invokeMethod('speakHindi', {'text': text});
    } catch (_) {}
  }

  static Future<void> setAppInForeground(bool isForeground) async {
    try {
      await _channel.invokeMethod('setAppInForeground', {'isForeground': isForeground});
    } catch (_) {}
  }

  static Future<bool> hasOverlayPermission() async {
    try {
      return await _channel.invokeMethod<bool>('hasOverlayPermission') ?? true;
    } catch (_) {
      return true;
    }
  }

  static Future<void> requestOverlayPermission() async {
    try {
      await _channel.invokeMethod('requestOverlayPermission');
    } catch (_) {}
  }

  static Future<bool> canUseFullScreenIntent() async {
    try {
      return await _channel.invokeMethod<bool>('canUseFullScreenIntent') ?? true;
    } catch (_) {
      return true;
    }
  }

  static Future<void> openFullScreenIntentSettings() async {
    try {
      await _channel.invokeMethod('openFullScreenIntentSettings');
    } catch (_) {}
  }

  static Future<void> startBackgroundMonitor({
    required String supabaseUrl,
    required String supabaseKey,
    required String role,
    required String entityId,
    required String profileId,
    String vehicleCategory = '',
    double lat = 26.465,
    double lng = 79.515,
    double maxRadiusKm = 6.0,
  }) async {
    try {
      await _channel.invokeMethod('startBackgroundMonitor', {
        'supabaseUrl': supabaseUrl,
        'supabaseKey': supabaseKey,
        'role': role,
        'entityId': entityId,
        'profileId': profileId,
        'vehicleCategory': vehicleCategory,
        'lat': lat,
        'lng': lng,
        'maxRadiusKm': maxRadiusKm,
      });
    } catch (_) {}
  }

  static Future<void> stopBackgroundMonitor() async {
    try {
      await _channel.invokeMethod('stopBackgroundMonitor');
    } catch (_) {}
  }

  static Future<String> consumePendingAcceptRideId() async {
    try {
      return await _channel.invokeMethod<String>('consumePendingAcceptRideId') ?? '';
    } catch (_) {
      return '';
    }
  }

  static Future<void> showBigBroadcast({
    required String title,
    required String body,
  }) async {
    try {
      await _channel.invokeMethod('showBigBroadcast', {'title': title, 'body': body});
    } catch (_) {}
  }
}
