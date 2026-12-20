import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart'
    show FlutterMap, InteractionOptions, InteractiveFlag, MapController, MapOptions, TileLayer;
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart' show LatLng;

import 'data.dart';
import 'map3d_view.dart';
import 'places_service.dart';
import 'strings.dart';
import 'theme.dart';

/// मालिक ने जो जगह चुनी, उसकी जानकारी
class LocationResult {
  final double lat;
  final double lng;
  final String address;
  final String city;
  final String locality;
  const LocationResult({
    required this.lat,
    required this.lng,
    required this.address,
    required this.city,
    required this.locality,
  });
}

/// नक्शे के ठीक बीच में टिका लाल पिन (Uber/Swiggy जैसा): मालिक नक्शा खिसकाकर पिन
/// अपनी बिल्डिंग के ऊपर रखता है। नक्शा OpenStreetMap / Esri सैटेलाइट (मुफ़्त, API key नहीं)।
class LocationPickerScreen extends StatefulWidget {
  /// एडिट करते समय पुरानी लोकेशन यहाँ आती है
  final LocationResult? initial;
  const LocationPickerScreen({super.key, this.initial});

  @override
  State<LocationPickerScreen> createState() => _LocationPickerScreenState();
}

class _LocationPickerScreenState extends State<LocationPickerScreen> {
  static const String _osmUrl = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';
  static const String _satUrl =
      'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}';
  static const String _userAgent = 'com.roommitra.roommitra_app';

  // नक्शा खुलते समय सिर्फ देखने की शुरुआती जगह (चुने शहर के आसपास)।
  // यह सेव नहीं होती, मालिक को पिन खुद तय करना होगा।
  LatLng get _defaultView {
    final c = cityMapCenters[appState.city] ?? const [30.5593, 77.2959];
    return LatLng(c[0], c[1]);
  }

  MapController _mapCtrl = MapController();
  final Map3DController _ctrl3d = Map3DController();
  Timer? _searchTimer;
  Timer? _revTimer;
  final String _session =
      DateTime.now().microsecondsSinceEpoch.toRadixString(36);
  final TextEditingController _search = TextEditingController();

  /// नक्शे के बीच की जगह (पिन की जगह), नक्शा खिसकाते ही live बदलती है
  late LatLng _pin;
  late LatLng _initCenter; // सपाट (2D) नक्शे की शुरुआती जगह; 3D से लौटने पर नई तय होती है
  late double _initZoom;
  double _zoomNow = 14; // अभी का ज़ूम (2D और 3D दोनों में)
  bool _threeD = false; // 3D (तिरछा) नक्शा चालू है?
  int _gen2d = 0; // 3D से लौटने पर सपाट नक्शा नया बनाने के लिए
  late final ValueNotifier<LatLng> _live;
  bool _chosen = false; // क्या मालिक ने जगह तय की?
  bool _searching = false;
  bool _gpsBusy = false;
  bool _revBusy = false;
  bool _saving = false;
  bool _satellite = false;
  List<PlaceHit> _results = [];
  String _address = '';
  String _city = '';
  String _locality = '';

  @override
  void initState() {
    super.initState();
    final i = widget.initial;
    if (i != null) {
      _pin = LatLng(i.lat, i.lng);
      _chosen = true;
      _address = i.address;
      _city = i.city;
      _locality = i.locality;
    } else {
      _pin = _defaultView;
    }
    _initCenter = _pin;
    _initZoom = _chosen ? 17.0 : 14.0;
    _zoomNow = _initZoom;
    _live = ValueNotifier<LatLng>(_pin);
  }

  @override
  void dispose() {
    _revTimer?.cancel();
    _searchTimer?.cancel();
    _search.dispose();
    _live.dispose();
    super.dispose();
  }

  void _msg(String text) {
    if (!mounted) return;
    showMsg(context, text);
  }

  // ----------------------------- पता खोजना (Google Places) -----------------------------
  void _onSearchChanged(String v) {
    _searchTimer?.cancel();
    if (v.trim().length < 2) {
      setState(() => _results = []);
      return;
    }
    _searchTimer = Timer(const Duration(milliseconds: 450), _doSearch);
  }

