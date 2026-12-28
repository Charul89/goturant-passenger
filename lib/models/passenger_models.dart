import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

enum VehicleCategory { eRickshaw, auto, bike, cabNonAc, cab, cabSuv }

extension VehicleCategoryDb on VehicleCategory {
  String get dbKey {
    switch (this) {
      case VehicleCategory.eRickshaw:
        return 'e_rickshaw';
      case VehicleCategory.auto:
        return 'auto';
      case VehicleCategory.bike:
        return 'bike';
      case VehicleCategory.cabNonAc:
        return 'cab_non_ac';
      case VehicleCategory.cab:
        return 'cab';
      case VehicleCategory.cabSuv:
        return 'cab_suv';
    }
  }

  String get displayName {
    switch (this) {
      case VehicleCategory.eRickshaw:
        return 'E-Rickshaw';
      case VehicleCategory.auto:
        return 'Auto';
      case VehicleCategory.bike:
        return 'Bike';
      case VehicleCategory.cabNonAc:
        return 'Cab Non-AC';
      case VehicleCategory.cab:
        return 'Cab AC';
      case VehicleCategory.cabSuv:
        return 'Cab SUV (6-7S)';
    }
  }

  IconData get icon {
    switch (this) {
      case VehicleCategory.eRickshaw:
        return Icons.electric_rickshaw;
      case VehicleCategory.auto:
        return Icons.local_taxi;
      case VehicleCategory.bike:
        return Icons.two_wheeler;
      case VehicleCategory.cabNonAc:
      case VehicleCategory.cab:
      case VehicleCategory.cabSuv:
        return Icons.directions_car;
    }
  }

  String get svgAsset {
    switch (this) {
      case VehicleCategory.eRickshaw:
        return 'assets/images/service_erickshaw.svg';
      case VehicleCategory.auto:
        return 'assets/images/service_auto.svg';
      case VehicleCategory.bike:
        return 'assets/images/service_bike.svg';
      case VehicleCategory.cabNonAc:
        return 'assets/images/service_cab_non_ac.svg';
      case VehicleCategory.cab:
        return 'assets/images/service_cab.svg';
      case VehicleCategory.cabSuv:
        return 'assets/images/service_cab_suv.svg';
    }
  }

  static VehicleCategory fromDb(String raw) {
    switch (raw) {
      case 'e_rickshaw':
        return VehicleCategory.eRickshaw;
      case 'auto':
        return VehicleCategory.auto;
      case 'bike':
        return VehicleCategory.bike;
      case 'cab_non_ac':
        return VehicleCategory.cabNonAc;
      case 'cab':
        return VehicleCategory.cab;
      case 'cab_suv':
        return VehicleCategory.cabSuv;
      default:
        return VehicleCategory.eRickshaw;
    }
  }
}

class SavedPlace {
  final String name;
  final String area;
  final double lat;
  final double lng;

  const SavedPlace({
    required this.name,
    required this.area,
    required this.lat,
    required this.lng,
  });

  LatLng get point => LatLng(lat, lng);

  Map<String, dynamic> toJson() => {
        'name': name,
        'area': area,
        'lat': lat,
        'lng': lng,
      };

  factory SavedPlace.fromJson(Map<String, dynamic> json) => SavedPlace(
        name: (json['name'] ?? '').toString(),
        area: (json['area'] ?? '').toString(),
        lat: (json['lat'] as num).toDouble(),
        lng: (json['lng'] as num).toDouble(),
      );
}

class PricingRule {
  final VehicleCategory category;
  final int baseFare;
  final int perKmRate;
  final int platformFee;
  final int commissionPercent;
  final double surgeMultiplier;
  final double maxPickupRadiusKm;
  final double maxTripDistanceKm;
  final bool parcelEnabled;
  final int parcelBaseFare;
  final int parcelPerKm;
  final double parcelMaxWeightKg;

  const PricingRule({
    required this.category,
    required this.baseFare,
    required this.perKmRate,
    required this.platformFee,
    required this.commissionPercent,
    required this.surgeMultiplier,
    this.maxPickupRadiusKm = 4.5,
    this.maxTripDistanceKm = 50.0,
    this.parcelEnabled = true,
    this.parcelBaseFare = 20,
    this.parcelPerKm = 8,
    this.parcelMaxWeightKg = 15.0,
  });

