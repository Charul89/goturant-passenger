import 'package:permission_handler/permission_handler.dart';

/// Requests required runtime permissions (Location, Notifications, Photos/Storage) on Android & iOS.
class AppPermissionService {
  AppPermissionService._();

  static Future<Map<Permission, PermissionStatus>> requestPassengerPermissions() async {
    return await [
      Permission.locationWhenInUse,
      Permission.notification,
      Permission.photos,
      Permission.microphone,
    ].request();
  }
}
