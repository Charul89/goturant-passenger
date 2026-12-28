import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide LaunchMode;
import 'package:supabase_flutter/supabase_flutter.dart' as sb show LaunchMode;
import 'package:url_launcher/url_launcher.dart';
import '../core/config/app_config.dart';
import '../core/localization/app_strings.dart';
import '../models/passenger_models.dart';
import '../services/native_bridge_service.dart';
import '../services/osm_service.dart';
import '../services/permission_service.dart';

class PassengerController extends ChangeNotifier {
  static String friendlyErrorMessage(
    Object error, {
    String fallback = 'Something went wrong. Please try again.',
  }) {
    if (error is AuthException) {
      final lowerMsg = error.message.toLowerCase();
      if (lowerMsg.contains('provider') && lowerMsg.contains('not enabled')) {
        return 'Google Sign-In is being activated on the server. Please try again shortly.';
      }
      if (lowerMsg.contains('access_denied') || lowerMsg.contains('cancel')) {
        return 'Google Sign-In was cancelled.';
      }
      return error.message.trim().isNotEmpty ? error.message.trim() : fallback;
    }
    if (error is FunctionException) {
      final details = error.details;
      if (details is Map && details['error'] != null) {
        final msg = details['error'].toString().trim();
        final lowerMsg = msg.toLowerCase();
        if (msg.isNotEmpty &&
            !lowerMsg.contains('cashfree') &&
            !lowerMsg.contains('razorpay') &&
            !lowerMsg.contains('owner vault') &&
            !lowerMsg.contains('owner panel') &&
            !lowerMsg.contains('kyc')) {
          return msg;
        }
      }
      return fallback;
    }
    if (error is PostgrestException) {
      final msg = error.message.trim();
      final lowerMsg = msg.toLowerCase();
      if (lowerMsg.contains('socketexception') ||
          lowerMsg.contains('failed host lookup') ||
          lowerMsg.contains('timed out')) {
        return 'Network connection interrupted. Please check your internet and try again.';
      }
      if (msg.isNotEmpty) return msg;
      return fallback;
    }
    final raw = error.toString().trim();
    if (raw.isEmpty) return fallback;
    final lower = raw.toLowerCase();
    if (lower.contains('socketexception') ||
        lower.contains('clientexception') ||
        lower.contains('connection reset') ||
        lower.contains('timed out') ||
        lower.contains('failed host lookup') ||
        lower.contains('errno')) {
      return 'Network connection interrupted. Please check your internet and try again.';
    }
    if (lower.contains('cashfree') ||
        lower.contains('razorpay') ||
        lower.contains('owner vault') ||
        lower.contains('owner panel') ||
        lower.contains('kyc') ||
        lower.contains('link_creation') ||
        lower.contains('gateway')) {
      return 'Online payment is temporarily unavailable. Please try again later or pay via cash.';
    }
    if (lower.contains('exception') ||
        lower.contains('uri=') ||
        lower.contains('port =') ||
        lower.contains('http')) {
      return fallback;
    }
    return raw;
  }

  final Random _random = Random();
  Timer? _resendTimer;
  Timer? _pollTimer;
  Timer? _etaTickTimer;
  Timer? _confirmTimer;
  Timer? _searchTimer;
  StreamSubscription<Position>? _gpsSub;
  StreamSubscription<AuthState>? _authSub;
  final AudioPlayer _confirmAlertPlayer = AudioPlayer();
  String _lastAcceptedAlertRideId = '';
  int _confirmSecondsLeft = 60;
  int _searchingSecondsLeft = 90;
  String? _rideNotice;
  Map<String, String>? _searchExpiredPrompt;
  String _lastRetryBookingType = 'ride';
  DateTime? _scheduledFor;
  String _riderName = '';
  String _riderPhone = '';

  bool _initializing = true;
  bool _backendConfigured = false;
  bool _gpsDisabled = false;
  bool _gpsBannerDismissed = false;
  bool _useNativeLocationManager = false;
  bool _triedPlayServicesAccuracyOnce = false;
  bool _askedLocPermissionOnce = false;
  bool _gpsUpdating = false;
  DateTime? _lastAccuracyPromptAt;
  String _supabaseUrl = AppConfig.supabaseUrl;
  String _supabaseAnonKey = AppConfig.supabaseAnonKey;

  AppLanguage _language = AppLanguage.en;
  bool _isDark = false;
  PassengerProfile? _profile;
  String _pendingPhone = '';
  String _otpChannel = 'sms';
  int _resendSeconds = 0;
  String _pendingGoogleEmail = '';
  String _pendingGoogleName = '';
  bool _needsGooglePhone = false;
  String? _googleAuthError;

  LatLng _pickupLatLng = const LatLng(26.4650, 79.5150);
  String _pickupName = 'Detecting current GPS...';
  LatLng? _dropLatLng;
  String _dropName = '';
  List<LatLng> _routePoints = [];
  double _distanceKm = 0.0;

  VehicleCategory _selectedCategory = VehicleCategory.eRickshaw;
  bool _isSharedERickshaw = true;
  String _paymentMethod = 'cash';
  String _appliedPromoCode = '';
  int _promoDiscountAmount = 0;

  String _companyUpiId = '';
  String _googlePlacesApiKey = '';
  int _referralBonusAmount = 50;
  int _referralRequiredRides = 2;
  String _latestVersion = AppConfig.appVersionName;
  int _latestVersionCode = AppConfig.appVersionCode;
  String _apkUrl = '';
  String _captainApkUrl = '';
  String _playStoreUrl = '';
  String _releaseNotes = '';
  bool _otaDismissed = false;
  String _supportEmail = 'support@goturant.dpdns.org';
  String _supportPhone = '+919236780472';
  String _officeAddress = 'Faridapur, Kasolar, Kanpur Dehat, 209715, Uttar Pradesh';
  String _activePaymentGateway = 'manual';
  bool _surgeEnabled = false;
  double _maxSurgeMultiplier = 1.5;
  bool _mapplsEnabled = false;

  String _bookingType = 'ride';
  String _pickupLandmark = '';
  String _receiverName = '';
  String _receiverPhone = '';
  double _parcelWeightKg = 3.0;
  String _parcelDescription = '';
  String _parcelPayer = 'sender';
  String _lastPaymentOrderRef = '';
  String _lastBroadcastIso = '';
  bool _aiAssistantEnabled = true;
  bool _autoVerifyingPayment = false;
  bool _nightChargeEnabled = false;
  int _nightStartHour = 23;
  int _nightEndHour = 5;
  int _nightExtraPercent = 20;
  bool _cancelFeeEnabled = false;
  int _cancelFeeAmount = 15;
  List<Map<String, dynamic>> _cityPricingRules = [];
  List<Map<String, dynamic>> _serviceRegions = [];
  List<Map<String, dynamic>> _pendingOnlinePayments = [];
  Map<String, String> _pickupGeoDetails = {};
  Map<String, String> _dropGeoDetails = {};
  Map<VehicleCategory, PricingRule> _pricing = {};
  List<FreeCaptainMarker> _freeCaptains = [];
  LiveRide? _activeRide;
  LiveRide? _pendingPaymentCompletedRide;
  List<LatLng> _captainApproachRoute = [];
  double _captainDistanceKm = 0.0;
  int _captainEtaSeconds = 0;
  String _lastTripRouteKey = '';
  LatLng? _lastTripRouteFrom;
  DateTime? _lastTripRouteAt;
  double _activeRemainingKm = 0.0;

  List<Map<String, dynamic>> _rideHistory = [];
  List<Map<String, dynamic>> _walletTxns = [];
  List<Map<String, dynamic>> _topupRequests = [];
  List<Map<String, dynamic>> _availablePromos = [];
  List<Map<String, dynamic>> _supportTickets = [];
  List<Map<String, dynamic>> _notifications = [];
  List<OsmPlaceResult> _localPlaces = [];
  List<OsmPlaceResult> _popularPlaces = [];
  List<SavedPlace> _recentPlaces = [];
  List<SavedPlace> _favoritePlaces = [];
  String? _lastError;

  PassengerController() {
    _bootstrap();
  }

  // Getters
  bool get initializing => _initializing;
  bool get isBackendConfigured => _backendConfigured;
  String get supabaseUrl => _supabaseUrl;
  AppLanguage get language => _language;
  bool get isDark => _isDark;
  PassengerProfile? get profile => _profile;
  bool get isLoggedIn => _profile != null;
  bool get needsProfileSetup =>
      _profile != null && _profile!.fullName.trim().isEmpty;