  factory PricingRule.fromJson(Map<String, dynamic> json) {
    final cat = VehicleCategoryDb.fromDb((json['vehicle_category'] ?? '').toString());
    final defPickup = switch (cat) {
      VehicleCategory.eRickshaw => 3.0,
      VehicleCategory.bike => 4.0,
      VehicleCategory.auto => 5.0,
      VehicleCategory.cabNonAc => 10.0,
      VehicleCategory.cab => 10.0,
      VehicleCategory.cabSuv => 12.0,
    };
    final defMaxTrip = switch (cat) {
      VehicleCategory.eRickshaw => 15.0,
      VehicleCategory.bike => 40.0,
      VehicleCategory.auto => 50.0,
      VehicleCategory.cabNonAc => 600.0,
      VehicleCategory.cab => 600.0,
      VehicleCategory.cabSuv => 800.0,
    };
    final defWeight = switch (cat) {
      VehicleCategory.bike => 5.0,
      VehicleCategory.auto => 25.0,
      VehicleCategory.eRickshaw => 50.0,
      VehicleCategory.cabNonAc => 100.0,
      VehicleCategory.cab => 100.0,
      VehicleCategory.cabSuv => 200.0,
    };
    final isCabTier = cat == VehicleCategory.cab ||
        cat == VehicleCategory.cabNonAc ||
        cat == VehicleCategory.cabSuv;
    return PricingRule(
      category: cat,
      baseFare: (json['base_fare'] as num).toInt(),
      perKmRate: (json['per_km_rate'] as num).toInt(),
      platformFee: (json['platform_fee'] as num? ?? 0).toInt(),
      commissionPercent: (json['commission_percent'] as num? ?? 12).toInt(),
      surgeMultiplier: (json['surge_multiplier'] as num? ?? 1.0).toDouble(),
      maxPickupRadiusKm: (json['max_pickup_radius_km'] as num? ?? defPickup).toDouble(),
      maxTripDistanceKm: (json['max_trip_distance_km'] as num? ?? defMaxTrip).toDouble(),
      parcelEnabled: json['parcel_enabled'] as bool? ?? !isCabTier,
      parcelBaseFare: (json['parcel_base_fare'] as num? ?? 20).toInt(),
      parcelPerKm: (json['parcel_per_km'] as num? ?? 8).toInt(),
      parcelMaxWeightKg: (json['parcel_max_weight_kg'] as num? ?? defWeight).toDouble(),
    );
  }

  int estimateFare(
    double distanceKm, {
    bool isSharedERickshaw = false,
    bool isParcel = false,
    bool surgeEnabled = false,
    double maxSurgeCap = 1.5,
  }) {
    final bf = isParcel ? parcelBaseFare : baseFare;
    final pkm = isParcel ? parcelPerKm : perKmRate;
    final mult = surgeEnabled ? surgeMultiplier.clamp(1.0, maxSurgeCap) : 1.0;
    final raw = ((bf + (distanceKm * pkm)) * mult) + platformFee;
    final adjusted = (!isParcel && category == VehicleCategory.eRickshaw && isSharedERickshaw)
        ? raw * 0.65
        : raw;
    return adjusted.round().clamp(10, 25000);
  }
}

class FreeCaptainMarker {
  final String id;
  final VehicleCategory category;
  final LatLng location;
  final String vehicleNumber;
  final String vehicleModel;
  final double rating;
  final String name;
  final String phone;
  final String profilePhotoUrl;
  final bool allowLowerCabTiers;

  const FreeCaptainMarker({
    required this.id,
    required this.category,
    required this.location,
    required this.vehicleNumber,
    required this.vehicleModel,
    required this.rating,
    required this.name,
    required this.phone,
    this.profilePhotoUrl = '',
    this.allowLowerCabTiers = true,
  });
}

class PassengerProfile {
  final String id;
  final String phone;
  final String fullName;
  final String email;
  final String gender;
  final String dob;
  final String emergencyContactName;
  final String emergencyContactPhone;
  final List<Map<String, String>> emergencyContacts;
  final int walletBalance;
  final DateTime? powerPassExpiry;
  final DateTime? createdAt;
  final bool alwaysUseCoins;
  final double rating;
  final String referralCode;
  final int coins;
  final Map<String, dynamic>? savedHome;
  final Map<String, dynamic>? savedWork;
  final String stateName;
  final String district;
  final String city;
  final String villageArea;
  final String pincode;
  final bool codBlocked;

  const PassengerProfile({
    required this.id,
    required this.phone,
    required this.fullName,
    this.email = '',
    required this.gender,
    this.dob = '',
    required this.emergencyContactName,
    required this.emergencyContactPhone,
    this.emergencyContacts = const [],
    required this.walletBalance,
    this.powerPassExpiry,
    this.createdAt,
    this.alwaysUseCoins = false,
    required this.rating,
    required this.referralCode,
    required this.coins,
    this.savedHome,
    this.savedWork,
    this.stateName = '',
    this.district = '',
    this.city = '',
    this.villageArea = '',
    this.pincode = '',
    this.codBlocked = false,
  });

