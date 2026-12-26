import 'dart:convert';
import 'dart:math' as math;
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class OsmPlaceResult {
  final String name;
  final String displayName;
  final LatLng point;
  final double? distanceKm;
  final bool isHistory;
  final bool isLocalLandmark;
  final bool isMappls;

  const OsmPlaceResult({
    required this.name,
    required this.displayName,
    required this.point,
    this.distanceKm,
    this.isHistory = false,
    this.isLocalLandmark = false,
    this.isMappls = false,
  });

  bool get isFarDistrict => (distanceKm ?? 0) > 80.0;
}

class OsmRouteResult {
  final double distanceKm;
  final List<LatLng> polyline;

  const OsmRouteResult({
    required this.distanceKm,
    required this.polyline,
  });
}

/// Hybrid Multi-Source Location Search & Routing:
/// 1) Local Supabase Landmarks (₹0)
/// 2) Mappls (MapmyIndia) via Supabase `mappls-proxy` (when enabled by Owner)
/// 3) Google Places (optional fallback if key provided)
/// 4) Free OpenStreetMap Photon + Nominatim + OSRM fallback (zero single point of failure)
class OsmService {
  OsmService._();

  static const Map<String, String> _headers = {
    'User-Agent': 'GoTurantPassengerApp/2.1 (https://goturant.dpdns.org)',
  };