  Future<void> _doSearch() async {
    final q = _search.text.trim();
    if (q.length < 2) {
      _msg(t('कम से कम 2 अक्षर लिखें', 'Type at least 2 letters'));
      return;
    }
    setState(() => _searching = true);
    final out = await PlacesService.autocomplete(q, appState.city, _session);
    if (!mounted) return;
    setState(() {
      _searching = false;
      _results = out;
    });
    if (out.isEmpty) {
      _msg(t('कोई जगह नहीं मिली। दूसरा नाम लिखकर देखें',
          'No place found. Try another name'));
    }
  }

  Future<void> _pickPlace(PlaceHit h) async {
    FocusScope.of(context).unfocus();
    setState(() {
      _results = [];
      _searching = true;
    });
    final info = await PlacesService.details(h.id, _session);
    if (!mounted) return;
    setState(() => _searching = false);
    if (info == null) {
      _msg(t('इस जगह की जानकारी नहीं मिली',
          'Could not get details of this place'));
      return;
    }
    final p = LatLng(info.lat, info.lng);
    setState(() {
      _chosen = true;
      _search.text = h.text;
      if (info.address.isNotEmpty) _address = info.address;
    });
    _moveTo(p, 17);
    _scheduleReverse();
  }

  /// नक्शे को p पर ले जाओ (पिन हमेशा नक्शे के बीच में रहता है, इसलिए पिन भी वहीं आ जाता है)
  void _moveTo(LatLng p, double zoom) {
    _pin = p;
    _live.value = p;
    _zoomNow = zoom;
    if (_threeD) {
      _ctrl3d.moveTo(p, zoom);
      return;
    }
    try {
      _mapCtrl.move(p, zoom);
    } catch (_) {}
  }

  void _zoomBy(double d) {
    if (_threeD) {
      _ctrl3d.zoomBy(d);
      return;
    }
    try {
      final cam = _mapCtrl.camera;
      final z = (cam.zoom + d).clamp(4.0, 20.0).toDouble();
      _mapCtrl.move(cam.center, z);
    } catch (_) {}
  }

  /// 2D <-> 3D। 2D में पिन सबसे सही लगता है; 3D सिर्फ आसपास देखने के लिए।
  void _toggle3D() {
    setState(() {
      if (_threeD) {
        // वापस सपाट नक्शा: अभी की जगह और ज़ूम से नया नक्शा
        _initCenter = _pin;
        _initZoom = _zoomNow;
        _mapCtrl = MapController();
        _gen2d++;
        _threeD = false;
      } else {
        _threeD = true;
      }
    });
  }