  String get pendingPhone => _pendingPhone;
  String get otpChannel => _otpChannel;
  int get resendSeconds => _resendSeconds;
  String get pendingGoogleEmail => _pendingGoogleEmail;
  String get pendingGoogleName => _pendingGoogleName;
  bool get needsGooglePhone => _needsGooglePhone;
  String? get googleAuthError => _googleAuthError;
  LatLng get pickupLatLng => _pickupLatLng;
  String get pickupName => _pickupName;
  LatLng? get dropLatLng => _dropLatLng;
  String get dropName => _dropName;
  List<LatLng> get routePoints => _routePoints;
  double get distanceKm => _distanceKm;
  VehicleCategory get selectedCategory => _selectedCategory;
  bool get isSharedERickshaw => _isSharedERickshaw;
  String get paymentMethod => _paymentMethod;
  String get appliedPromoCode => _appliedPromoCode;
  int get promoDiscountAmount => _promoDiscountAmount;
  bool get gpsDisabled => _gpsDisabled;
  bool get gpsBannerDismissed => _gpsBannerDismissed;
  void dismissGpsBanner() {
    _gpsBannerDismissed = true;
    notifyListeners();
    SharedPreferences.getInstance().then((prefs) {
      prefs.setInt('pass_gps_dismissed_at', DateTime.now().millisecondsSinceEpoch);
    });
  }
  String get companyUpiId => _companyUpiId;
  String get googlePlacesApiKey => _googlePlacesApiKey;
  int get referralBonusAmount => _referralBonusAmount;
  int get referralRequiredRides => _referralRequiredRides;
  String get latestVersion => _latestVersion;
  bool get hasUpdateAvailable =>
      !_otaDismissed && _latestVersionCode > AppConfig.appVersionCode;
  String get releaseNotes => _releaseNotes;
  String get updateDownloadUrl {
    if (_apkUrl.isNotEmpty) return _apkUrl;
    if (_playStoreUrl.isNotEmpty) return _playStoreUrl;
    return AppConfig.websiteUrl;
  }
  String get captainDownloadUrl =>
      _captainApkUrl.isNotEmpty ? _captainApkUrl : AppConfig.websiteUrl;
  List<Map<String, dynamic>> get notifications => _notifications;
  String get supportEmail => _supportEmail;
  String get supportPhone => _supportPhone;
  String get officeAddress => _officeAddress;
  bool get isCodBlocked => _profile?.codBlocked == true;
  bool get cancelFeeEnabled => _cancelFeeEnabled;
  int get cancelFeeAmount => _cancelFeeAmount;
  bool get isNightChargeActive {
    if (!_nightChargeEnabled || _nightExtraPercent <= 0) return false;
    final istHour =
        DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30)).hour;
    if (_nightStartHour == _nightEndHour) return true;
    if (_nightStartHour < _nightEndHour) {
      return istHour >= _nightStartHour && istHour < _nightEndHour;
    }
    return istHour >= _nightStartHour || istHour < _nightEndHour;
  }
  String get activePaymentGateway => _activePaymentGateway;
  bool get surgeEnabled => _surgeEnabled;
  double get maxSurgeMultiplier => _maxSurgeMultiplier;
  bool get mapplsEnabled => _mapplsEnabled;
  String get bookingType => _bookingType;
  bool get isParcelMode => _bookingType == 'parcel';
  String get pickupLandmark => _pickupLandmark;
  String get receiverName => _receiverName;
  String get receiverPhone => _receiverPhone;
  double get parcelWeightKg => _parcelWeightKg;
  String get parcelDescription => _parcelDescription;
  String get parcelPayer => _parcelPayer;
  String get lastPaymentOrderRef => _lastPaymentOrderRef;
  bool get aiAssistantEnabled => _aiAssistantEnabled;
  List<Map<String, dynamic>> get serviceRegions => _serviceRegions;
  List<Map<String, dynamic>> get pendingOnlinePayments => _pendingOnlinePayments;
  SavedPlace? get savedHome {
    final m = _profile?.savedHome;
    if (m == null || m['lat'] == null || m['lng'] == null) return null;
    return SavedPlace.fromJson(m);
  }
  SavedPlace? get savedWork {
    final m = _profile?.savedWork;
    if (m == null || m['lat'] == null || m['lng'] == null) return null;
    return SavedPlace.fromJson(m);
  }
  String? get activePickupBanReason => checkLocationRestriction(
        _pickupLatLng.latitude,
        _pickupLatLng.longitude,
        geoDetails: _pickupGeoDetails,
      );
  String? get activeRouteBanReason {
    final pBan = activePickupBanReason;
    if (pBan != null) return pBan;
    if (_dropLatLng != null) {
      return checkLocationRestriction(
        _dropLatLng!.latitude,
        _dropLatLng!.longitude,
        geoDetails: _dropGeoDetails,
      );
    }
    return null;
  }
  SupabaseClient get dbClient => _db;

  void dismissOtaForSession() {
    _otaDismissed = true;
    notifyListeners();
  }

  static bool _isCab(VehicleCategory cat) =>
      cat == VehicleCategory.cabNonAc ||
      cat == VehicleCategory.cab ||
      cat == VehicleCategory.cabSuv;

  static bool _isCaptainEligibleFor(FreeCaptainMarker cap, VehicleCategory requested) {
    if (cap.category == requested) return true;
    if (!cap.allowLowerCabTiers) return false;
    if (cap.category == VehicleCategory.cab && requested == VehicleCategory.cabNonAc) return true;
    if (cap.category == VehicleCategory.cabSuv &&
        (requested == VehicleCategory.cab || requested == VehicleCategory.cabNonAc)) {
      return true;
    }
    return false;
  }

  void setBookingType(String type) {
    _bookingType = type == 'parcel' ? 'parcel' : 'ride';
    if (_bookingType == 'parcel' && _isCab(_selectedCategory)) {
      _selectedCategory = VehicleCategory.bike;
    }
    notifyListeners();
  }

  void setPickupLandmark(String val) {
    _pickupLandmark = val;
    notifyListeners();
  }

  void setParcelDetails({
    String? receiverName,
    String? receiverPhone,
    double? weightKg,
    String? description,
    String? payer,
  }) {
    if (receiverName != null) _receiverName = receiverName;
    if (receiverPhone != null) _receiverPhone = receiverPhone;
    if (weightKg != null) _parcelWeightKg = weightKg;
    if (description != null) _parcelDescription = description;
    if (payer != null) _parcelPayer = payer;
    notifyListeners();
  }

  bool isVehicleDistanceAllowed(VehicleCategory cat) {
    if (_dropLatLng == null) return true;
    final rule = _pricing[cat];
    final maxTrip = rule?.maxTripDistanceKm ??
        switch (cat) {
          VehicleCategory.eRickshaw => 15.0,
          VehicleCategory.bike => 40.0,
          VehicleCategory.auto => 50.0,
          VehicleCategory.cabNonAc => 600.0,
          VehicleCategory.cab => 600.0,
          VehicleCategory.cabSuv => 800.0,
        };
    return _distanceKm <= maxTrip;
  }
  List<Map<String, dynamic>> get topupRequests => _topupRequests;
  List<PricingRule> get pricingRules => _pricing.values.toList();
  List<FreeCaptainMarker> get freeCaptains => _freeCaptains;
  LiveRide? get activeRide => _activeRide;
  LiveRide? get pendingPaymentCompletedRide => _pendingPaymentCompletedRide;
  List<LatLng> get captainApproachRoute => _captainApproachRoute;
  double get captainDistanceKm => _captainDistanceKm;
  int get captainEtaSeconds => _captainEtaSeconds;
  double get activeRemainingKm => _activeRemainingKm;
  int get confirmSecondsLeft => _confirmSecondsLeft;
  int get searchingSecondsLeft => _searchingSecondsLeft;
  String? get rideNotice => _rideNotice;
  Map<String, String>? get searchExpiredPrompt => _searchExpiredPrompt;
  DateTime? get scheduledFor => _scheduledFor;
  String get riderName => _riderName;
  String get riderPhone => _riderPhone;
  PricingRule? pricingRuleFor(VehicleCategory cat) => _pricing[cat];
  bool get isServiceAvailableNearby {
    if (_freeCaptains.isEmpty) return false;
    final cats = isParcelMode
        ? VehicleCategory.values.where((c) => !_isCab(c)).toList()
        : VehicleCategory.values;
    return cats.any(
        (cat) => isVehicleDistanceAllowed(cat) && freeCaptainsFor(cat).isNotEmpty);
  }
  String get captainEtaFormatted {
    final s = _captainEtaSeconds < 0 ? 0 : _captainEtaSeconds;
    final mins = (s ~/ 60).toString().padLeft(2, '0');
    final secs = (s % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }
  List<Map<String, dynamic>> get rideHistory => _rideHistory;
  List<Map<String, dynamic>> get walletTxns => _walletTxns;
  List<Map<String, dynamic>> get availablePromos => _availablePromos;
  List<Map<String, dynamic>> get supportTickets => _supportTickets;
  List<OsmPlaceResult> get localPlaces => _localPlaces;
  List<OsmPlaceResult> get popularPlaces => _popularPlaces;
  List<SavedPlace> get recentPlaces => _recentPlaces;
  List<SavedPlace> get favoritePlaces => _favoritePlaces;
  String? get lastError => _lastError;

  SupabaseClient get _db => Supabase.instance.client;

  Future<void> _bootstrap() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedLang = prefs.getString('lang');
      if (savedLang == 'hi') _language = AppLanguage.hi;
      _isDark = prefs.getBool('pass_dark') ?? false;
      _lastPaymentOrderRef = prefs.getString('pass_last_order_ref') ?? '';
      final gpsSnoozeMs = prefs.getInt('pass_gps_dismissed_at') ?? 0;
      if (gpsSnoozeMs > 0 &&
          DateTime.now().millisecondsSinceEpoch - gpsSnoozeMs < 12 * 3600 * 1000) {
        _gpsBannerDismissed = true;
      }

      _loadSavedPlacesFromPrefs(prefs);

      final savedUrl = prefs.getString('supabase_url') ?? '';
      final savedKey = prefs.getString('supabase_anon_key') ?? '';
      if (_supabaseUrl.isEmpty && savedUrl.isNotEmpty) _supabaseUrl = savedUrl;
      if (_supabaseAnonKey.isEmpty && savedKey.isNotEmpty) {
        _supabaseAnonKey = savedKey;
      }

      if (_supabaseUrl.isNotEmpty && _supabaseAnonKey.isNotEmpty) {
        await _initSupabase(_supabaseUrl, _supabaseAnonKey);
        final savedPhone = prefs.getString('passenger_phone') ?? '';
        if (savedPhone.isNotEmpty) {
          final existing = await _db
              .from('profiles')
              .select()
              .eq('phone', savedPhone)
              .maybeSingle();
          if (existing != null) {
            _profile = PassengerProfile.fromJson(existing);
            unawaited(loadDashboardData());
            unawaited(autoVerifyPendingPayments());
          }
        }
        if (_profile == null && _db.auth.currentSession != null) {
          await _onAuthStateChanged(_db.auth.currentSession);
        }
      }
      unawaited(AppPermissionService.requestPassengerPermissions());
    } catch (e) {
      _lastError = e.toString();
    } finally {
      _initializing = false;
      notifyListeners();
    }
  }

  void _loadSavedPlacesFromPrefs(SharedPreferences prefs) {
    final recRaw = prefs.getString('recent_places');
    if (recRaw != null && recRaw.isNotEmpty) {
      final list = jsonDecode(recRaw) as List<dynamic>;
      _recentPlaces = list
          .map((e) => SavedPlace.fromJson(e as Map<String, dynamic>))
          .toList();
    }
    final favRaw = prefs.getString('favorite_places');
    if (favRaw != null && favRaw.isNotEmpty) {
      final list = jsonDecode(favRaw) as List<dynamic>;
      _favoritePlaces = list
          .map((e) => SavedPlace.fromJson(e as Map<String, dynamic>))
          .toList();
    }
  }

  Future<void> _persistPlaces() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'recent_places',
      jsonEncode(_recentPlaces.map((e) => e.toJson()).toList()),
    );
    await prefs.setString(
      'favorite_places',
      jsonEncode(_favoritePlaces.map((e) => e.toJson()).toList()),
    );
  }

  bool isFavorite(String name) =>
      _favoritePlaces.any((f) => f.name.toLowerCase() == name.toLowerCase());

  Future<void> toggleFavoritePlace(String name, String area, LatLng pt) async {
    final idx = _favoritePlaces
        .indexWhere((f) => f.name.toLowerCase() == name.toLowerCase());
    if (idx >= 0) {
      _favoritePlaces.removeAt(idx);
    } else {
      _favoritePlaces.insert(
        0,
        SavedPlace(name: name, area: area, lat: pt.latitude, lng: pt.longitude),
      );
    }
    await _persistPlaces();
    notifyListeners();
  }

  Future<void> toggleTheme() async {
    _isDark = !_isDark;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('pass_dark', _isDark);
    notifyListeners();
  }

  Future<void> addRecentPlace(String name, String area, LatLng pt) async {
    _recentPlaces
        .removeWhere((r) => r.name.toLowerCase() == name.toLowerCase());
    _recentPlaces.insert(
      0,
      SavedPlace(name: name, area: area, lat: pt.latitude, lng: pt.longitude),
    );
    if (_recentPlaces.length > 15) {
      _recentPlaces = _recentPlaces.sublist(0, 15);
    }
    await _persistPlaces();
    notifyListeners();
  }

  Future<void> _initSupabase(String url, String key) async {
    try {
      await Supabase.initialize(url: url, anonKey: key);
    } catch (_) {}
    _backendConfigured = true;
    _authSub ??= _db.auth.onAuthStateChange.listen((data) {
      unawaited(_onAuthStateChanged(data.session));
    });
  }

  Future<String?> configureBackend(String url, String anonKey) async {
    final cleanUrl = url.trim();
    final cleanKey = anonKey.trim();
    if (!cleanUrl.startsWith('https://') || cleanKey.length < 20) {
      return 'Please enter a valid Supabase Project URL and Anon Key.';
    }
    try {
      await _initSupabase(cleanUrl, cleanKey);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('supabase_url', cleanUrl);
      await prefs.setString('supabase_anon_key', cleanKey);
      _supabaseUrl = cleanUrl;
      _supabaseAnonKey = cleanKey;
      notifyListeners();
      return null;
    } catch (e) {
      return e.toString();
    }
  }

  Future<void> toggleLanguage() async {
    _language =
        _language == AppLanguage.en ? AppLanguage.hi : AppLanguage.en;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('lang', _language.name);
    notifyListeners();
  }

  // --- Google Sign-In & Mobile Number Linking ---
  Future<String?> signInWithGoogle() async {
    if (!_backendConfigured) {
      return 'Backend not connected.';
    }
    _googleAuthError = null;
    try {
      final started = await _db.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: 'goturant://login-callback',
        authScreenLaunchMode: sb.LaunchMode.externalApplication,
      );
      if (!started) {
        return 'Unable to open Google Sign-In. Please check your browser app.';
      }
      return null;
    } catch (e) {
      return friendlyErrorMessage(
        e,
        fallback: 'Google Sign-In could not start. Please try again.',
      );
    }
  }

  Future<void> _onAuthStateChanged(Session? session) async {
    final user = session?.user;
    if (user == null || _profile != null) return;
    final rawEmail = (user.email ?? '').trim();
    final email = rawEmail.toLowerCase();
    if (email.isEmpty) return;

    final meta = user.userMetadata ?? const <String, dynamic>{};
    final gName = (meta['full_name'] ?? meta['name'] ?? '').toString().trim();

    try {
      final variants = {email, if (rawEmail.isNotEmpty) rawEmail}.toList();
      final existing = await _db
          .from('profiles')
          .select()
          .inFilter('email', variants)
          .order('created_at', ascending: true)
          .limit(1)
          .maybeSingle();

      if (existing != null) {
        _profile = PassengerProfile.fromJson(existing);
        _pendingGoogleEmail = '';
        _pendingGoogleName = '';
        _needsGooglePhone = false;
        _googleAuthError = null;
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('passenger_phone', _profile!.phone);
        await loadDashboardData();
      } else {
        _pendingGoogleEmail = email;
        _pendingGoogleName = gName;
        _needsGooglePhone = true;
        _googleAuthError = null;
      }
    } catch (e) {
      _googleAuthError = friendlyErrorMessage(
        e,
        fallback: 'Could not finish Google Sign-In. Please try again.',
      );
    }
    notifyListeners();
  }

  Future<String?> completeGooglePhoneSignup({
    required String rawPhone,
    String fullName = '',
    String referredByCode = '',
  }) async {
    if (!_backendConfigured) return 'Backend not connected.';
    if (_pendingGoogleEmail.isEmpty) {
      return 'Please sign in with Google first.';
    }
    final digits = rawPhone.replaceAll(RegExp(r'\D'), '');
    if (digits.length != 10) {
      return 'Please enter a valid 10-digit mobile number.';
    }
    final formatted = '+91$digits';
    final cleanName =
        fullName.trim().isNotEmpty ? fullName.trim() : _pendingGoogleName;
    final cleanRef = referredByCode.trim().toUpperCase();

    try {
      final existing = await _db
          .from('profiles')
          .select()
          .eq('phone', formatted)
          .maybeSingle();

      Map<String, dynamic> finalRow;
      if (existing != null) {
        final existingEmail =
            (existing['email'] ?? '').toString().trim().toLowerCase();
        if (existingEmail.isNotEmpty && existingEmail != _pendingGoogleEmail) {
          return 'This mobile number is already linked to another Google account. Please enter another number or switch your Google account.';
        }
        final patch = <String, dynamic>{'email': _pendingGoogleEmail};
        if ((existing['full_name'] ?? '').toString().trim().isEmpty &&
            cleanName.isNotEmpty) {
          patch['full_name'] = cleanName;
        }
        finalRow = await _db
            .from('profiles')
            .update(patch)
            .eq('id', existing['id'])
            .select()
            .single();
      } else {
        final refCode = 'GT${1000 + _random.nextInt(8999)}';
        finalRow = await _db
            .from('profiles')
            .insert({
              'phone': formatted,
              'email': _pendingGoogleEmail,
              'full_name': cleanName,
              'role': 'passenger',
              'referral_code': refCode,
              if (cleanRef.isNotEmpty) 'referred_by_code': cleanRef,
              'onboarding_stage': 'started',
            })
            .select()
            .single();
      }

      _profile = PassengerProfile.fromJson(finalRow);
      _pendingGoogleEmail = '';
      _pendingGoogleName = '';
      _needsGooglePhone = false;
      _googleAuthError = null;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('passenger_phone', _profile!.phone);
      await loadDashboardData();
      notifyListeners();
      return null;
    } catch (e) {
      return friendlyErrorMessage(
        e,
        fallback: 'Could not save your mobile number. Please try again.',
      );
    }
  }

  Future<void> switchGoogleAccount() async {
    try {
      await _db.auth.signOut();
    } catch (_) {}
    _pendingGoogleEmail = '';
    _pendingGoogleName = '';
    _needsGooglePhone = false;
    _googleAuthError = null;
    notifyListeners();
  }

  // --- WhatsApp & SMS OTP Authentication ---
  Future<String?> sendOtp(String rawPhone, String channel) async {
    if (!_backendConfigured) {
      return 'Backend not connected.';
    }
    final digits = rawPhone.replaceAll(RegExp(r'\D'), '');
    if (digits.length != 10) {
      return 'Please enter a valid 10-digit mobile number.';
    }
    final formatted = '+91$digits';
    try {
      final res = await _db.functions.invoke(
        'send-otp',
        body: {'phone': formatted, 'channel': channel},
      );
      final map = res.data is Map ? Map<String, dynamic>.from(res.data as Map) : null;
      if (res.status != 200 || map?['ok'] == false) {
        return friendlyErrorMessage(
          map?['error'] ?? '',
          fallback: 'Unable to send OTP right now. Please try again.',
        );
      }
      _pendingPhone = formatted;
      _otpChannel = channel;
      _startResendCountdown();
      notifyListeners();
      return null;
    } catch (e) {
      return friendlyErrorMessage(
        e,
        fallback: 'Unable to send OTP right now. Please try again.',
      );
    }
  }

  void _startResendCountdown() {
    _resendTimer?.cancel();
    _resendSeconds = 30;
    notifyListeners();
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_resendSeconds <= 1) {
        _resendSeconds = 0;
        t.cancel();
      } else {
        _resendSeconds--;
      }
      notifyListeners();
    });
  }

  Future<String?> verifyOtp(String code) async {
    if (_pendingPhone.isEmpty) return 'Request OTP first.';
    final cleanCode = code.trim();
    if (cleanCode.length != 6) return 'Enter 6-digit OTP.';

    try {
      final res = await _db.functions.invoke(
        'verify-otp',
        body: {'phone': _pendingPhone, 'code': cleanCode},
      );
      if (res.status != 200) {
        return 'Invalid or expired OTP. Please check and try again.';
      }
      await _ensureProfileExists(_pendingPhone);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('passenger_phone', _pendingPhone);
      return null;
    } catch (e) {
      return friendlyErrorMessage(
        e,
        fallback: 'OTP verification failed. Please check the code and try again.',
      );
    }
  }

  Future<void> _ensureProfileExists(String phone) async {
    final existing =
        await _db.from('profiles').select().eq('phone', phone).maybeSingle();
    if (existing != null) {
      _profile = PassengerProfile.fromJson(existing);
    } else {
      final refCode = 'GT${1000 + _random.nextInt(8999)}';
      final inserted = await _db
          .from('profiles')
          .insert({
            'phone': phone,
            'role': 'passenger',
            'referral_code': refCode,
            'onboarding_stage': 'started',
          })
          .select()
          .single();
      _profile = PassengerProfile.fromJson(inserted);
    }
    await loadDashboardData();
    notifyListeners();
  }

  Future<void> _loadProfileByPhone(String phone) async {
    final existing =
        await _db.from('profiles').select().eq('phone', phone).maybeSingle();
    if (existing != null) {
      _profile = PassengerProfile.fromJson(existing);
      await loadDashboardData();
    }
  }

  Future<String?> saveProfile({
    required String fullName,
    required String gender,
    required String emergencyName,
    required String emergencyPhone,
    String referredByCode = '',
  }) async {
    if (_profile == null) return 'Not logged in.';
    try {
      final cleanRef = referredByCode.trim().toUpperCase();
      if (cleanRef.isNotEmpty && cleanRef == _profile!.referralCode.toUpperCase()) {
        return 'You cannot use your own referral code.';
      }
      final updated = await _db
          .from('profiles')
          .update({
            'full_name': fullName.trim(),
            'gender': gender,
            'emergency_contact_name': emergencyName.trim(),
            'emergency_contact_phone': emergencyPhone.trim(),
            'onboarding_stage': 'profile_done',
            if (cleanRef.isNotEmpty) 'referred_by_code': cleanRef,
          })
          .eq('id', _profile!.id)
          .select()
          .single();
      _profile = PassengerProfile.fromJson(updated);
      notifyListeners();
      return null;
    } catch (e) {
      return e.toString();
    }
  }

  Future<void> logout() async {
    _pollTimer?.cancel();
    _resendTimer?.cancel();
    _gpsSub?.cancel();
    _confirmTimer?.cancel();
    _searchTimer?.cancel();
    try {
      await _db.auth.signOut();
    } catch (_) {}
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('passenger_phone');
    _profile = null;
    _pendingGoogleEmail = '';
    _pendingGoogleName = '';
    _needsGooglePhone = false;
    _googleAuthError = null;
    _activeRide = null;
    _pendingPaymentCompletedRide = null;
    notifyListeners();
  }

  Future<String?> deleteMyAccount() async {
    if (_profile == null) return 'Not logged in.';
    try {
      await _db.from('profiles').delete().eq('id', _profile!.id);
      await logout();
      return null;
    } catch (e) {
      return e.toString();
    }
  }

  // --- GPS, OpenStreetMap, Local Landmarks & Live Data ---
  Future<void> loadDashboardData() async {
    if (!_backendConfigured || _profile == null) return;
    await Future.wait([
      detectCurrentGpsPickup(),
      refreshPricingAndSettings(),
      refreshFreeCaptains(),
      refreshActiveRide(),
      refreshHistoryAndWallet(),
      refreshLocalPlacesAndPromos(),
    ]);
    _startLivePolling();
    _syncBackgroundMonitor();
    await checkBroadcastNotifications();
  }

  Future<void> _syncBackgroundMonitor() async {
    if (_profile == null || !_backendConfigured) return;
    await NativeBridgeService.startBackgroundMonitor(
      supabaseUrl: _supabaseUrl,
      supabaseKey: _supabaseAnonKey,
      role: 'passenger',
      entityId: _profile!.id,
      profileId: _profile!.id,
      lat: _pickupLatLng.latitude,
      lng: _pickupLatLng.longitude,
    );
  }

  Future<void> loadNotifications() async {
    await checkBroadcastNotifications(suppressBanner: true);
  }

  Future<void> checkBroadcastNotifications({bool suppressBanner = false}) async {
    if (_profile == null || !_backendConfigured) return;
    try {
      var q = _db
          .from('broadcast_notifications')
          .select()
          .inFilter('target_role', ['all', 'passenger', 'single'])
          .order('created_at', ascending: false)
          .limit(15);
      final rows = await q;
      final list = List<Map<String, dynamic>>.from(rows as List).where((n) {
        if (n['target_role'] == 'single') {
          return n['target_profile_id']?.toString() == _profile!.id;
        }
        return true;
      }).toList();
      _notifications = list;
      if (list.isEmpty) {
        notifyListeners();
        return;
      }
      final first = list.first;
      final createdAt = (first['created_at'] ?? '').toString();
      if (createdAt.isEmpty || createdAt == _lastBroadcastIso) {
        notifyListeners();
        return;
      }
      final isFirstBoot = _lastBroadcastIso.isEmpty;
      _lastBroadcastIso = createdAt;
      notifyListeners();
      if (isFirstBoot || suppressBanner) return;
      await NativeBridgeService.showBigBroadcast(
        title: (first['title'] ?? 'GoTurant').toString(),
        body: (first['body'] ?? '').toString(),
      );
    } catch (_) {}
  }

  void _startLivePolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 4), (_) async {
      if (_profile == null || !_backendConfigured) return;
      await refreshFreeCaptains();
      await refreshActiveRide();
      await checkBroadcastNotifications();
    });
  }

  void _ensureEtaCountdown() {
    _etaTickTimer?.cancel();
    if (_activeRide != null &&
        (_activeRide!.status == 'accepted' ||
            _activeRide!.status == 'arriving') &&
        _activeRide!.assignedCaptain != null) {
      _etaTickTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (_captainEtaSeconds > 0) {
          _captainEtaSeconds--;
          notifyListeners();
        }
      });
    }
  }

  LocationSettings _gpsSettings({
    bool highAccuracy = true,
    int distanceFilter = 0,
    Duration? timeLimit,
  }) {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return AndroidSettings(
        accuracy: highAccuracy ? LocationAccuracy.high : LocationAccuracy.medium,
        distanceFilter: distanceFilter,
        forceLocationManager: _useNativeLocationManager || !highAccuracy,
        timeLimit: timeLimit,
      );
    }
    return LocationSettings(
      accuracy: highAccuracy ? LocationAccuracy.high : LocationAccuracy.medium,
      distanceFilter: distanceFilter,
      timeLimit: timeLimit,
    );
  }

  Future<void> openDeviceLocationSettings() async {
    _gpsBannerDismissed = false;
    final serviceInitiallyOn = await Geolocator.isLocationServiceEnabled();
    if (serviceInitiallyOn) {
      _lastAccuracyPromptAt = DateTime.now();
      try {
        await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 12),
          ),
        );
        _gpsDisabled = false;
        _useNativeLocationManager = false;
        await detectCurrentGpsPickup(userInitiated: true);
        return;
      } catch (_) {
        // User tapped "No, thanks" on Google Location Accuracy while GPS is already ON
        _useNativeLocationManager = true;
        _gpsDisabled = false;
        await detectCurrentGpsPickup(userInitiated: true);
        return;
      }
    }
    await Geolocator.openLocationSettings();
  }

  void _ensureGpsStream() {
    if (_gpsSub != null) return;
    _gpsSub = Geolocator.getPositionStream(
      locationSettings: _gpsSettings(
        highAccuracy: !_useNativeLocationManager,
        distanceFilter: 25,
      ),
    ).listen((pos) async {
      final pt = LatLng(pos.latitude, pos.longitude);
      _gpsDisabled = false;
      if (_dropLatLng == null && _activeRide == null) {
        _pickupLatLng = pt;
        if (_pickupName == 'Detecting current GPS...' ||
            _pickupName == 'Tap to search pickup location' ||
            _pickupName == 'Current GPS Location') {
          _pickupName = await OsmService.reverseGeocode(
            pt,
            googlePlacesApiKey: _googlePlacesApiKey,
            supabaseClient: _db,
            mapplsEnabled: _mapplsEnabled,
          );
        }
        notifyListeners();
      }
    }, onError: (_) {});
  }

  Future<void> refreshLocationOnResume() async {
    final now = DateTime.now();
    if (_lastAccuracyPromptAt != null &&
        now.difference(_lastAccuracyPromptAt!).inSeconds < 12) {
      // Returned immediately from Android Location Accuracy ("No, thanks"): switch to native GPS manager cleanly.
      _useNativeLocationManager = true;
      return;
    }
    final serviceOn = await Geolocator.isLocationServiceEnabled();
    final wasDisabled = _gpsDisabled;
    _gpsDisabled = !serviceOn;
    if (!serviceOn) {
      notifyListeners();
      return;
    }
    if (wasDisabled ||
        _pickupName == 'Enable GPS or tap to search pickup' ||
        _pickupName == 'Tap to search pickup location') {
      await detectCurrentGpsPickup(userInitiated: false);
    }
  }

  Future<void> detectCurrentGpsPickup({bool userInitiated = false}) async {
    if (_gpsUpdating) return;
    _gpsUpdating = true;
    bool hasAnchor = false;
    if (userInitiated) {
      _gpsBannerDismissed = false;
    }
    try {
      final serviceOn = await Geolocator.isLocationServiceEnabled();
      _gpsDisabled = !serviceOn;
      if (!serviceOn) {
        notifyListeners();
        return;
      }

      LocationPermission perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied &&
          (userInitiated || !_askedLocPermissionOnce)) {
        _askedLocPermissionOnce = true;
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        _pickupName = 'Enable GPS or tap to search pickup';
        notifyListeners();
        return;
      }

      final last = await Geolocator.getLastKnownPosition();
      if (last != null) {
        hasAnchor = true;
        _pickupLatLng = LatLng(last.latitude, last.longitude);
        _pickupName = await OsmService.reverseGeocode(
          _pickupLatLng,
          googlePlacesApiKey: _googlePlacesApiKey,
          supabaseClient: _db,
          mapplsEnabled: _mapplsEnabled,
        );
        notifyListeners();
      }

      Position? pos;
      final allowPlayServicesPrompt =
          !_useNativeLocationManager && (!_triedPlayServicesAccuracyOnce || userInitiated);
      if (allowPlayServicesPrompt) {
        _triedPlayServicesAccuracyOnce = true;
        _lastAccuracyPromptAt = DateTime.now();
        try {
          pos = await Geolocator.getCurrentPosition(
            locationSettings: _gpsSettings(
              highAccuracy: true,
              timeLimit: const Duration(seconds: 12),
            ),
          );
        } catch (_) {
          // User likely tapped "No, thanks" on Google Location Accuracy or Fused timed out.
          _useNativeLocationManager = true;
        }
      }
      if (pos == null) {
        pos = await Geolocator.getCurrentPosition(
          locationSettings: _gpsSettings(
            highAccuracy: false,
            timeLimit: const Duration(seconds: 10),
          ),
        );
      }
      _gpsDisabled = false;
      _pickupLatLng = LatLng(pos.latitude, pos.longitude);
      _pickupName = await OsmService.reverseGeocode(
        _pickupLatLng,
        googlePlacesApiKey: _googlePlacesApiKey,
        supabaseClient: _db,
        mapplsEnabled: _mapplsEnabled,
      );
      await _recomputeRoute();
      _ensureGpsStream();
      unawaited(_syncPickupGeoDetails());
      notifyListeners();
    } catch (_) {
      if (!hasAnchor && _pickupName == 'Detecting current GPS...') {
        _pickupName = 'Tap to search pickup location';
        notifyListeners();
      }
    } finally {
      _gpsUpdating = false;
    }
  }

  Future<void> setPickupPlace(String name, LatLng point,
      {String area = ''}) async {
    _pickupName = name;
    _pickupLatLng = point;
    await addRecentPlace(name, area.isEmpty ? name : area, point);
    unawaited(_syncPickupGeoDetails());
    await _recomputeRoute();
    notifyListeners();
  }

  Future<void> setDropPlace(String name, LatLng point,
      {String area = ''}) async {
    _dropName = name;
    _dropLatLng = point;
    await addRecentPlace(name, area.isEmpty ? name : area, point);
    unawaited(_syncDropGeoDetails(point));
    await _recomputeRoute();
    notifyListeners();
  }

  void clearDropPlace() {
    _dropLatLng = null;
    _dropName = '';
    _dropGeoDetails = {};
    _routePoints = [];
    _distanceKm = 0.0;
    notifyListeners();
  }

  Future<void> _syncPickupGeoDetails() async {
    try {
      final geo = await OsmService.reverseGeocodeDetails(_pickupLatLng);
      _pickupGeoDetails = geo;
      if (_profile != null &&
          ((geo['state'] ?? '').isNotEmpty || (geo['city'] ?? '').isNotEmpty)) {
        unawaited(_db.from('profiles').update({
          if ((geo['state'] ?? '').isNotEmpty) 'state': geo['state'],
          if ((geo['district'] ?? '').isNotEmpty) 'district': geo['district'],
          if ((geo['city'] ?? '').isNotEmpty) 'city': geo['city'],
          if ((geo['villageArea'] ?? '').isNotEmpty) 'village_area': geo['villageArea'],
          if ((geo['pincode'] ?? '').isNotEmpty) 'pincode': geo['pincode'],
        }).eq('id', _profile!.id));
      }
      notifyListeners();
    } catch (_) {}
  }

  Future<void> _syncDropGeoDetails(LatLng pt) async {
    try {
      _dropGeoDetails = await OsmService.reverseGeocodeDetails(pt);
      notifyListeners();
    } catch (_) {}
  }

  Future<String?> saveExtendedProfile({
    required String fullName,
    required String email,
    required String gender,
    required String dob,
    List<Map<String, String>>? emergencyContacts,
  }) async {
    if (_profile == null) return 'Not logged in.';
    try {
      final contactsUpdated = emergencyContacts != null;
      final list = emergencyContacts ?? _profile!.emergencyContacts;
      final primaryName = list.isNotEmpty
          ? (list.first['name'] ?? '')
          : (contactsUpdated ? '' : _profile!.emergencyContactName);
      final primaryPhone = list.isNotEmpty
          ? (list.first['phone'] ?? '')
          : (contactsUpdated ? '' : _profile!.emergencyContactPhone);
      final updated = await _db
          .from('profiles')
          .update({
            'full_name': fullName.trim(),
            if (email.trim().isNotEmpty) 'email': email.trim(),
            'gender': gender,
            'dob': dob.trim(),
            'emergency_contact_name': primaryName.trim(),
            'emergency_contact_phone': primaryPhone.trim(),
            'emergency_contacts': list,
          })
          .eq('id', _profile!.id)
          .select()
          .single();
      _profile = PassengerProfile.fromJson(updated);
      notifyListeners();
      return null;
    } catch (e) {
      return friendlyErrorMessage(e, fallback: 'Could not update profile.');
    }
  }

  Future<String?> addEmergencyContact(String name, String phone) async {
    if (_profile == null) return 'Not logged in.';
    final cleanName = name.trim();
    final digits = phone.replaceAll(RegExp(r'\D'), '');
    if (cleanName.isEmpty || digits.length < 10) {
      return 'Enter contact name and valid 10-digit mobile number.';
    }
    final cleanPhone = digits.length > 10 ? digits.substring(digits.length - 10) : digits;
    final current = List<Map<String, String>>.from(_profile!.emergencyContacts);
    if (current.isEmpty && _profile!.emergencyContactPhone.isNotEmpty) {
      current.add({
        'name': _profile!.emergencyContactName.isNotEmpty
            ? _profile!.emergencyContactName
            : 'Emergency Contact',
        'phone': _profile!.emergencyContactPhone,
      });
    }
    current.removeWhere((c) => c['phone'] == cleanPhone);
    current.insert(0, {'name': cleanName, 'phone': cleanPhone});
    return saveExtendedProfile(
      fullName: _profile!.fullName,
      email: _profile!.email,
      gender: _profile!.gender,
      dob: _profile!.dob,
      emergencyContacts: current,
    );
  }

  Future<String?> removeEmergencyContact(int index) async {
    if (_profile == null) return 'Not logged in.';
    final current = List<Map<String, String>>.from(_profile!.emergencyContacts);
    if (current.isEmpty && index == 0 && _profile!.emergencyContactPhone.isNotEmpty) {
      return saveExtendedProfile(
        fullName: _profile!.fullName,
        email: _profile!.email,
        gender: _profile!.gender,
        dob: _profile!.dob,
        emergencyContacts: const [],
      );
    }
    if (index < 0 || index >= current.length) return null;
    current.removeAt(index);
    return saveExtendedProfile(
      fullName: _profile!.fullName,
      email: _profile!.email,
      gender: _profile!.gender,
      dob: _profile!.dob,
      emergencyContacts: current,
    );
  }

  Future<void> toggleAlwaysUseCoins(bool enabled) async {
    if (_profile == null) return;
    try {
      final updated = await _db
          .from('profiles')
          .update({'always_use_coins': enabled})
          .eq('id', _profile!.id)
          .select()
          .single();
      _profile = PassengerProfile.fromJson(updated);
      notifyListeners();
    } catch (_) {}
  }

  Future<String?> activatePowerPassWithWallet({int price = 99}) async {
    if (_profile == null) return 'Please login first.';
    try {
      final res = await _db.rpc('activate_passenger_power_pass_atomic', params: {
        'p_profile_id': _profile!.id,
        'p_price': price,
      });
      if (res != null && res.toString() == 'OK') {
        await refreshHistoryAndWallet();
        return null;
      }
      return res?.toString() ?? 'Could not activate Power Pass.';
    } catch (e) {
      return friendlyErrorMessage(
        e,
        fallback: 'Could not activate Power Pass right now.',
      );
    }
  }

  Future<void> swapPickupAndDrop() async {
    if (_dropLatLng == null) return;
    final oldPickPt = _pickupLatLng;
    final oldPickName = _pickupName;
    _pickupLatLng = _dropLatLng!;
    _pickupName = _dropName;
    _dropLatLng = oldPickPt;
    _dropName = oldPickName;
    await _recomputeRoute();
    unawaited(_syncPickupGeoDetails());
    unawaited(_syncDropGeoDetails(_dropLatLng!));
    notifyListeners();
  }

  Future<void> savePlaceLabel(String slot, SavedPlace place) async {
    if (_profile == null) return;
    final col = slot == 'work' ? 'saved_work' : 'saved_home';
    try {
      final updated = await _db
          .from('profiles')
          .update({col: place.toJson()})
          .eq('id', _profile!.id)
          .select()
          .single();
      _profile = PassengerProfile.fromJson(updated);
      notifyListeners();
    } catch (_) {}
  }

  String? checkLocationRestriction(
    double lat,
    double lng, {
    Map<String, String>? geoDetails,
  }) {
    final g = geoDetails ?? const <String, String>{};
    final state = (g['state'] ?? '').trim().toLowerCase();
    final district = (g['district'] ?? '').trim().toLowerCase();
    final city = (g['city'] ?? '').trim().toLowerCase();
    final village = (g['villageArea'] ?? '').trim().toLowerCase();
    final pincode = (g['pincode'] ?? '').trim().toLowerCase();

    for (final rule in _serviceRegions) {
      if (rule['active'] == false || rule['is_allowed'] != false) continue;
      final appliesTo = (rule['applies_to'] ?? 'all').toString().toLowerCase();
      if (appliesTo != 'all' && appliesTo != 'passenger') continue;

      final rLat = (rule['lat'] as num?)?.toDouble();
      final rLng = (rule['lng'] as num?)?.toDouble();
      final rKm = (rule['radius_km'] as num?)?.toDouble();
      bool matched = false;
      if (rLat != null && rLng != null && rKm != null && rKm > 0) {
        if (OsmService.haversineKm(LatLng(lat, lng), LatLng(rLat, rLng)) <= rKm) {
          matched = true;
        }
      }
      final rPin = (rule['pincode'] ?? '').toString().trim().toLowerCase();
      final rVil = (rule['village_area'] ?? '').toString().trim().toLowerCase();
      final rCity = (rule['city'] ?? '').toString().trim().toLowerCase();
      final rDist = (rule['district'] ?? '').toString().trim().toLowerCase();
      final rState = (rule['state'] ?? '').toString().trim().toLowerCase();

      if (!matched && rPin.isNotEmpty && pincode == rPin) matched = true;
      if (!matched && rVil.isNotEmpty && (village == rVil || village.contains(rVil))) matched = true;
      if (!matched && rCity.isNotEmpty && (city == rCity || village == rCity || district == rCity)) matched = true;
      if (!matched && rDist.isNotEmpty && district == rDist) matched = true;
      if (!matched && rState.isNotEmpty && state == rState) matched = true;

      if (matched) {
        final reason = (rule['ban_reason'] ?? '').toString().trim();
        return reason.isNotEmpty
            ? reason
            : 'Service is temporarily suspended in this location.';
      }
    }
    return null;
  }

  Future<void> _recomputeRoute() async {
    if (_dropLatLng == null) {
      _routePoints = [];
      _distanceKm = 0.0;
      return;
    }
    try {
      final res = await OsmService.fetchRoadRoute(
        _pickupLatLng,
        _dropLatLng!,
        supabaseClient: _db,
        mapplsEnabled: _mapplsEnabled,
      );
      if (res.polyline.length >= 2) {
        _routePoints = res.polyline;
        _distanceKm = res.distanceKm;
      } else if (_routePoints.length < 2) {
        _routePoints = [_pickupLatLng, _dropLatLng!];
        _distanceKm = OsmService.haversineKm(_pickupLatLng, _dropLatLng!);
      }
    } catch (_) {
      if (_routePoints.length < 2) {
        _routePoints = [_pickupLatLng, _dropLatLng!];
        _distanceKm = OsmService.haversineKm(_pickupLatLng, _dropLatLng!);
      }
    }
  }

  Future<void> refreshPricingAndSettings() async {
    final priceRows = await _db.from('pricing_rules').select();
    final Map<VehicleCategory, PricingRule> nextMap = {};
    for (final row in priceRows) {
      final rule = PricingRule.fromJson(row);
      nextMap[rule.category] = rule;
    }
    _pricing = nextMap;

    final settings =
        await _db.from('app_settings').select().eq('id', 1).maybeSingle();
    if (settings != null) {
      _companyUpiId = (settings['company_upi_id'] ?? '').toString();
      _googlePlacesApiKey =
          (settings['google_places_api_key'] ?? '').toString();
      _referralBonusAmount =
          (settings['referral_bonus_amount'] as num? ?? 50).toInt();
      _referralRequiredRides =
          (settings['referral_required_rides'] as num? ?? 2).toInt();
      _latestVersion =
          (settings['passenger_latest_version'] ?? AppConfig.appVersionName)
              .toString();
      _latestVersionCode = (settings['passenger_min_version_code'] as num? ??
              AppConfig.appVersionCode)
          .toInt();
      _apkUrl = (settings['passenger_apk_url'] ?? '').toString();
      _captainApkUrl = (settings['captain_apk_url'] ?? '').toString();
      _playStoreUrl = (settings['passenger_play_store_url'] ?? '').toString();
      _releaseNotes = (settings['passenger_release_notes'] ?? '').toString();
      _supportEmail =
          (settings['support_email'] ?? 'support@goturant.dpdns.org')
              .toString();
      _supportPhone = (settings['support_phone'] ?? '+919236780472').toString();
      _officeAddress = (settings['office_address'] ??
              'Faridapur, Kasolar, Kanpur Dehat, 209715, Uttar Pradesh')
          .toString();
      _activePaymentGateway =
          (settings['active_payment_gateway'] ?? 'manual').toString();
      _surgeEnabled = settings['surge_enabled'] == true;
      _maxSurgeMultiplier =
          (settings['max_surge_multiplier'] as num? ?? 1.5).toDouble();
      _mapplsEnabled = settings['mappls_enabled'] == true;
      _aiAssistantEnabled = settings['ai_assistant_enabled'] != false;
      _nightChargeEnabled = settings['night_charge_enabled'] == true;
      _nightStartHour = (settings['night_start_hour'] as num? ?? 23).toInt();
      _nightEndHour = (settings['night_end_hour'] as num? ?? 5).toInt();
      _nightExtraPercent =
          (settings['night_extra_percent'] as num? ?? 20).toInt();
      _cancelFeeEnabled = settings['cancel_fee_enabled'] == true;
      _cancelFeeAmount =
          (settings['cancel_fee_amount'] as num? ?? 15).toInt();
    }
    try {
      final cpRows = await _db
          .from('city_pricing_rules')
          .select()
          .eq('is_active', true);
      _cityPricingRules = List<Map<String, dynamic>>.from(cpRows as List);
    } catch (_) {}
    if (isCodBlocked && _paymentMethod == 'cash') {
      _paymentMethod = 'upi';
    }
    try {
      final regRows = await _db
          .from('service_regions')
          .select()
          .eq('active', true);
      _serviceRegions = List<Map<String, dynamic>>.from(regRows as List);
    } catch (_) {}
    notifyListeners();
  }

  Future<void> refreshLocalPlacesAndPromos() async {
    final places = await _db.from('local_places').select();
    _localPlaces = (places as List<dynamic>).map((p) {
      final m = p as Map<String, dynamic>;
      return OsmPlaceResult(
        name: (m['name'] ?? '').toString(),
        displayName: '${m['area'] ?? ''}, ${m['city'] ?? ''}',
        point: LatLng(
          (m['lat'] as num).toDouble(),
          (m['lng'] as num).toDouble(),
        ),
        isLocalLandmark: true,
      );
    }).toList();

    _popularPlaces = (places as List<dynamic>)
        .where((p) => p['is_popular'] == true)
        .map((p) {
      final m = p as Map<String, dynamic>;
      return OsmPlaceResult(
        name: (m['name'] ?? '').toString(),
        displayName: '${m['area'] ?? ''}, ${m['city'] ?? ''}',
        point: LatLng(
          (m['lat'] as num).toDouble(),
          (m['lng'] as num).toDouble(),
        ),
        isLocalLandmark: true,
      );
    }).toList();

    final promos =
        await _db.from('promo_codes').select().eq('is_active', true);
    _availablePromos = List<Map<String, dynamic>>.from(promos as List);
    notifyListeners();
  }

  /// Fetches ONLY Captains who are KYC Approved, ON DUTY FREE, and had a live heartbeat within 5 minutes.
  Future<void> refreshFreeCaptains() async {
    try {
      await _db.rpc('cleanup_stale_free_captains');
    } catch (_) {}
    final cutoffIso = DateTime.now()
        .toUtc()
        .subtract(const Duration(minutes: 5))
        .toIso8601String();
    final rows = await _db
        .from('captains')
        .select('*, profiles:profile_id(full_name, phone)')
        .eq('kyc_status', 'approved')
        .eq('duty_status', 'free')
        .gte('last_online_at', cutoffIso);

    _freeCaptains = (rows as List<dynamic>)
        .map((row) => row as Map<String, dynamic>)
        .where((map) => map['current_lat'] != null && map['current_lng'] != null)
        .map((map) {
      final prof = map['profiles'] as Map<String, dynamic>?;
      return FreeCaptainMarker(
        id: map['id'].toString(),
        category: VehicleCategoryDb.fromDb(map['vehicle_category'].toString()),
        location: LatLng(
          (map['current_lat'] as num).toDouble(),
          (map['current_lng'] as num).toDouble(),
        ),
        vehicleNumber: (map['vehicle_number'] ?? '').toString(),
        vehicleModel: (map['vehicle_model'] ?? '').toString(),
        rating: (map['rating'] as num? ?? 4.8).toDouble(),
        name: (prof?['full_name'] ?? 'Captain').toString(),
        phone: (prof?['phone'] ?? '').toString(),
        allowLowerCabTiers: map['allow_lower_cab_tiers'] != false,
      );
    }).toList();
    notifyListeners();
  }

  List<FreeCaptainMarker> freeCaptainsFor(VehicleCategory cat) {
    final rule = _pricing[cat];
    final maxRad = rule?.maxPickupRadiusKm ??
        switch (cat) {
          VehicleCategory.eRickshaw => 3.0,
          VehicleCategory.bike => 4.0,
          VehicleCategory.auto => 5.0,
          VehicleCategory.cabNonAc => 10.0,
          VehicleCategory.cab => 10.0,
          VehicleCategory.cabSuv => 12.0,
        };
    final list = _freeCaptains.where((c) {
      if (!_isCaptainEligibleFor(c, cat)) return false;
      return OsmService.haversineKm(_pickupLatLng, c.location) <= maxRad + 0.5;
    }).toList();
    list.sort((a, b) => OsmService.haversineKm(_pickupLatLng, a.location)
        .compareTo(OsmService.haversineKm(_pickupLatLng, b.location)));
    return list;
  }

  PricingRule? effectiveRuleFor(VehicleCategory cat) {
    final globalRule = _pricing[cat];
    if (globalRule == null) return null;
    if (_cityPricingRules.isEmpty) return globalRule;
    final cityHay = [
      _pickupGeoDetails['city'] ?? '',
      _pickupGeoDetails['town'] ?? '',
      _pickupGeoDetails['village'] ?? '',
      _profile?.city ?? '',
      _pickupName,
    ].join(' ').toLowerCase();
    final distHay = [
      _pickupGeoDetails['district'] ?? '',
      _profile?.district ?? '',
      _pickupName,
    ].join(' ').toLowerCase();

    Map<String, dynamic>? matched;
    for (final cp in _cityPricingRules) {
      if ((cp['vehicle_category'] ?? '').toString() != cat.dbKey) continue;
      final cpCity = (cp['city'] ?? '').toString().trim().toLowerCase();
      final cpDist = (cp['district'] ?? '').toString().trim().toLowerCase();
      if (cpCity.isNotEmpty && cityHay.contains(cpCity)) {
        matched = cp;
        break;
      }
      if (matched == null && cpDist.isNotEmpty && distHay.contains(cpDist)) {
        matched = cp;
      }
    }
    if (matched == null) return globalRule;
    return PricingRule(
      category: globalRule.category,
      baseFare: (matched['base_fare'] as num? ?? globalRule.baseFare).toInt(),
      perKmRate:
          (matched['per_km_rate'] as num? ?? globalRule.perKmRate).toInt(),
      platformFee:
          (matched['platform_fee'] as num? ?? globalRule.platformFee).toInt(),
      commissionPercent:
          (matched['commission_percent'] as num? ?? globalRule.commissionPercent)
              .toInt(),
      surgeMultiplier: globalRule.surgeMultiplier,
      maxPickupRadiusKm: globalRule.maxPickupRadiusKm,
      maxTripDistanceKm: globalRule.maxTripDistanceKm,
      parcelEnabled: globalRule.parcelEnabled,
      parcelBaseFare: globalRule.parcelBaseFare,
      parcelPerKm: globalRule.parcelPerKm,
      parcelMaxWeightKg: globalRule.parcelMaxWeightKg,
    );
  }

  int powerPassDiscountFor(VehicleCategory cat, int subtotal) {
    if (_profile?.hasActivePowerPass != true) return 0;
    if (isParcelMode || _isCab(cat)) return 0;
    return ((subtotal * 15) / 100).round();
  }

  int coinsDiscountFor(int fareAfterPromoAndPass) {
    if (_profile?.alwaysUseCoins != true) return 0;
    final bal = _profile?.coins ?? 0;
    if (bal <= 0 || fareAfterPromoAndPass <= 10) return 0;
    return min(bal, min(15, fareAfterPromoAndPass - 10));
  }

  (int, int) estimateFareWithBreakdown(VehicleCategory cat) {
    if (_dropLatLng == null) return (0, 0);
    final rule = effectiveRuleFor(cat);
    if (rule == null) return (0, 0);
    final base = rule.estimateFare(
      _distanceKm,
      isSharedERickshaw:
          !isParcelMode && cat == VehicleCategory.eRickshaw && _isSharedERickshaw,
      isParcel: isParcelMode,
      surgeEnabled: _surgeEnabled,
      maxSurgeCap: _maxSurgeMultiplier,
    );
    final nightExtra = isNightChargeActive
        ? ((base * _nightExtraPercent) / 100.0).round()
        : 0;
    final subtotal = base + nightExtra;
    final passDisc = powerPassDiscountFor(cat, subtotal);
    final afterPassPromo = (subtotal - passDisc - _promoDiscountAmount).clamp(10, 25000);
    final coinDisc = coinsDiscountFor(afterPassPromo);
    final total = afterPassPromo - coinDisc;
    return (total < 10 ? 10 : total, nightExtra);
  }

  int estimateFareFor(VehicleCategory cat) {
    return estimateFareWithBreakdown(cat).$1;
  }

  void selectCategory(VehicleCategory cat) {
    _selectedCategory = cat;
    notifyListeners();
  }

  void setSharedERickshaw(bool shared) {
    _isSharedERickshaw = shared;
    notifyListeners();
  }

  void setPaymentMethod(String method) {
    if (isCodBlocked && method == 'cash') {
      _paymentMethod = 'upi';
      _rideNotice =
          'Cash (COD) is restricted on your account. Use UPI or Wallet.';
      notifyListeners();
      return;
    }
    _paymentMethod = method;
    notifyListeners();
  }

  void setScheduledFor(DateTime? dt) {
    _scheduledFor = dt;
    notifyListeners();
  }

  void setRiderForOther(String name, String phone) {
    _riderName = name.trim();
    _riderPhone = phone.trim();
    notifyListeners();
  }

  void clearRideNotice() {
    _rideNotice = null;
    notifyListeners();
  }

  void clearSearchExpiredPrompt() {
    _searchExpiredPrompt = null;
    notifyListeners();
  }

  Future<String?> retryLastTimedOutRide() async {
    _searchExpiredPrompt = null;
    _bookingType = _lastRetryBookingType;
    await refreshFreeCaptains();
    final err = await bookRide();
    notifyListeners();
    return err;
  }

  Future<String?> applyPromoCode(String code) async {
    final clean = code.trim().toUpperCase();
    if (clean.isEmpty) {
      _appliedPromoCode = '';
      _promoDiscountAmount = 0;
      notifyListeners();
      return null;
    }
    final row = await _db
        .from('promo_codes')
        .select()
        .eq('code', clean)
        .eq('is_active', true)
        .maybeSingle();
    if (row == null) {
      return 'Invalid or expired promo code.';
    }
    final rule = _pricing[_selectedCategory];
    final baseFare = rule?.estimateFare(
          _distanceKm,
          isSharedERickshaw:
              _selectedCategory == VehicleCategory.eRickshaw &&
                  _isSharedERickshaw,
        ) ??
        50;
    final pct = (row['discount_percent'] as num).toInt();
    final maxDisc = (row['max_discount'] as num).toInt();
    final calc = ((baseFare * pct) / 100).round();
    _appliedPromoCode = clean;
    _promoDiscountAmount = calc > maxDisc ? maxDisc : calc;
    notifyListeners();
    return null;
  }

  Future<String?> bookRide({bool parcelSafetyConfirmed = false}) async {
    if (_profile == null) return 'Please login first.';
    if (_dropLatLng == null) return 'Please select a drop location.';
    if (_pickupGeoDetails.isEmpty) {
      await _syncPickupGeoDetails();
    }
    if (_dropGeoDetails.isEmpty) {
      await _syncDropGeoDetails(_dropLatLng!);
    }
    final banReason = activeRouteBanReason;
    if (banReason != null) {
      return 'Service unavailable in this area: $banReason';
    }
    if (isCodBlocked && _paymentMethod == 'cash') {
      return 'Cash (COD) is blocked on your account due to repeated cancellations. Please choose UPI or Wallet.';
    }
    final rule = effectiveRuleFor(_selectedCategory);
    if (rule == null) return 'Pricing rules not loaded from server.';

    if (!isVehicleDistanceAllowed(_selectedCategory)) {
      return 'Trip distance (${_distanceKm.toStringAsFixed(1)} km) is above the ${rule.maxTripDistanceKm.round()} km limit for ${_selectedCategory.displayName}. Please choose Cab AC or Cab SUV for long trips.';
    }

    if (isParcelMode) {
      if (_isCab(_selectedCategory) || !rule.parcelEnabled) {
        return 'Parcel delivery supports Bike (<=5 kg), Auto (<=25 kg), or E-Rickshaw (<=50 kg).';
      }
      if (_receiverName.trim().isEmpty ||
          _receiverPhone.replaceAll(RegExp(r'\D'), '').length < 10) {
        return 'Enter Parcel Receiver Name and 10-digit Mobile Number.';
      }
      if (_parcelWeightKg <= 0 || _parcelWeightKg > rule.parcelMaxWeightKg) {
        return '${_selectedCategory.displayName} parcel max weight is ${rule.parcelMaxWeightKg.toInt()} kg.';
      }
      if (!parcelSafetyConfirmed) {
        return 'Please confirm the parcel contains NO prohibited or illegal items.';
      }
    }

    final matchingFree = freeCaptainsFor(_selectedCategory);
    if (matchingFree.isEmpty) {
      return 'No free ON-DUTY ${_selectedCategory.displayName} Captain found within ${rule.maxPickupRadiusKm} km pickup radius right now.';
    }

    final breakdown = estimateFareWithBreakdown(_selectedCategory);
    final nightFare = breakdown.$2;
    final finalFare = breakdown.$1.clamp(10, 25000);
    final rawSubtotal =
        rule.estimateFare(
          _distanceKm,
          isSharedERickshaw: !isParcelMode &&
              _selectedCategory == VehicleCategory.eRickshaw &&
              _isSharedERickshaw,
          isParcel: isParcelMode,
          surgeEnabled: _surgeEnabled,
          maxSurgeCap: _maxSurgeMultiplier,
        ) +
        nightFare;
    final passDisc = powerPassDiscountFor(_selectedCategory, rawSubtotal);
    final afterPassPromo =
        (rawSubtotal - passDisc - _promoDiscountAmount).clamp(10, 25000);
    final coinsApplied = coinsDiscountFor(afterPassPromo);
    final rawFare = (rawSubtotal - nightFare).clamp(10, 25000);

    if (_paymentMethod == 'wallet' && _profile!.walletBalance < finalFare) {
      return 'Insufficient Wallet balance (₹${_profile!.walletBalance}). Please add money or choose Cash/UPI.';
    }

    final commission = ((finalFare * rule.commissionPercent) / 100).round();
    final otp = (1000 + _random.nextInt(9000)).toString();
    final dropOtp = (1000 + _random.nextInt(9000)).toString();
    final rideCode = '${isParcelMode ? 'GP' : 'BK'}-${1000 + _random.nextInt(8999)}';
    _lastRetryBookingType = _bookingType;
    _searchExpiredPrompt = null;
    final surgeApplied = _surgeEnabled
        ? rule.surgeMultiplier.clamp(1.0, _maxSurgeMultiplier)
        : 1.0;

    try {
      _rideNotice = null;
      final inserted = await _db.from('rides').insert({
        'ride_code': rideCode,
        'booking_type': _bookingType,
        'passenger_id': _profile!.id,
        'vehicle_category': _selectedCategory.dbKey,
        'is_shared_erickshaw':
            !isParcelMode &&
                _selectedCategory == VehicleCategory.eRickshaw &&
                _isSharedERickshaw,
        'pickup_name': _pickupName,
        'pickup_landmark': _pickupLandmark.trim(),
        'pickup_lat': _pickupLatLng.latitude,
        'pickup_lng': _pickupLatLng.longitude,
        'drop_name': _dropName,
        'drop_lat': _dropLatLng!.latitude,
        'drop_lng': _dropLatLng!.longitude,
        'distance_km': _distanceKm,
        'estimated_fare': rawFare,
        'night_fare': nightFare,
        'discount_amount': _promoDiscountAmount + passDisc + coinsApplied,
        'coins_used': coinsApplied,
        'final_fare': finalFare,
        'surge_multiplier': surgeApplied,
        'commission_amount': commission,
        'payment_method': _paymentMethod,
        'payment_status': 'pending',
        'is_scheduled': _scheduledFor != null,
        'scheduled_for': _scheduledFor?.toIso8601String(),
        'rider_name': _riderName,
        'rider_phone': _riderPhone,
        'sender_name': _profile!.fullName,
        'sender_phone': _profile!.phone,
        'receiver_name': isParcelMode ? _receiverName.trim() : '',
        'receiver_phone': isParcelMode
            ? '+91${_receiverPhone.replaceAll(RegExp(r'\D'), '')}'
            : '',
        'parcel_weight_kg': isParcelMode ? _parcelWeightKg : 0,
        'parcel_description': isParcelMode ? _parcelDescription.trim() : '',
        'parcel_payer': isParcelMode ? _parcelPayer : 'sender',
        'passenger_confirmed': false,
        'otp': otp,
        'drop_otp': dropOtp,
        'status': 'searching',
      }).select().single();

      if (coinsApplied > 0) {
        try {
          await _db.rpc('deduct_passenger_coins_atomic', params: {
            'p_profile_id': _profile!.id,
            'p_coins': coinsApplied,
          });
        } catch (_) {}
      }
      try {
        await _db.rpc('dispatch_assign_next_captain', params: {
          'p_ride_id': inserted['id'],
        });
      } catch (_) {}

      _scheduledFor = null;
      _riderName = '';
      _riderPhone = '';
      _pickupLandmark = '';
      _bookingType = 'ride';
      _startSearchTimeout();
      await _syncBackgroundMonitor();
      await refreshActiveRide();
      return null;
    } catch (e) {
      return friendlyErrorMessage(
        e,
        fallback: 'Could not book your ride right now. Please try again.',
      );
    }
  }

  LiveRide _rideFromRow(Map<String, dynamic> row) {
    FreeCaptainMarker? capMarker;
    if (row['captains'] != null) {
      final c = row['captains'] as Map<String, dynamic>;
      final p = c['profiles'] as Map<String, dynamic>?;
      final cLat = (c['current_lat'] as num?)?.toDouble() ??
          (row['pickup_lat'] as num).toDouble();
      final cLng = (c['current_lng'] as num?)?.toDouble() ??
          (row['pickup_lng'] as num).toDouble();
      capMarker = FreeCaptainMarker(
        id: c['id'].toString(),
        category: VehicleCategoryDb.fromDb(c['vehicle_category'].toString()),
        location: LatLng(cLat, cLng),
        vehicleNumber: (c['vehicle_number'] ?? '').toString(),
        vehicleModel: (c['vehicle_model'] ?? '').toString(),
        rating: (c['rating'] as num? ?? 4.8).toDouble(),
        name: (p?['full_name'] ?? 'Captain').toString(),
        phone: (p?['phone'] ?? '').toString(),
        profilePhotoUrl: (c['profile_photo_url'] ?? '').toString(),
      );
    }

    final rawChats = row['quick_chat'] as List<dynamic>? ?? [];
    final chats = rawChats
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();

    return LiveRide(
      id: row['id'].toString(),
      rideCode: (row['ride_code'] ?? '').toString(),
      captainId: row['captain_id']?.toString(),
      category: VehicleCategoryDb.fromDb(row['vehicle_category'].toString()),
      pickupName: (row['pickup_name'] ?? '').toString(),
      pickupLatLng: LatLng(
        (row['pickup_lat'] as num).toDouble(),
        (row['pickup_lng'] as num).toDouble(),
      ),
      dropName: (row['drop_name'] ?? '').toString(),
      dropLatLng: LatLng(
        (row['drop_lat'] as num).toDouble(),
        (row['drop_lng'] as num).toDouble(),
      ),
      distanceKm: (row['distance_km'] as num).toDouble(),
      actualDistanceKm: (row['actual_distance_km'] as num?)?.toDouble(),
      extraKmFare: (row['extra_km_fare'] as num? ?? 0).toInt(),
      finalFare: (row['final_fare'] as num).toInt(),
      paymentMethod: (row['payment_method'] ?? 'cash').toString(),
      paymentStatus: (row['payment_status'] ?? 'pending').toString(),
      otp: (row['otp'] ?? '').toString(),
      dropOtp: (row['drop_otp'] ?? '').toString(),
      status: (row['status'] ?? 'searching').toString(),
      passengerConfirmed: row['passenger_confirmed'] == true,
      acceptedAt: row['accepted_at'] != null
          ? DateTime.tryParse(row['accepted_at'].toString())
          : null,
      scheduledFor: row['scheduled_for'] != null
          ? DateTime.tryParse(row['scheduled_for'].toString())
          : null,
      riderName: (row['rider_name'] ?? '').toString(),
      riderPhone: (row['rider_phone'] ?? '').toString(),
      quickChat: chats,
      passengerRating: (row['passenger_rating'] as num?)?.toInt(),
      sosTriggered: row['sos_triggered'] == true,
      assignedCaptain: capMarker,
      bookingType: (row['booking_type'] ?? 'ride').toString(),
      pickupLandmark: (row['pickup_landmark'] ?? '').toString(),
      receiverName: (row['receiver_name'] ?? '').toString(),
      receiverPhone: (row['receiver_phone'] ?? '').toString(),
      parcelWeightKg: (row['parcel_weight_kg'] as num? ?? 0).toDouble(),
      parcelDescription: (row['parcel_description'] ?? '').toString(),
      parcelPayer: (row['parcel_payer'] ?? 'sender').toString(),
      durationMin: (row['duration_min'] as num? ?? 0).toInt(),
      pickupDistanceKm: (row['pickup_distance_km'] as num? ?? 0.5).toDouble(),
    );
  }

  void _startSearchTimeout({int initialSecondsLeft = 90}) {
    _searchTimer?.cancel();
    _searchingSecondsLeft = initialSecondsLeft.clamp(1, 90);
    _searchTimer = Timer.periodic(const Duration(seconds: 1), (t) async {
      if (_activeRide == null || _activeRide!.status != 'searching') {
        t.cancel();
        return;
      }
      if (_searchingSecondsLeft == 70 ||
          _searchingSecondsLeft == 50 ||
          _searchingSecondsLeft == 30 ||
          _searchingSecondsLeft == 10) {
        try {
          await _db.rpc('dispatch_assign_next_captain', params: {
            'p_ride_id': _activeRide!.id,
          });
        } catch (_) {}
      }
      if (_searchingSecondsLeft <= 1) {
        t.cancel();
        final timedOutRide = _activeRide;
        final cat = timedOutRide?.category ?? _selectedCategory;
        final pickup = timedOutRide?.pickupLatLng ?? _pickupLatLng;
        final maxRad = (_pricing[cat]?.maxPickupRadiusKm ?? 15.0);
        int busyNearby = 0;
        int freeNearby = 0;
        try {
          final rows = await _db
              .from('captains')
              .select('id, duty_status, current_lat, current_lng')
              .eq('kyc_status', 'approved')
              .eq('vehicle_category', cat.dbKey);
          for (final raw in (rows as List)) {
            final m = raw as Map<String, dynamic>;
            final lat = (m['current_lat'] as num?)?.toDouble();
            final lng = (m['current_lng'] as num?)?.toDouble();
            if (lat == null || lng == null) continue;
            final distKm = OsmService.haversineKm(pickup, LatLng(lat, lng));
            if (distKm > maxRad + 0.5) continue;
            final st = (m['duty_status'] ?? 'offline').toString();
            if (st == 'on_ride') {
              busyNearby++;
            } else if (st == 'free') {
              freeNearby++;
            }
          }
        } catch (_) {}

        final String title = busyNearby > 0 && freeNearby == 0
            ? 'Captains Busy Right Now'
            : (freeNearby > 0 ? 'No Captain Accepted Yet' : 'No Available Captain');
        final String reason = busyNearby > 0 && freeNearby == 0
            ? 'All nearby ${cat.displayName} Captains ($busyNearby) are currently busy on other rides. Would you like to retry or cancel?'
            : (freeNearby > 0
                ? 'Nearby ${cat.displayName} Captains ($freeNearby online) did not accept within 90 seconds — they may be busy right now. Retry ride or cancel?'
                : 'No ${cat.displayName} Captain is currently free or available in your pickup area right now. Please retry or cancel.');

        _rideNotice = null;
        _searchExpiredPrompt = {
          'title': title,
          'reason': reason,
          'category': cat.displayName,
        };
        await cancelActiveRide();
      } else {
        _searchingSecondsLeft--;
        notifyListeners();
      }
    });
  }

  Future<void> _triggerConfirmAlert(String rideId) async {
    if (_lastAcceptedAlertRideId == rideId) return;
    _lastAcceptedAlertRideId = rideId;
    _confirmTimer?.cancel();
    try {
      await _confirmAlertPlayer.setReleaseMode(ReleaseMode.stop);
      await _confirmAlertPlayer.play(AssetSource('sounds/ride_alert.wav'));
    } catch (_) {
      SystemSound.play(SystemSoundType.alert);
    }
    HapticFeedback.heavyImpact();
  }

  Future<void> _stopConfirmAlert() async {
    _confirmTimer?.cancel();
    try {
      await _confirmAlertPlayer.stop();
    } catch (_) {}
  }

  Future<void> confirmAcceptedRide() async {
    if (_activeRide == null) return;
    await _stopConfirmAlert();
    await _db
        .from('rides')
        .update({'passenger_confirmed': true}).eq('id', _activeRide!.id);
    await refreshActiveRide();
  }

  Future<void> sendQuickChat(String text) async {
    if (_activeRide == null || text.trim().isEmpty) return;
    final list = List<Map<String, dynamic>>.from(_activeRide!.quickChat);
    list.add({
      'sender': 'passenger',
      'text': text.trim(),
      'at': DateTime.now().toUtc().toIso8601String(),
    });
    await _db
        .from('rides')
        .update({'quick_chat': list}).eq('id', _activeRide!.id);
    await refreshActiveRide();
  }

  Future<void> submitRideRating(
      String rideId, String? captainId, int stars, String review) async {
    await _db.from('rides').update({
      'passenger_rating': stars,
      'passenger_review': review.trim(),
    }).eq('id', rideId);
    if (captainId != null && captainId.isNotEmpty) {
      try {
        final cap = await _db
            .from('captains')
            .select('rating, rating_count')
            .eq('id', captainId)
            .maybeSingle();
        if (cap != null) {
          final oldR = (cap['rating'] as num? ?? 4.8).toDouble();
          final cnt = (cap['rating_count'] as num? ?? 1).toInt();
          final nextCnt = cnt + 1;
          final nextR =
              double.parse((((oldR * cnt) + stars) / nextCnt).toStringAsFixed(1));
          await _db.from('captains').update({
            'rating': nextR,
            'rating_count': nextCnt,
          }).eq('id', captainId);
        }
      } catch (_) {}
    }
    await refreshActiveRide();
    await refreshHistoryAndWallet();
  }

  Future<void> refreshActiveRide() async {
    if (_profile == null) return;
    final rows = await _db
        .from('rides')
        .select('*, captains:captain_id(*, profiles:profile_id(full_name, phone))')
        .eq('passenger_id', _profile!.id)
        .inFilter('status', ['searching', 'accepted', 'arriving', 'started'])
        .order('created_at', ascending: false)
        .limit(1);

    if ((rows as List).isEmpty) {
      _activeRide = null;
      _captainApproachRoute = [];
      _captainDistanceKm = 0.0;
      _captainEtaSeconds = 0;
      _lastTripRouteKey = '';
      _lastTripRouteFrom = null;
      _lastTripRouteAt = null;
      _activeRemainingKm = 0.0;
      if (_dropLatLng == null) {
        _routePoints = [];
      }
      _etaTickTimer?.cancel();
      // Check if latest completed online ride still awaits payment confirmation
      final latestDone = await _db
          .from('rides')
          .select('*, captains:captain_id(*, profiles:profile_id(full_name, phone))')
          .eq('passenger_id', _profile!.id)
          .eq('status', 'completed')
          .eq('payment_status', 'pending')
          .neq('payment_method', 'cash')
          .eq('accounting_settled', false)
          .order('created_at', ascending: false)
          .limit(1);
      if ((latestDone as List).isNotEmpty) {
        _pendingPaymentCompletedRide =
            _rideFromRow(latestDone.first as Map<String, dynamic>);
      } else {
        _pendingPaymentCompletedRide = null;
      }
    } else {
      final firstRow = rows.first as Map<String, dynamic>;
      final candidate = _rideFromRow(firstRow);
      if (candidate.status == 'searching') {
        final createdRaw = firstRow['created_at']?.toString();
        final createdDt =
            createdRaw != null ? DateTime.tryParse(createdRaw)?.toUtc() : null;
        final elapsed = createdDt != null
            ? DateTime.now().toUtc().difference(createdDt).inSeconds
            : 0;
        if (elapsed >= 90) {
          _activeRide = candidate;
          await cancelActiveRide(
            cancelledBy: 'system',
            reason: 'Search expired after closing app',
          );
          if (elapsed < 180) {
            _searchExpiredPrompt = {
              'title': 'No Captain Accepted Yet',
              'reason':
                  'Your ${candidate.category.displayName} search timed out after 90 seconds. Would you like to retry or cancel?',
              'category': candidate.category.displayName,
            };
          } else {
            _rideNotice = 'Previous expired search cleared automatically.';
          }
          notifyListeners();
          return;
        }
        _activeRide = candidate;
        _pendingPaymentCompletedRide = null;
        final remaining = (90 - elapsed).clamp(1, 90);
        if (_searchTimer == null || !_searchTimer!.isActive) {
          _searchingSecondsLeft = remaining;
          _startSearchTimeout(initialSecondsLeft: remaining);
        }
      } else {
        _activeRide = candidate;
        _pendingPaymentCompletedRide = null;
        _searchTimer?.cancel();
      }
      if (_activeRide!.status == 'accepted') {
        unawaited(_triggerConfirmAlert(_activeRide!.id));
      }
      final cap = _activeRide!.assignedCaptain;
      if (cap != null &&
          (_activeRide!.status == 'accepted' ||
              _activeRide!.status == 'arriving')) {
        try {
          final routeRes = await OsmService.fetchRoadRoute(
            cap.location,
            _activeRide!.pickupLatLng,
            supabaseClient: _db,
            mapplsEnabled: _mapplsEnabled,
          );
          if (routeRes.polyline.length >= 2) {
            _captainApproachRoute = routeRes.polyline;
            _captainDistanceKm = routeRes.distanceKm;
          } else if (_captainApproachRoute.length < 2) {
            _captainApproachRoute = [cap.location, _activeRide!.pickupLatLng];
            _captainDistanceKm =
                OsmService.haversineKm(cap.location, _activeRide!.pickupLatLng);
          }
        } catch (_) {
          if (_captainApproachRoute.length < 2) {
            _captainApproachRoute = [cap.location, _activeRide!.pickupLatLng];
            _captainDistanceKm =
                OsmService.haversineKm(cap.location, _activeRide!.pickupLatLng);
          }
        }
        // Speed ~18 km/h => ~200 sec/km; clamp to realistic pickup ETA
        final estSecs = (_captainDistanceKm <= 0.08)
            ? 20
            : (_captainDistanceKm * 200).round().clamp(30, 3600);
        _captainEtaSeconds = estSecs;
        _ensureEtaCountdown();
      } else {
        _captainApproachRoute = [];
        _captainDistanceKm = 0.0;
        _captainEtaSeconds = 0;
        _etaTickTimer?.cancel();
      }

      // Maintain Rapido-style live trip route across all active states & app restarts
      final navFrom = (_activeRide!.status == 'started' && cap != null)
          ? cap.location
          : _activeRide!.pickupLatLng;
      final navTo = _activeRide!.dropLatLng;
      final navKey = '${_activeRide!.id}|${_activeRide!.status}';
      final now = DateTime.now();
      final movedKm = _lastTripRouteFrom == null
          ? 999.0
          : OsmService.haversineKm(_lastTripRouteFrom!, navFrom);
      final stale = _lastTripRouteAt == null ||
          now.difference(_lastTripRouteAt!).inSeconds >= 12;
      if (_routePoints.length < 2 ||
          _lastTripRouteKey != navKey ||
          movedKm >= 0.08 ||
          (_activeRide!.status == 'started' && stale)) {
        try {
          final tripRouteRes = await OsmService.fetchRoadRoute(
            navFrom,
            navTo,
            supabaseClient: _db,
            mapplsEnabled: _mapplsEnabled,
          );
          if (tripRouteRes.polyline.length >= 2) {
            _routePoints = tripRouteRes.polyline;
            _activeRemainingKm = tripRouteRes.distanceKm;
          } else if (_routePoints.length < 2) {
            _routePoints = [navFrom, navTo];
            _activeRemainingKm = OsmService.haversineKm(navFrom, navTo);
          }
          _lastTripRouteKey = navKey;
          _lastTripRouteFrom = navFrom;
          _lastTripRouteAt = now;
        } catch (_) {
          if (_routePoints.length < 2) {
            _routePoints = [navFrom, navTo];
            _activeRemainingKm = OsmService.haversineKm(navFrom, navTo);
          }
        }
      }
    }
    notifyListeners();
  }

  Future<({String? paymentUrl, String? orderRef, String? error})>
      createOnlinePaymentOrder({
    required int amount,
    required String purpose, // 'ride_payment' | 'parcel_payment' | 'passenger_wallet_topup'
    String? rideId,
  }) async {
    if (_profile == null) {
      return (paymentUrl: null, orderRef: null, error: 'Please login first.');
    }
    if (amount < 1 || amount > 25000) {
      return (
        paymentUrl: null,
        orderRef: null,
        error: 'Enter a valid amount (₹1 – ₹25,000).'
      );
    }
    try {
      final res = await _db.functions.invoke('create-payment-order', body: {
        'purpose': purpose,
        'amount': amount,
        'profile_id': _profile!.id,
        'ride_id': rideId,
        'customer_name': _profile!.fullName,
        'customer_phone': _profile!.phone,
      });
      final map =
          res.data is Map ? Map<String, dynamic>.from(res.data as Map) : null;
      if (map != null && map['ok'] == true && map['payment_url'] != null) {
        _lastPaymentOrderRef = (map['order_ref'] ?? '').toString();
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('pass_last_order_ref', _lastPaymentOrderRef);
        notifyListeners();
        return (
          paymentUrl: map['payment_url'].toString(),
          orderRef: _lastPaymentOrderRef,
          error: null,
        );
      }
      return (
        paymentUrl: null,
        orderRef: null,
        error: friendlyErrorMessage(
          map?['error'] ?? '',
          fallback:
              'Online payment is temporarily unavailable. Please try again later or pay via cash.',
        ),
      );
    } catch (e) {
      return (
        paymentUrl: null,
        orderRef: null,
        error: friendlyErrorMessage(
          e,
          fallback: 'Unable to start online payment right now. Please try again.',
        ),
      );
    }
  }

  Future<String?> createAndLaunchPaymentOrder({
    required int amount,
    required String purpose, // 'ride_payment' | 'parcel_payment' | 'passenger_wallet_topup'
    String? rideId,
  }) async {
    final res = await createOnlinePaymentOrder(
      amount: amount,
      purpose: purpose,
      rideId: rideId,
    );
    if (res.paymentUrl != null) {
      final uri = Uri.tryParse(res.paymentUrl!);
      if (uri != null) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
      return null;
    }
    return res.error;
  }

  void dismissCompletedPaymentPanel() {
    _pendingPaymentCompletedRide = null;
    notifyListeners();
  }

  Future<bool> verifyPaymentOrder({String? orderRef, String? rideId}) async {
    final ref = (orderRef ?? _lastPaymentOrderRef).trim();
    if (ref.isEmpty && (rideId == null || rideId.isEmpty)) return false;
    try {
      final res = await _db.functions.invoke('verify-payment-order', body: {
        if (ref.isNotEmpty) 'order_ref': ref,
        if (rideId != null && rideId.isNotEmpty) 'ride_id': rideId,
      });
      final map = res.data is Map ? Map<String, dynamic>.from(res.data as Map) : null;
      final paid = map?['paid'] == true;
      if (paid) {
        if (ref == _lastPaymentOrderRef) {
          _lastPaymentOrderRef = '';
          final prefs = await SharedPreferences.getInstance();
          await prefs.remove('pass_last_order_ref');
        }
        _pendingPaymentCompletedRide = null;
        await refreshActiveRide();
        await refreshHistoryAndWallet();
      }
      return paid;
    } catch (_) {
      return false;
    }
  }

  Future<int> autoVerifyPendingPayments() async {
    if (_profile == null || !_backendConfigured || _autoVerifyingPayment) return 0;
    _autoVerifyingPayment = true;
    int credited = 0;
    try {
      await refreshHistoryAndWallet();
      final refs = <String>{};
      if (_lastPaymentOrderRef.isNotEmpty) refs.add(_lastPaymentOrderRef);
      for (final tx in _pendingOnlinePayments) {
        final ref = (tx['order_ref'] ?? '').toString().trim();
        if (ref.isNotEmpty) refs.add(ref);
      }
      for (final ref in refs.take(4)) {
        final paid = await verifyPaymentOrder(orderRef: ref);
        if (paid) credited++;
      }
    } finally {
      _autoVerifyingPayment = false;
    }
    return credited;
  }

  Future<void> onAppResumed() async {
    await NativeBridgeService.setAppInForeground(true);
    if (_profile == null || !_backendConfigured) return;
    await refreshActiveRide();
    await autoVerifyPendingPayments();
  }

  Future<String> askAiAssistant(String message, {String? lang}) async {
    if (_profile == null) return 'Please login first to use GoTurant AI.';
    try {
      final res = await _db.functions.invoke('ai-assistant', body: {
        'role': 'passenger',
        'message': message,
        'lang': lang ?? (_language == AppLanguage.hi ? 'hi' : 'auto'),
        'profile_id': _profile!.id,
        'lat': _pickupLatLng.latitude,
        'lng': _pickupLatLng.longitude,
        'city': _pickupGeoDetails['city'] ?? _profile!.city,
      });
      final map = res.data is Map ? Map<String, dynamic>.from(res.data as Map) : null;
      final reply = (map?['reply'] ?? '').toString().trim();
      if (map?['wallet_synced'] == true) {
        unawaited(refreshHistoryAndWallet());
      }
      if (reply.isNotEmpty) return reply;
      return 'Could not get a response right now. Please try again.';
    } catch (_) {
      return 'Network busy. Please check internet connection and retry.';
    }
  }

  Future<void> cancelActiveRide({
    String cancelledBy = 'passenger',
    String reason = 'Cancelled by Passenger',
  }) async {
    if (_activeRide == null) return;
    final ride = _activeRide!;
    _searchTimer?.cancel();
    int appliedFee = 0;
    try {
      final feeRes = await _db.rpc('cancel_ride_with_fee_atomic', params: {
        'p_ride_id': ride.id,
        'p_cancelled_by': cancelledBy,
        'p_reason': reason,
      });
      appliedFee = (feeRes as num? ?? 0).toInt();
    } catch (_) {
      await _db.from('rides').update({
        'status': 'cancelled',
        'cancelled_by': cancelledBy,
        'cancel_reason': reason,
        'cancelled_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', ride.id);
      if (ride.captainId != null) {
        await _db
            .from('captains')
            .update({'duty_status': 'free'}).eq('id', ride.captainId!);
      }
    }
    _activeRide = null;
    if (appliedFee > 0 && cancelledBy == 'passenger') {
      _rideNotice =
          'Ride cancelled. Late cancellation fee ₹$appliedFee applied to your Wallet.';
    }
    await refreshHistoryAndWallet();
    notifyListeners();
  }

  // --- SOS Emergency Safety Actions ---
  Future<void> triggerSosAlert() async {
    if (_profile == null) return;
    final lat = _pickupLatLng.latitude;
    final lng = _pickupLatLng.longitude;

    await _db.from('sos_alerts').insert({
      'ride_id': _activeRide?.id,
      'triggered_by_phone': _profile!.phone,
      'triggered_by_role': 'passenger',
      'lat': lat,
      'lng': lng,
      'status': 'active',
    });

    if (_activeRide != null) {
      await _db
          .from('rides')
          .update({'sos_triggered': true}).eq('id', _activeRide!.id);
    }
    await refreshActiveRide();
  }

  Future<void> callNumber(String phone) async {
    final uri = Uri(scheme: 'tel', path: phone);
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> shareLiveLocationOnWhatsApp() async {
    final cap = _activeRide?.assignedCaptain;
    final lat = cap?.location.latitude ?? _pickupLatLng.latitude;
    final lng = cap?.location.longitude ?? _pickupLatLng.longitude;
    final eta = _activeRide != null ? 'ETA: $captainEtaFormatted ($captainDistanceKm km away)' : 'Searching Captain';
    final msg = Uri.encodeComponent(
      'Track My Live GoTurant Ride!\n'
      'Ride ID: ${_activeRide?.rideCode ?? "-"}\n'
      'Passenger: ${_profile?.fullName ?? ""} (${_profile?.phone ?? ""})\n'
      'Captain: ${cap?.name ?? "Searching"} (${cap?.phone ?? ""})\n'
      'Vehicle: ${cap?.vehicleModel ?? ""} (${cap?.vehicleNumber ?? ""})\n'
      '$eta\n'
      'Pickup: ${_activeRide?.pickupName ?? _pickupName}\n'
      'Drop: ${_activeRide?.dropName ?? _dropName}\n'
      'Google Maps: https://maps.google.com/?q=$lat,$lng\n'
      'OSM Map: https://www.openstreetmap.org/?mlat=$lat&mlon=$lng#map=16/$lat/$lng',
    );
    final emergencyPhone =
        (_profile?.emergencyContactPhone ?? '').replaceAll(RegExp(r'\D'), '');
    final url = emergencyPhone.isNotEmpty
        ? Uri.parse('https://wa.me/91$emergencyPhone?text=$msg')
        : Uri.parse('https://wa.me/?text=$msg');
    await launchUrl(url, mode: LaunchMode.externalApplication);
  }

  // --- Real UPI App Payment & Custom Wallet (Min ₹10 - Max ₹10,000) ---
  Future<String?> payViaUpiApp({
    required int amount,
    required String note,
  }) async {
    if (amount < 10 || amount > 10000) {
      return 'Amount must be between ₹10 and ₹10,000.';
    }
    if (_companyUpiId.isEmpty) {
      return 'Company UPI ID is not configured in Admin Panel yet.';
    }
    final upiUri = Uri.parse(
      'upi://pay?pa=$_companyUpiId&pn=GoTurant&am=$amount&cu=INR&tn=${Uri.encodeComponent(note)}',
    );
    final launched =
        await launchUrl(upiUri, mode: LaunchMode.externalApplication);
    if (!launched) {
      return 'No UPI app (GPay/PhonePe/Paytm) found on this device.';
    }
    return null;
  }

  Future<String?> submitWalletTopupUtr({
    required int amount,
    required String utrNumber,
  }) async {
    if (_profile == null) return 'Please login first.';
    if (amount < 10 || amount > 10000) {
      return 'Enter valid amount between ₹10 and ₹10,000.';
    }
    final cleanUtr = utrNumber.trim().replaceAll(RegExp(r'\s+'), '');
    if (cleanUtr.length < 8) {
      return 'Enter valid 12-digit UPI UTR / Reference number.';
    }
    try {
      await _db.from('wallet_topup_requests').insert({
        'profile_id': _profile!.id,
        'user_role': 'passenger',
        'amount': amount,
        'utr_number': cleanUtr,
        'payment_gateway': 'upi_utr',
        'status': 'pending',
      });
      await refreshHistoryAndWallet();
      return null;
    } catch (e) {
      return friendlyErrorMessage(
        e,
        fallback: 'Could not submit payment reference. Please try again.',
      );
    }
  }

  Future<String?> submitSupportTicket({
    String? topic,
    String? description,
    String? subject,
    String? message,
    String? rideCode,
    String? sourceScreen,
  }) async {
    if (_profile == null) return 'Please login first.';
    final cleanTopic = (topic ?? subject ?? 'General Support').trim();
    final cleanDesc = (description ?? message ?? '').trim();
    if (cleanDesc.isEmpty) return 'Please describe your issue.';
    try {
      await _db.from('support_tickets').insert({
        'profile_id': _profile!.id,
        'user_phone': _profile!.phone,
        'user_role': 'passenger',
        'topic': cleanTopic,
        'description': cleanDesc,
        if (rideCode != null && rideCode.isNotEmpty) 'ride_code': rideCode,
        if (sourceScreen != null && sourceScreen.isNotEmpty)
          'source_screen': sourceScreen,
      });
      await refreshHistoryAndWallet();
      return null;
    } catch (e) {
      return friendlyErrorMessage(
        e,
        fallback: 'Could not submit your request. Please try again.',
      );
    }
  }

  Future<String?> submitFeedback({
    required int stars,
    required String category,
    required String comment,
  }) async {
    if (_profile == null) return 'Please login first.';
    final clean = comment.trim();
    if (clean.isEmpty) return 'Please enter your feedback first.';
    return submitSupportTicket(
      topic: 'Customer Feedback ($stars/5 ★) • $category',
      description: clean,
      sourceScreen: 'passenger_app_feedback',
    );
  }

  Future<void> refreshHistoryAndWallet() async {
    if (_profile == null) return;
    final prof = await _db
        .from('profiles')
        .select()
        .eq('id', _profile!.id)
        .maybeSingle();
    if (prof != null) _profile = PassengerProfile.fromJson(prof);

    final history = await _db
        .from('rides')
        .select()
        .eq('passenger_id', _profile!.id)
        .order('created_at', ascending: false)
        .limit(40);
    _rideHistory = List<Map<String, dynamic>>.from(history as List);

    final txns = await _db
        .from('wallet_transactions')
        .select()
        .eq('profile_id', _profile!.id)
        .order('created_at', ascending: false)
        .limit(30);
    _walletTxns = List<Map<String, dynamic>>.from(txns as List);

    try {
      final topups = await _db
          .from('wallet_topup_requests')
          .select()
          .eq('profile_id', _profile!.id)
          .order('created_at', ascending: false)
          .limit(15);
      _topupRequests = List<Map<String, dynamic>>.from(topups as List);
    } catch (_) {}

    try {
      final since = DateTime.now().subtract(const Duration(hours: 24)).toIso8601String();
      final pendingTx = await _db
          .from('payment_transactions')
          .select()
          .eq('profile_id', _profile!.id)
          .eq('status', 'created')
          .gte('created_at', since)
          .order('created_at', ascending: false)
          .limit(5);
      _pendingOnlinePayments = List<Map<String, dynamic>>.from(pendingTx as List);
    } catch (_) {}

    final tix = await _db
        .from('support_tickets')
        .select()
        .eq('profile_id', _profile!.id)
        .order('created_at', ascending: false)
        .limit(20);
    _supportTickets = List<Map<String, dynamic>>.from(tix as List);
    notifyListeners();
  }

  @override
  void dispose() {
    _resendTimer?.cancel();
    _pollTimer?.cancel();
    _etaTickTimer?.cancel();
    _confirmTimer?.cancel();
    _searchTimer?.cancel();
    _gpsSub?.cancel();
    _authSub?.cancel();
    _confirmAlertPlayer.dispose();
    super.dispose();
  }
}