  static Future<List<OsmPlaceResult>> searchPlaces({
    required String query,
    required LatLng near,
    List<OsmPlaceResult> localPlaces = const [],
    String googlePlacesApiKey = '',
    SupabaseClient? supabaseClient,
    bool mapplsEnabled = false,
  }) async {
    final clean = query.trim();
    if (clean.length < 2) return [];

    final List<OsmPlaceResult> combined = [];
    final qLower = clean.toLowerCase();

    // 1. Local City/Village Landmarks from Admin local_places table
    for (final lp in localPlaces) {
      if (lp.name.toLowerCase().contains(qLower) ||
          lp.displayName.toLowerCase().contains(qLower)) {
        combined.add(OsmPlaceResult(
          name: lp.name,
          displayName: lp.displayName,
          point: lp.point,
          distanceKm: haversineKm(near, lp.point),
          isLocalLandmark: true,
        ));
      }
    }

    // 2. Hybrid Mappls Indian hyper-local search (villages, chaurahas, shops)
    if (mapplsEnabled && supabaseClient != null && combined.length < 6) {
      try {
        final mpRes = await _searchViaMappls(supabaseClient, clean, near);
        for (final item in mpRes) {
          if (!combined.any((e) =>
              e.name.toLowerCase() == item.name.toLowerCase() &&
              haversineKm(e.point, item.point) < 0.4)) {
            combined.add(item);
          }
        }
      } catch (_) {}
    }

    // 3. Google Places API (optional if Owner configured)
    if (googlePlacesApiKey.trim().isNotEmpty && combined.length < 5) {
      final gResults = await _searchGooglePlaces(clean, near, googlePlacesApiKey.trim());
      for (final g in gResults) {
        if (!combined.any((e) => e.name.toLowerCase() == g.name.toLowerCase())) {
          combined.add(g);
        }
      }
    }

    // 4 & 5. Run Pincode lookup (if 6 digits) + Photon + Nominatim Bounded in parallel (fast!)
    final isSixDigitPin = RegExp(r'^\d{6}$').hasMatch(clean);
    Future<List<OsmPlaceResult>> fetchPhoton() async {
      final List<OsmPlaceResult> list = [];
      try {
        final photonUri = Uri.https('photon.komoot.io', '/api/', {
          'q': clean,
          'lat': near.latitude.toString(),
          'lon': near.longitude.toString(),
          'limit': '8',
        });
        final pRes = await http.get(photonUri, headers: _headers).timeout(const Duration(seconds: 5));
        if (pRes.statusCode == 200) {
          final jsonMap = jsonDecode(pRes.body) as Map<String, dynamic>;
          final features = (jsonMap['features'] as List<dynamic>? ?? []);
          for (final raw in features) {
            final f = raw as Map<String, dynamic>;
            final coords = (f['geometry']?['coordinates'] as List<dynamic>? ?? []);
            if (coords.length < 2) continue;
            final lng = (coords[0] as num).toDouble();
            final lat = (coords[1] as num).toDouble();
            final props = (f['properties'] as Map<String, dynamic>? ?? {});
            final name = (props['name'] ?? props['street'] ?? props['city'] ?? clean).toString();
            final parts = [
              props['street'],
              props['locality'] ?? props['suburb'],
              props['city'] ?? props['town'] ?? props['village'],
              props['state'],
            ].where((e) => e != null && e.toString().trim().isNotEmpty).map((e) => e.toString()).toList();
            final pt = LatLng(lat, lng);
            list.add(OsmPlaceResult(
              name: name,
              displayName: parts.isEmpty ? name : parts.join(', '),
              point: pt,
              distanceKm: haversineKm(near, pt),
            ));
          }
        }
      } catch (_) {}
      return list;
    }

    Future<List<OsmPlaceResult>> fetchPinPostal() async {
      if (!isSixDigitPin) return [];
      final List<OsmPlaceResult> list = [];
      try {
        final res = await http
            .get(Uri.parse('https://api.postalpincode.in/pincode/$clean'))
            .timeout(const Duration(seconds: 5));
        if (res.statusCode == 200) {
          final arr = jsonDecode(res.body) as List<dynamic>;
          final row = arr.isNotEmpty ? arr.first as Map<String, dynamic> : null;
          final pos = row?['PostOffice'] as List<dynamic>? ?? [];
          if (row?['Status'] == 'Success' && pos.isNotEmpty) {
            final first = pos.first as Map<String, dynamic>;
            final dist = (first['District'] ?? '').toString();
            final st = (first['State'] ?? '').toString();
            final geo = await _searchNominatim('$dist, $st, India', near, bounded: false);
            if (geo.isNotEmpty) {
              final center = geo.first.point;
              final names = pos.take(5).map((p) => (p['Name'] ?? '').toString()).where((n) => n.isNotEmpty).join(', ');
              list.add(OsmPlaceResult(
                name: 'PIN $clean • $dist',
                displayName: '$names ($dist, $st)',
                point: center,
                distanceKm: haversineKm(near, center),
              ));
            }
          }
        }
      } catch (_) {}
      return list;
    }

    if (combined.length < 6) {
      final parallel = await Future.wait<List<OsmPlaceResult>>([
        fetchPinPostal(),
        fetchPhoton(),
        _searchNominatim(clean, near, bounded: true).catchError((_) => <OsmPlaceResult>[]),
      ]);
      for (final group in parallel) {
        for (final item in group) {
          if (!combined.any((e) =>
              (e.name.toLowerCase() == item.name.toLowerCase() && haversineKm(e.point, item.point) < 0.3) ||
              (haversineKm(e.point, item.point) < 0.15 && !isSixDigitPin))) {
            combined.add(item);
          }
        }
      }
    }

    // 6. India-wide Nominatim Fallback (if still empty)
    if (combined.isEmpty) {
      try {
        final nomGlobal = await _searchNominatim(clean, near, bounded: false);
        combined.addAll(nomGlobal);
      } catch (_) {}
    }

    // Sort nearest first so local villages/stops always outrank 279 km distant district matches!
    combined.sort((a, b) => (a.distanceKm ?? 9999).compareTo(b.distanceKm ?? 9999));
    return combined.take(12).toList();
  }