  // ----------------------------- GPS -----------------------------
  Future<void> _useGps() async {
    if (_gpsBusy) return;
    setState(() => _gpsBusy = true);
    try {
      final enabled = await Geolocator.isLocationServiceEnabled();
      if (!enabled) {
        _msg(t('फोन की लोकेशन (GPS) चालू करें',
            'Turn on your phone location (GPS)'));
        return;
      }
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied) {
        _msg(t('लोकेशन की इजाज़त नहीं मिली। आप पता खोजकर भी जगह चुन सकते हैं',
            'Location permission denied. You can also search for the address'));
        return;
      }
      if (perm == LocationPermission.deniedForever) {
        _msg(t('लोकेशन की इजाज़त बंद है। फोन की सेटिंग में ऐप को इजाज़त दें',
            'Location permission is blocked. Allow it for the app in phone settings'));
        await Geolocator.openAppSettings();
        return;
      }
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 20),
        ),
      );
      if (!mounted) return;
      setState(() {
        _chosen = true;
        _results = [];
      });
      _moveTo(LatLng(pos.latitude, pos.longitude), 17);
      _scheduleReverse();
    } on TimeoutException {
      _msg(t('GPS से जगह नहीं मिली। खुली जगह में जाकर फिर कोशिश करें',
          'Could not get a GPS fix. Go to an open area and try again'));
    } catch (_) {
      _msg(t('GPS से लोकेशन नहीं मिल सकी। पता खोजें या नक्शा खिसकाएँ',
          'Could not get location from GPS. Search the address or move the map'));
    } finally {
      if (mounted) setState(() => _gpsBusy = false);
    }
  }

  // ----------------------------- पता निकालना -----------------------------
  void _scheduleReverse() {
    _revTimer?.cancel();
    _revTimer = Timer(const Duration(milliseconds: 900), _reverse);
  }

  Future<ReverseInfo?> _fetchReverse(LatLng p) async {
    try {
      return await PlacesService.reverse(p.latitude, p.longitude)
          .timeout(const Duration(seconds: 8));
    } catch (_) {
      return null;
    }
  }

  Future<void> _reverse() async {
    if (!_chosen || !mounted) return;
    setState(() => _revBusy = true);
    final at = _pin;
    final rev = await _fetchReverse(at);
    if (!mounted) return;
    // इस बीच पिन बदल गया हो तो पुराना जवाब छोड़ दें
    if (at != _pin) {
      setState(() => _revBusy = false);
      return;
    }
    setState(() {
      _revBusy = false;
      if (rev != null) {
        _city = rev.city;
        _locality = rev.locality;
        _address = rev.address;
      }
    });
  }

  // ----------------------------- पक्का करना -----------------------------
  Future<void> _confirm() async {
    if (!_chosen) {
      _msg(t('पहले जगह चुनें: नक्शा खिसकाएँ, GPS दबाएँ या पता खोजें',
          'Choose a place first: move the map, press My Location or search an address'));
      return;
    }
    if (_threeD) {
      // 3D में इमारत की छत ज़मीन से हटकर दिखती है, इसलिए पिन कुछ मीटर हट सकता है
      _toggle3D();
      _msg(t('3D में पिन थोड़ा हट सकता है। अब सपाट (2D) नक्शे में पिन जाँचकर फिर "सेव करें" दबाएँ',
          '3D can shift the pin a little. Check the pin in the flat (2D) map, then press Save again'));
      return;
    }
    if (_saving) return;
    setState(() => _saving = true);
    _revTimer?.cancel();
    // पता न मिला हो तो एक बार कोशिश; न मिले तो भी लोकेशन सेव हो जाती है
    if (_address.trim().isEmpty || _city.isEmpty) {
      final rev = await _fetchReverse(_pin);
      if (rev != null) {
        if (_city.isEmpty) _city = rev.city;
        if (_locality.isEmpty) _locality = rev.locality;
        if (_address.trim().isEmpty) _address = rev.address;
      }
    }
    if (!mounted) return;
    setState(() => _saving = false);
    Navigator.of(context).pop(
      LocationResult(
        lat: _pin.latitude,
        lng: _pin.longitude,
        address: _address.trim(),
        city: _city,
        locality: _locality,
      ),
    );
  }

  // ----------------------------- स्क्रीन -----------------------------
  Widget _topBar() {
    final top = MediaQuery.of(context).padding.top;
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [AppColors.primaryDark, AppColors.primary],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      padding: EdgeInsets.fromLTRB(4, top + 6, 12, 10),
      child: Row(
        children: [
          IconButton(
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.arrow_back, color: Colors.white),
          ),
          Expanded(
            child: Text(
              t('प्रॉपर्टी की लोकेशन', 'Property location'),
              style: TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }

  Widget _searchBox() {
    return Material(
      elevation: 3,
      borderRadius: BorderRadius.circular(14),
      color: AppColors.surface,
      child: Row(
        children: [
          const SizedBox(width: 12),
          Icon(Icons.search, color: AppColors.primary),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _search,
              textInputAction: TextInputAction.search,
              onChanged: _onSearchChanged,
              onSubmitted: (_) => _doSearch(),
              decoration: InputDecoration(
                border: InputBorder.none,
                hintText: t('इलाका, चौक या जगह खोजें (जैसे Rani Tal)',
                    'Search area, chowk or place (e.g. Rani Tal)'),
                hintStyle: TextStyle(fontSize: 13.5, color: AppColors.muted),
              ),
            ),
          ),
          if (_searching)
            const Padding(
              padding: EdgeInsets.all(12),
              child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2)),
            )
          else
            TextButton(
              onPressed: _doSearch,
              child: Text(t('खोजें', 'Search')),
            ),
        ],
      ),
    );
  }

  Widget _resultList() {
    if (_results.isEmpty) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(top: 6),
      constraints: const BoxConstraints(maxHeight: 230),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        boxShadow: const [
          BoxShadow(color: Color(0x33000000), blurRadius: 8),
        ],
      ),
      child: ListView.separated(
        shrinkWrap: true,
        padding: EdgeInsets.zero,
        itemCount: _results.length,
        separatorBuilder: (_, __) =>
            Divider(height: 1, color: AppColors.border),
        itemBuilder: (context, i) {
          final p = _results[i];
          return ListTile(
            dense: true,
            leading: Icon(Icons.location_on, color: AppColors.primary),
            title: Text(p.text,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13)),
            onTap: () => _pickPlace(p),
          );
        },
      ),
    );
  }

  /// ऊपर दाईं तरफ: Satellite / Map बदलने वाला छोटा चिप
  Widget _layerToggle() {
    Widget seg(String label, bool on, VoidCallback onTap) {
      return GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
          decoration: BoxDecoration(
            color: on ? AppColors.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: on ? Colors.white : AppColors.primary,
            ),
          ),
        ),
      );
    }

    return Material(
      elevation: 3,
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.all(2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            seg(t('सैटेलाइट', 'Satellite'), _satellite,
                () => setState(() => _satellite = true)),
            seg(t('मैप', 'Map'), !_satellite,
                () => setState(() => _satellite = false)),
          ],
        ),
      ),
    );
  }

  Widget _hintChip() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: const Color(0xE6FFFFFF),
        borderRadius: BorderRadius.circular(12),
        boxShadow: const [
          BoxShadow(color: Color(0x33000000), blurRadius: 5),
        ],
      ),
      child: Text(
        _threeD
            ? t('3D में पिन बिल्डिंग के नीचे (ज़मीन पर) रखें। सेव से पहले 2D में जाँच होगी।',
                '3D me pin building ke neeche (zameen par) rakhein. Save se pehle 2D me check hoga.')
            : t('मैप खिसकाकर पिन अपनी बिल्डिंग के ऊपर रखें',
                'Map khiska kar pin apni building ke upar rakhein'),
        style: const TextStyle(
            fontSize: 12, height: 1.25, color: Color(0xFF222222)),
      ),
    );
  }

  Widget _mapBtn(IconData icon, VoidCallback onTap) {
    return Material(
      color: AppColors.surface,
      elevation: 3,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: SizedBox(
          width: 44,
          height: 44,
          child: Icon(icon, size: 24, color: AppColors.primary),
        ),
      ),
    );
  }

  /// 2D / 3D बदलने वाला छोटा बटन
  Widget _threeDBtn() {
    return Material(
      color: _threeD ? AppColors.primary : AppColors.surface,
      elevation: 3,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: _toggle3D,
        child: SizedBox(
          width: 44,
          height: 44,
          child: Center(
            child: Text(
              _threeD ? '2D' : '3D',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w900,
                color: _threeD ? Colors.white : AppColors.primary,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _mapArea() {
    return Stack(
      children: [
        if (_threeD)
          Positioned.fill(
            child: Map3DView(
              center: _pin,
              zoom: _zoomNow.clamp(15.0, 19.0).toDouble(),
              satellite: _satellite,
              controller: _ctrl3d,
              onCamera: (c, z) {
                // बीच की जगह = पिन की जगह (live)। जगह सच में खिसकी हो तभी "चुनी हुई" मानें।
                final moved = (c.latitude - _pin.latitude).abs() > 1e-7 ||
                    (c.longitude - _pin.longitude).abs() > 1e-7;
                _pin = c;
                _live.value = c;
                _zoomNow = z;
                if (moved && (!_chosen || _results.isNotEmpty)) {
                  setState(() {
                    _chosen = true;
                    _results = [];
                  });
                }
                if (_chosen && moved) _scheduleReverse();
              },
            ),
          )
        else
        FlutterMap(
          key: ValueKey('map2d_$_gen2d'),
          mapController: _mapCtrl,
          options: MapOptions(
            initialCenter: _initCenter,
            initialZoom: _initZoom,
            minZoom: 4,
            maxZoom: 20,
            // घुमाना बंद: नक्शा हमेशा उत्तर की तरफ रहे
            interactionOptions: InteractionOptions(
              flags: InteractiveFlag.drag |
                  InteractiveFlag.flingAnimation |
                  InteractiveFlag.pinchMove |
                  InteractiveFlag.pinchZoom |
                  InteractiveFlag.doubleTapZoom,
            ),
            onPositionChanged: (camera, hasGesture) {
              // बीच की जगह = पिन की जगह (live)
              _pin = camera.center;
              _live.value = camera.center;
              _zoomNow = camera.zoom;
              if (hasGesture && (!_chosen || _results.isNotEmpty)) {
                setState(() {
                  _chosen = true;
                  _results = [];
                });
              }
              if (_chosen) _scheduleReverse();
            },
          ),
          children: [
            if (_satellite)
              TileLayer(
                key: const ValueKey('tiles_satellite'),
                urlTemplate: _satUrl,
                userAgentPackageName: _userAgent,
                maxNativeZoom: 18,
              )
            else
              TileLayer(
                key: const ValueKey('tiles_osm'),
                urlTemplate: _osmUrl,
                userAgentPackageName: _userAgent,
              ),
          ],
        ),
        // बीच में टिका हुआ लाल पिन। नीचे की नोक नक्शे के ठीक बीच पर रहती है।
        IgnorePointer(
          child: Center(
            child: Stack(
              alignment: Alignment.center,
              clipBehavior: Clip.none,
              children: [
                // ज़मीन पर पड़ने वाली छोटी परछाईं
                Container(
                  width: 14,
                  height: 6,
                  decoration: BoxDecoration(
                    color: const Color(0x55000000),
                    borderRadius: BorderRadius.circular(7),
                  ),
                ),
                Transform.translate(
                  offset: const Offset(0, -26),
                  child: Icon(
                    Icons.location_on,
                    size: 58,
                    color: Colors.red,
                    shadows: const [
                      Shadow(
                          color: Color(0x66000000),
                          blurRadius: 8,
                          offset: Offset(0, 3)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        // नक्शे के श्रेय (OpenStreetMap / Esri की शर्त)
        Positioned(
          left: 6,
          bottom: 4,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
            color: const Color(0xB3FFFFFF),
            child: Text(
              _satellite
                  ? 'Tiles © Esri — Maxar, Earthstar Geographics'
                  : (_threeD
                      ? 'OpenFreeMap © OpenMapTiles Data from OpenStreetMap'
                      : '© OpenStreetMap contributors'),
              style: const TextStyle(fontSize: 9.5, color: Color(0xFF333333)),
            ),
          ),
        ),
        // ऊपर: खोज, फिर हिंट + Satellite/Map चिप (खोज के नतीजे आएँ तो नतीजे दिखें)
        Positioned(
          left: 12,
          right: 12,
          top: 12,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _searchBox(),
              if (_results.isNotEmpty)
                _resultList()
              else
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: _hintChip()),
                      const SizedBox(width: 8),
                      _layerToggle(),
                    ],
                  ),
                ),
            ],
          ),
        ),
        // नीचे दाईं तरफ: ज़ूम और My Location
        Positioned(
          right: 12,
          bottom: 28,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _threeDBtn(),
              const SizedBox(height: 8),
              _mapBtn(Icons.add, () => _zoomBy(1)),
              const SizedBox(height: 8),
              _mapBtn(Icons.remove, () => _zoomBy(-1)),
              const SizedBox(height: 12),
              FloatingActionButton(
                heroTag: 'picker_my_location',
                tooltip: t('मेरी लोकेशन', 'My Location'),
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                onPressed: _gpsBusy ? null : _useGps,
                child: _gpsBusy
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                            strokeWidth: 2.5, color: Colors.white))
                    : const Icon(Icons.my_location),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _bottomPanel() {
    return Container(
      padding: EdgeInsets.fromLTRB(
          14, 12, 14, 12 + MediaQuery.of(context).padding.bottom),
      decoration: BoxDecoration(
        color: AppColors.surface,
        boxShadow: [
          BoxShadow(
              color: Color(0x22000000), blurRadius: 10, offset: Offset(0, -2)),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.pin_drop, size: 18, color: AppColors.primary),
              const SizedBox(width: 6),
              Expanded(
                child: ValueListenableBuilder<LatLng>(
                  valueListenable: _live,
                  builder: (context, p, _) => Text(
                    '${t('पिन', 'Pin')}: ${p.latitude.toStringAsFixed(6)}, ${p.longitude.toStringAsFixed(6)}',
                    style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.text),
                  ),
                ),
              ),
              if (_revBusy)
                const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2)),
            ],
          ),
          if (_chosen && _address.trim().isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              _address.trim(),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12.5, height: 1.3, color: AppColors.muted),
            ),
          ],
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton.icon(
              onPressed: _saving ? null : _confirm,
              icon: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.check_circle, size: 20),
              label: Text(
                  t('बिल्डिंग की लोकेशन सेव करें',
                      'Building ki Location Save Karein'),
                  style: const TextStyle(
                      fontSize: 15.5, fontWeight: FontWeight.w800)),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                disabledBackgroundColor: AppColors.primary,
                disabledForegroundColor: Colors.white70,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light
          .copyWith(statusBarColor: Colors.transparent),
      child: Scaffold(
        backgroundColor: AppColors.bg,
        body: Column(
          children: [
            _topBar(),
            Expanded(child: _mapArea()),
            _bottomPanel(),
          ],
        ),
      ),
    );
  }
}
