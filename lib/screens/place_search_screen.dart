import 'dart:async';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:speech_to_text/speech_to_text.dart';
import '../core/theme/app_theme.dart';
import '../services/osm_service.dart';
import '../state/passenger_controller.dart';

/// Rapido-style Location Search Screen with Voice Mic, Auto-Typing, History (↺), Favourites (❤️) & km Distance.
class PlaceSearchScreen extends StatefulWidget {
  final bool isPickup;
  final String? initialQuery;
  final bool startVoiceOnOpen;

  const PlaceSearchScreen({
    super.key,
    required this.isPickup,
    this.initialQuery,
    this.startVoiceOnOpen = false,
  });

  @override
  State<PlaceSearchScreen> createState() => _PlaceSearchScreenState();
}

class _PlaceSearchScreenState extends State<PlaceSearchScreen> {
  final _searchCtrl = TextEditingController();
  final _speech = SpeechToText();
  Timer? _debounce;
  List<OsmPlaceResult> _results = [];
  bool _loading = false;
  bool _listening = false;
  String _voiceStatus = '';

  @override
  void initState() {
    super.initState();
    if (widget.initialQuery != null && widget.initialQuery!.isNotEmpty) {
      _searchCtrl.text = widget.initialQuery!;
      _runSearch(widget.initialQuery!);
    }
    if (widget.startVoiceOnOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _toggleVoiceSearch());
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _speech.stop();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _toggleVoiceSearch() async {
    if (_listening) {
      await _speech.stop();
      if (mounted) setState(() => _listening = false);
      return;
    }
    final available = await _speech.initialize(
      onStatus: (status) {
        if (!mounted) return;
        if (status == 'done' || status == 'notListening') {
          setState(() => _listening = false);
        }
      },
      onError: (err) {
        if (!mounted) return;
        setState(() {
          _listening = false;
          _voiceStatus = 'Voice error: ${err.errorMsg}';
        });
      },
    );
    if (!available) {
      if (mounted) {
        setState(() => _voiceStatus =
            'Microphone / Speech not available on this device.');
      }
      return;
    }
    if (!mounted) return;
    final ctrl = context.read<PassengerController>();
    final locale = ctrl.language.name == 'hi' ? 'hi_IN' : 'en_IN';
    setState(() {
      _listening = true;
      _voiceStatus = 'Listening... Speak location name (Hindi / English)';
    });
    await _speech.listen(
      localeId: locale,
      listenFor: const Duration(seconds: 10),
      pauseFor: const Duration(seconds: 3),
      onResult: (res) {
        if (!mounted) return;
        final spoken = res.recognizedWords.trim();
        if (spoken.isNotEmpty) {
          _searchCtrl.text = spoken;
          _searchCtrl.selection =
              TextSelection.fromPosition(TextPosition(offset: spoken.length));
          _onChanged(spoken);
        }
        if (res.finalResult) {
          setState(() => _listening = false);
        }
      },
    );
  }

  void _onChanged(String val) {
    _debounce?.cancel();
    if (val.trim().length < 2) {
      setState(() {
        _results = [];
        _loading = false;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 350), () {
      _runSearch(val);
    });
  }

  Future<void> _runSearch(String q) async {
    final clean = q.trim();
    if (clean.length < 2) {
      if (mounted) {
        setState(() {
          _results = [];
          _loading = false;
        });
      }
      return;
    }
    final ctrl = context.read<PassengerController>();
    setState(() => _loading = true);
    try {
      final found = await OsmService.searchPlaces(
        query: clean,
        near: ctrl.pickupLatLng,
        localPlaces: ctrl.localPlaces,
        googlePlacesApiKey: ctrl.googlePlacesApiKey,
        supabaseClient: ctrl.dbClient,
        mapplsEnabled: ctrl.mapplsEnabled,
      );
      if (!mounted) return;
      setState(() {
        _results = found;
      });
    } catch (_) {
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _selectLocation(String name, String area, LatLng pt) async {
    final ctrl = context.read<PassengerController>();
    if (widget.isPickup) {
      await ctrl.setPickupPlace(name, pt, area: area);
    } else {
      await ctrl.setDropPlace(name, pt, area: area);
    }
    if (mounted) Navigator.pop(context, pt);
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = context.watch<PassengerController>();
    final q = _searchCtrl.text.trim().toLowerCase();

    final matchingHistory = ctrl.recentPlaces
        .where((r) =>
            q.isEmpty ||
            r.name.toLowerCase().contains(q) ||
            r.area.toLowerCase().contains(q))
        .toList();

    final matchingFavs = ctrl.favoritePlaces
        .where((f) =>
            q.isEmpty ||
            f.name.toLowerCase().contains(q) ||
            f.area.toLowerCase().contains(q))
        .toList();

    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: isDark ? AppTheme.darkBg : Colors.white,
      appBar: AppBar(
        backgroundColor: isDark ? AppTheme.darkBg : Colors.white,
        foregroundColor: isDark ? Colors.white : AppTheme.charcoal,
        elevation: 0,
        title: Text(
          widget.isPickup ? 'Select Pickup Location' : 'Drop Location',
          style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18),
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: Column(
              children: [
                TextField(
                  controller: _searchCtrl,
                  autofocus: !widget.startVoiceOnOpen,
                  textInputAction: TextInputAction.search,
                  onChanged: _onChanged,
                  onSubmitted: _runSearch,
                  decoration: InputDecoration(
                    hintText: widget.isPickup
                        ? 'Search pickup colony, park, station...'
                        : 'Where are you going? (e.g. Awas Vikas, Bus Stand)',
                    prefixIcon: Icon(
                      Icons.circle,
                      size: 12,
                      color: widget.isPickup
                          ? AppTheme.ecoGreen
                          : AppTheme.dangerRed,
                    ),
                    suffixIcon: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'Voice Search',
                          icon: Icon(
                            _listening ? Icons.mic : Icons.mic_none,
                            color: _listening
                                ? AppTheme.dangerRed
                                : AppTheme.primaryYellowDark,
                          ),
                          onPressed: _toggleVoiceSearch,
                        ),
                        if (_searchCtrl.text.isNotEmpty)
                          IconButton(
                            icon: const Icon(Icons.close, size: 18),
                            onPressed: () {
                              _searchCtrl.clear();
                              setState(() => _results = []);
                            },
                          ),
                      ],
                    ),
                  ),
                ),
                if (_listening || _voiceStatus.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: _listening
                          ? AppTheme.primaryYellow.withAlpha(45)
                          : AppTheme.dangerRed.withAlpha(25),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: _listening
                            ? AppTheme.primaryYellowDark
                            : AppTheme.dangerRed,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          _listening ? Icons.graphic_eq : Icons.info_outline,
                          color: _listening
                              ? AppTheme.primaryYellowDark
                              : AppTheme.dangerRed,
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _voiceStatus,
                            style: const TextStyle(
                                fontSize: 12, fontWeight: FontWeight.w700),
                          ),
                        ),
                        if (_listening)
                          TextButton(
                            onPressed: _toggleVoiceSearch,
                            child: const Text('Stop'),
                          ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                Row(
                  children: [
                    if (widget.isPickup)
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            await ctrl.detectCurrentGpsPickup();
                            if (mounted) Navigator.pop(context, ctrl.pickupLatLng);
                          },
                          icon: const Icon(Icons.my_location,
                              size: 17, color: AppTheme.accentBlue),
                          label: const Text('Current GPS',
                              style: TextStyle(fontSize: 12)),
                        ),
                      ),
                    if (widget.isPickup) const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          // Return special null-pop and let Home open Map Tap mode
                          Navigator.pop(context, 'pick_on_map');
                        },
                        icon: const Icon(Icons.location_on_outlined, size: 17),
                        label: const Text('Select on Map',
                            style: TextStyle(fontSize: 12)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          if (_loading)
            const LinearProgressIndicator(color: AppTheme.primaryYellowDark),
          Expanded(
            child: ListView(
              children: [
                for (final fav in matchingFavs)
                  _PlaceRowTile(
                    icon: Icons.favorite,
                    iconColor: AppTheme.dangerRed,
                    name: fav.name,
                    subtitle: fav.area,
                    distanceKm: OsmService.haversineKm(ctrl.pickupLatLng, fav.point),
                    isFav: true,
                    onTap: () => _selectLocation(fav.name, fav.area, fav.point),
                    onToggleFav: () =>
                        ctrl.toggleFavoritePlace(fav.name, fav.area, fav.point),
                  ),
                for (final hist in matchingHistory)
                  _PlaceRowTile(
                    icon: Icons.history,
                    iconColor: AppTheme.mutedText,
                    name: hist.name,
                    subtitle: hist.area,
                    distanceKm:
                        OsmService.haversineKm(ctrl.pickupLatLng, hist.point),
                    isFav: ctrl.isFavorite(hist.name),
                    onTap: () =>
                        _selectLocation(hist.name, hist.area, hist.point),
                    onToggleFav: () => ctrl.toggleFavoritePlace(
                        hist.name, hist.area, hist.point),
                  ),
                for (final res in _results)
                  _PlaceRowTile(
                    icon: res.isLocalLandmark
                        ? Icons.star_rounded
                        : Icons.location_on,
                    iconColor: res.isLocalLandmark
                        ? AppTheme.primaryYellowDark
                        : AppTheme.charcoal,
                    name: res.name,
                    subtitle: res.displayName,
                    distanceKm: res.distanceKm ??
                        OsmService.haversineKm(ctrl.pickupLatLng, res.point),
                    isFav: ctrl.isFavorite(res.name),
                    onTap: () =>
                        _selectLocation(res.name, res.displayName, res.point),
                    onToggleFav: () => ctrl.toggleFavoritePlace(
                        res.name, res.displayName, res.point),
                  ),
                if (!_loading &&
                    _results.isEmpty &&
                    matchingHistory.isEmpty &&
                    matchingFavs.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'Type any area, station, colony or tap "Select on Map" to drop pin anywhere.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppTheme.mutedText, fontSize: 13),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PlaceRowTile extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String name;
  final String subtitle;
  final double distanceKm;
  final bool isFav;
  final VoidCallback onTap;
  final VoidCallback onToggleFav;

  const _PlaceRowTile({
    required this.icon,
    required this.iconColor,
    required this.name,
    required this.subtitle,
    required this.distanceKm,
    required this.isFav,
    required this.onTap,
    required this.onToggleFav,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        ListTile(
          onTap: onTap,
          leading: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: distanceKm > 80 ? AppTheme.dangerRed : iconColor, size: 22),
              Text(
                '$distanceKm km',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: distanceKm > 80 ? FontWeight.w900 : FontWeight.w600,
                  color: distanceKm > 80 ? AppTheme.dangerRed : AppTheme.mutedText,
                ),
              ),
            ],
          ),
          title: Row(
            children: [
              Expanded(
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                ),
              ),
              if (distanceKm > 80)
                Container(
                  margin: const EdgeInsets.only(left: 6),
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: AppTheme.dangerRed.withAlpha(25),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Text(
                    'FAR (>80 km)',
                    style: TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w900,
                      color: AppTheme.dangerRed,
                    ),
                  ),
                ),
            ],
          ),
          subtitle: Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12, color: AppTheme.mutedText),
          ),
          trailing: IconButton(
            icon: Icon(
              isFav ? Icons.favorite : Icons.favorite_border,
              color: isFav ? AppTheme.dangerRed : Colors.grey,
            ),
            onPressed: onToggleFav,
          ),
        ),
        const Divider(height: 1, indent: 68),
      ],
    );
  }
}