  static Future<List<OsmPlaceResult>> _searchViaMappls(
    SupabaseClient client,
    String query,
    LatLng near,
  ) async {
    final List<OsmPlaceResult> out = [];
    final res = await client.functions.invoke('mappls-proxy', body: {
      'action': 'autosuggest',
      'query': query,
      'lat': near.latitude,
      'lng': near.longitude,
    });
    final map = res.data is Map ? Map<String, dynamic>.from(res.data as Map) : null;
    if (map == null || map['ok'] != true) return out;
    final list = (map['results'] as List<dynamic>? ?? []).take(6);
    for (final raw in list) {
      final m = Map<String, dynamic>.from(raw as Map);
      double lat = (m['latitude'] as num?)?.toDouble() ?? (m['lat'] as num?)?.toDouble() ?? 0.0;
      double lng = (m['longitude'] as num?)?.toDouble() ?? (m['lng'] as num?)?.toDouble() ?? 0.0;
      final eloc = (m['eLoc'] ?? '').toString();
      if ((lat == 0.0 || lng == 0.0) && eloc.isNotEmpty) {
        try {
          final det = await client.functions.invoke('mappls-proxy', body: {
            'action': 'eloc',
            'eloc': eloc,
          });
          final dMap = det.data is Map ? Map<String, dynamic>.from(det.data as Map) : null;
          final entity = dMap?['data'] as Map?;
          lat = (entity?['latitude'] as num?)?.toDouble() ?? 0.0;
          lng = (entity?['longitude'] as num?)?.toDouble() ?? 0.0;
        } catch (_) {}
      }
      if (lat == 0.0 || lng == 0.0) continue;
      final pt = LatLng(lat, lng);
      final name = (m['placeName'] ?? m['alternateName'] ?? query).toString();
      final addr = (m['placeAddress'] ?? name).toString();
      out.add(OsmPlaceResult(
        name: name,
        displayName: addr,
        point: pt,
        distanceKm: haversineKm(near, pt),
        isMappls: true,
      ));
    }
    return out;
  }

  static Future<List<OsmPlaceResult>> _searchNominatim(
    String clean,
    LatLng near, {
    required bool bounded,
  }) async {
    final params = <String, String>{
      'q': clean,
      'format': 'json',
      'countrycodes': 'in',
      'limit': '7',
      'addressdetails': '1',
    };
    if (bounded) {
      final minLon = near.longitude - 0.65;
      final maxLon = near.longitude + 0.65;
      final minLat = near.latitude - 0.65;
      final maxLat = near.latitude + 0.65;
      params['viewbox'] = '$minLon,$maxLat,$maxLon,$minLat';
      params['bounded'] = '1';
    }
    final uri = Uri.https('nominatim.openstreetmap.org', '/search', params);
    final res = await http.get(uri, headers: _headers).timeout(const Duration(seconds: 7));
    if (res.statusCode != 200) return [];
    final arr = jsonDecode(res.body) as List<dynamic>;
    final List<OsmPlaceResult> out = [];
    for (final item in arr) {
      final m = item as Map<String, dynamic>;
      final lat = double.tryParse(m['lat'].toString()) ?? 0;
      final lng = double.tryParse(m['lon'].toString()) ?? 0;
      if (lat == 0 || lng == 0) continue;
      final pt = LatLng(lat, lng);
      final disp = (m['display_name'] ?? clean).toString();
      final shortName = disp.split(',').first.trim();
      out.add(OsmPlaceResult(
        name: shortName.isNotEmpty ? shortName : clean,
        displayName: disp,
        point: pt,
        distanceKm: haversineKm(near, pt),
      ));
    }
    return out;
  }