  bool get hasActivePowerPass =>
      powerPassExpiry != null && powerPassExpiry!.isAfter(DateTime.now());

  factory PassengerProfile.fromJson(Map<String, dynamic> json) {
    final rawContacts = json['emergency_contacts'];
    final contactsList = <Map<String, String>>[];
    if (rawContacts is List) {
      for (final item in rawContacts) {
        if (item is Map) {
          contactsList.add({
            'name': (item['name'] ?? '').toString(),
            'phone': (item['phone'] ?? '').toString(),
          });
        }
      }
    }
    return PassengerProfile(
      id: json['id'].toString(),
      phone: (json['phone'] ?? '').toString(),
      fullName: (json['full_name'] ?? '').toString(),
      email: (json['email'] ?? '').toString(),
      gender: (json['gender'] ?? 'prefer_not_to_say').toString(),
      dob: (json['dob'] ?? '').toString(),
      emergencyContactName: (json['emergency_contact_name'] ?? '').toString(),
      emergencyContactPhone: (json['emergency_contact_phone'] ?? '').toString(),
      emergencyContacts: contactsList,
      walletBalance: (json['wallet_balance'] as num? ?? 0).toInt(),
      powerPassExpiry: json['power_pass_expiry'] != null
          ? DateTime.tryParse(json['power_pass_expiry'].toString())
          : null,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString())
          : null,
      alwaysUseCoins: json['always_use_coins'] == true,
      rating: (json['rating'] as num? ?? 5.0).toDouble(),
      referralCode: (json['referral_code'] ?? 'GT50').toString(),
      coins: (json['coins'] as num? ?? 0).toInt(),
      savedHome: json['saved_home'] is Map
          ? Map<String, dynamic>.from(json['saved_home'] as Map)
          : null,
      savedWork: json['saved_work'] is Map
          ? Map<String, dynamic>.from(json['saved_work'] as Map)
          : null,
      stateName: (json['state'] ?? '').toString(),
      district: (json['district'] ?? '').toString(),
      city: (json['city'] ?? '').toString(),
      villageArea: (json['village_area'] ?? '').toString(),
      pincode: (json['pincode'] ?? '').toString(),
      codBlocked: json['cod_blocked'] == true,
    );
  }
}

class LiveRide {
  final String id;
  final String rideCode;
  final String? captainId;
  final VehicleCategory category;
  final String pickupName;
  final LatLng pickupLatLng;
  final String dropName;
  final LatLng dropLatLng;
  final double distanceKm;
  final double? actualDistanceKm;
  final int extraKmFare;
  final int finalFare;
  final String paymentMethod;
  final String paymentStatus;
  final String otp;
  final String dropOtp;
  final String status;
  final bool passengerConfirmed;
  final DateTime? acceptedAt;
  final DateTime? scheduledFor;
  final String riderName;
  final String riderPhone;
  final List<Map<String, dynamic>> quickChat;
  final int? passengerRating;
  final bool sosTriggered;
  final FreeCaptainMarker? assignedCaptain;
  final String bookingType;
  final String pickupLandmark;
  final String receiverName;
  final String receiverPhone;
  final double parcelWeightKg;
  final String parcelDescription;
  final String parcelPayer;
  final int durationMin;
  final double pickupDistanceKm;

  const LiveRide({
    required this.id,
    required this.rideCode,
    required this.captainId,
    required this.category,
    required this.pickupName,
    required this.pickupLatLng,
    required this.dropName,
    required this.dropLatLng,
    required this.distanceKm,
    this.actualDistanceKm,
    this.extraKmFare = 0,
    required this.finalFare,
    required this.paymentMethod,
    this.paymentStatus = 'pending',
    required this.otp,
    this.dropOtp = '',
    required this.status,
    this.passengerConfirmed = false,
    this.acceptedAt,
    this.scheduledFor,
    this.riderName = '',
    this.riderPhone = '',
    this.quickChat = const [],
    this.passengerRating,
    required this.sosTriggered,
    this.assignedCaptain,
    this.bookingType = 'ride',
    this.pickupLandmark = '',
    this.receiverName = '',
    this.receiverPhone = '',
    this.parcelWeightKg = 0,
    this.parcelDescription = '',
    this.parcelPayer = 'sender',
    this.durationMin = 0,
    this.pickupDistanceKm = 0.5,
  });

  bool get isParcel => bookingType == 'parcel';

  bool get isActive =>
      status == 'searching' ||
      status == 'accepted' ||
      status == 'arriving' ||
      status == 'started';
}