  static Future<List<OsmPlaceResult>> _searchGooglePlaces(
    String query,
    LatLng near,
    String apiKey,
  ) async {
    final List<OsmPlaceResult> out = [];
    try {
      final acUri = Uri.https(
        'maps.googleapis.com',
        '/maps/api/place/autocomplete/json',
        {
          'input': query,
          'components': 'country:in',
          'location': '${near.latitude},${near.longitude}',
          'radius': '35000',
          'key': apiKey,
        },
      );
      final acRes = await http.get(acUri).timeout(const Duration(seconds: 7));
      if (acRes.statusCode != 200) return out;
      final acJson = jsonDecode(acRes.body) as Map<String, dynamic>;
      final preds = (acJson['predictions'] as List<dynamic>? ?? []).take(5);
      for (final p in preds) {
        final pred = p as Map<String, dynamic>;
        final placeId = (pred['place_id'] ?? '').toString();
        if (placeId.isEmpty) continue;
        final detUri = Uri.https(
          'maps.googleapis.com',
          '/maps/api/place/details/json',
          {'place_id': placeId, 'fields': 'name,formatted_address,geometry', 'key': apiKey},
        );
        final detRes = await http.get(detUri).timeout(const Duration(seconds: 6));
        if (detRes.statusCode != 200) continue;
        final res = (jsonDecode(detRes.body) as Map<String, dynamic>)['result'] as Map<String, dynamic>?;
        final loc = res?['geometry']?['location'] as Map<String, dynamic>?;
        if (loc == null) continue;
        final pt = LatLng((loc['lat'] as num).toDouble(), (loc['lng'] as num).toDouble());
        out.add(OsmPlaceResult(
          name: (res?['name'] ?? pred['description']).toString(),
          displayName: (res?['formatted_address'] ?? pred['description']).toString(),
          point: pt,
          distanceKm: haversineKm(near, pt),
        ));
      }
    } catch (_) {}
    return out;
  }

  static Future<String> reverseGeocode(
    LatLng point, {
    String googlePlacesApiKey = '',
    SupabaseClient? supabaseClient,
    bool mapplsEnabled = false,
  }) async {
    if (mapplsEnabled && supabaseClient != null) {
      try {
        final res = await supabaseClient.functions.invoke('mappls-proxy', body: {
          'action': 'rev_geocode',
          'lat': point.latitude,
          'lng': point.longitude,
        });
        final m = res.data is Map ? Map<String, dynamic>.from(res.data as Map) : null;
        final results = m?['results'] as List<dynamic>? ?? [];
        if (m?['ok'] == true && results.isNotEmpty) {
          final first = Map<String, dynamic>.from(results.first as Map);
          final addr = (first['formatted_address'] ?? '').toString();
          if (addr.isNotEmpty) {
            return addr.split(',').take(3).join(', ').trim();
          }
        }
      } catch (_) {}
    }

    if (googlePlacesApiKey.trim().isNotEmpty) {
      try {
        final gUri = Uri.https('maps.googleapis.com', '/maps/api/geocode/json', {
          'latlng': '${point.latitude},${point.longitude}',
          'key': googlePlacesApiKey.trim(),
        });
        final gRes = await http.get(gUri).timeout(const Duration(seconds: 6));
        if (gRes.statusCode == 200) {
          final results = (jsonDecode(gRes.body) as Map<String, dynamic>)['results'] as List<dynamic>? ?? [];
          if (results.isNotEmpty) {
            final addr = (results.first['formatted_address'] ?? '').toString();
            if (addr.isNotEmpty) return addr.split(',').take(3).join(', ').trim();
          }
        }
      } catch (_) {}
    }

    try {
      final uri = Uri.https('nominatim.openstreetmap.org', '/reverse', {
        'lat': point.latitude.toString(),
        'lon': point.longitude.toString(),
        'format': 'json',
      });
      final res = await http.get(uri, headers: _headers).timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final display = (jsonDecode(res.body)['display_name'] ?? '').toString();
        if (display.isNotEmpty) return display.split(',').take(3).join(', ').trim();
      }
    } catch (_) {}
    return '${point.latitude.toStringAsFixed(4)}, ${point.longitude.toStringAsFixed(4)}';
  }

  static Future<OsmRouteResult> fetchRoadRoute(
    LatLng from,
    LatLng to, {
    SupabaseClient? supabaseClient,
    bool mapplsEnabled = false,
  }) async {
    if (mapplsEnabled && supabaseClient != null) {
      try {
        final coords = '${from.longitude},${from.latitude};${to.longitude},${to.latitude}';
        final res = await supabaseClient.functions.invoke('mappls-proxy', body: {
          'action': 'route',
          'profile': 'driving',
          'coordinates': coords,
        });
        final m = res.data is Map ? Map<String, dynamic>.from(res.data as Map) : null;
        final routes = m?['data']?['routes'] as List<dynamic>? ?? [];
        if (m?['ok'] == true && routes.isNotEmpty) {
          final first = routes[0] as Map<String, dynamic>;
          final double meters = (first['distance'] as num? ?? 0).toDouble();
          final coordsList = first['geometry']?['coordinates'] as List<dynamic>? ?? [];
          if (coordsList.isNotEmpty) {
            final points = coordsList
                .map((c) => LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble()))
                .toList();
            final km = double.parse((meters / 1000.0).toStringAsFixed(1));
            return OsmRouteResult(distanceKm: km < 0.5 ? 0.5 : km, polyline: points);
          }
        }
      } catch (_) {}
    }

    try {
      final url = Uri.parse(
        'https://router.project-osrm.org/route/v1/driving/'
        '${from.longitude},${from.latitude};${to.longitude},${to.latitude}'
        '?overview=full&geometries=geojson',
      );
      final res = await http.get(url, headers: _headers).timeout(const Duration(seconds: 10));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        final routes = data['routes'] as List<dynamic>?;
        if (routes != null && routes.isNotEmpty) {
          final first = routes[0] as Map<String, dynamic>;
          final double meters = (first['distance'] as num).toDouble();
          final coords = (first['geometry']['coordinates'] as List<dynamic>);
          final points = coords
              .map((c) => LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble()))
              .toList();
          final km = double.parse((meters / 1000.0).toStringAsFixed(1));
          return OsmRouteResult(
            distanceKm: km < 0.5 ? 0.5 : km,
            polyline: points,
          );
        }
      }
    } catch (_) {}
    final fallbackKm = haversineKm(from, to);
    return OsmRouteResult(distanceKm: fallbackKm, polyline: [from, to]);
  }

  static double haversineKm(LatLng from, LatLng to) {
    const double r = 6371.0;
    final double dLat = (to.latitude - from.latitude) * (math.pi / 180.0);
    final double dLon = (to.longitude - from.longitude) * (math.pi / 180.0);
    final double a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(from.latitude * (math.pi / 180.0)) *
            math.cos(to.latitude * (math.pi / 180.0)) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    final double c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    final double dist = r * c;
    return dist < 0.1 ? 0.1 : double.parse(dist.toStringAsFixed(1));
  }

  /// Reverse-geocodes GPS into structured India region fields (State, District, City, Village, Pincode).
  static Future<Map<String, String>> reverseGeocodeDetails(LatLng point) async {
    final fallback = <String, String>{
      'address': '${point.latitude.toStringAsFixed(4)}, ${point.longitude.toStringAsFixed(4)}',
      'state': '',
      'district': '',
      'city': '',
      'villageArea': '',
      'pincode': '',
    };
    try {
      final url = Uri.parse(
        'https://nominatim.openstreetmap.org/reverse?format=jsonv2'
        '&lat=${point.latitude}&lon=${point.longitude}&addressdetails=1',
      );
      final res = await http.get(url, headers: {
        'User-Agent': 'GoTurantPassengerApp/2.0.9',
      }).timeout(const Duration(seconds: 6));
      if (res.statusCode != 200) return fallback;
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      final addr = data['address'] is Map
          ? Map<String, dynamic>.from(data['address'] as Map)
          : <String, dynamic>{};
      final village = (addr['village'] ??
              addr['hamlet'] ??
              addr['suburb'] ??
              addr['neighbourhood'] ??
              addr['town'] ??
              '')
          .toString()
          .trim();
      final city = (addr['city'] ??
              addr['town'] ??
              addr['municipality'] ??
              addr['state_district'] ??
              addr['county'] ??
              village)
          .toString()
          .trim();
      final district = (addr['state_district'] ?? addr['county'] ?? city)
          .toString()
          .trim();
      final state = (addr['state'] ?? '').toString().trim();
      final pincode = (addr['postcode'] ?? '').toString().trim();
      final displayName = (data['display_name'] ?? fallback['address']).toString();
      return {
        'address': displayName,
        'state': state,
        'district': district,
        'city': city,
        'villageArea': village,
        'pincode': pincode,
      };
    } catch (_) {
      return fallback;
    }
  }
}
