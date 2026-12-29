import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart'
    show
        CameraFit,
        FlutterMap,
        LatLngBounds,
        MapOptions,
        Marker,
        MarkerLayer,
        TileLayer;
import 'package:latlong2/latlong.dart' show LatLng;

import 'data.dart';
import 'detail_screen.dart';
import 'strings.dart';
import 'theme.dart';

/// Home से खुलने वाला नक्शा: उपलब्ध कमरे उनके किराये के साथ पिन बनकर दिखते हैं।
/// पिन दबाने पर नीचे कमरे का कार्ड आता है; कार्ड दबाने पर पूरी जानकारी (Room Details) खुलती है।
/// नक्शा OpenStreetMap का (मुफ़्त, API key नहीं)।
class RoomsMapScreen extends StatefulWidget {
  const RoomsMapScreen({super.key});

  @override
  State<RoomsMapScreen> createState() => _RoomsMapScreenState();
}

class _RoomsMapScreenState extends State<RoomsMapScreen> {
  static const String _osmUrl = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';
  static const String _userAgent = 'com.roommitra.roommitra_app';

  String? _selId;

  /// नक्शे के विकल्प सिर्फ एक बार बनते हैं (पिन दबाने पर नक्शे की नज़र अपनी जगह रहे)
  MapOptions? _opts;

  @override
  void initState() {
    super.initState();
    // कमरे अभी लोड न हुए हों तो लोड करो (Home पर आम तौर पर पहले ही लोड हो चुके होते हैं)
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!listingsStore.loaded && !listingsStore.loading) listingsStore.load();
    });
  }

  /// नक्शे पर दिखने लायक कमरे: मंज़ूर, उपलब्ध, और मालिक ने जगह तय की हो
  List<Listing> _rooms() {
    return listingsStore.items
        .where((l) =>
            l.status == 'approved' &&
            l.isAvailable &&
            l.lat != null &&
            l.lng != null)
        .toList();
  }

  /// शुरुआती नज़र: चुने शहर के कमरे (न हों तो सारे कमरे, वो भी न हों तो शहर का केंद्र)
  MapOptions _options(List<Listing> rooms) {
    void tapOnMap(dynamic _, LatLng __) => setState(() => _selId = null);
    final inCity = rooms.where((l) => l.city == appState.city).toList();
    final focus = inCity.isNotEmpty ? inCity : rooms;
    if (focus.length >= 2) {
      return MapOptions(
        initialCameraFit: CameraFit.bounds(
          bounds: LatLngBounds.fromPoints(
              focus.map((l) => LatLng(l.lat!, l.lng!)).toList()),
          padding: const EdgeInsets.fromLTRB(60, 80, 60, 190),
          maxZoom: 16,
        ),
        minZoom: 5,
        maxZoom: 19,
        onTap: tapOnMap,
      );
    }
    LatLng center;
    double zoom;
    if (focus.length == 1) {
      center = LatLng(focus.first.lat!, focus.first.lng!);
      zoom = 15;
    } else {
      final c = cityMapCenters[appState.city] ?? const [30.5593, 77.2959];
      center = LatLng(c[0], c[1]);
      zoom = 12;
    }
    return MapOptions(
      initialCenter: center,
      initialZoom: zoom,
      minZoom: 5,
      maxZoom: 19,
      onTap: tapOnMap,
    );
  }

  Marker _marker(Listing l) {
    final sel = l.id == _selId;
    return Marker(
      point: LatLng(l.lat!, l.lng!),
      width: 84,
      height: 52,
      // पूरा मार्कर पॉइंट के ऊपर रहे, नीचे की नोक ठीक कमरे की जगह पर
      alignment: Alignment.topCenter,
      child: GestureDetector(
        onTap: () => setState(() => _selId = l.id),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              decoration: BoxDecoration(
                color: sel ? AppColors.primaryDark : AppColors.primary,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.white, width: 1.5),
                boxShadow: const [
                  BoxShadow(
                      color: Color(0x55000000),
                      blurRadius: 5,
                      offset: Offset(0, 2)),
                ],
              ),
              child: Text(
                '₹${inr(l.price)}',
                maxLines: 1,
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800),
              ),
            ),
            Icon(Icons.arrow_drop_down,
                size: 18,
                color: sel ? AppColors.primaryDark : AppColors.primary),
          ],
        ),
      ),
    );
  }

  void _openDetail(Listing l) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => DetailScreen(listing: l)),
    );
  }

  Widget _selectedCard(Listing l) {
    return GestureDetector(
      onTap: () => _openDetail(l),
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          boxShadow: const [
            BoxShadow(
                color: Color(0x33000000), blurRadius: 12, offset: Offset(0, 3)),
          ],
        ),
        child: Row(
          children: [
            ListingImage(
              listing: l,
              width: 104,
              height: 110,
              fit: BoxFit.cover,
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: AppColors.text),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Icon(Icons.location_on,
                            size: 15, color: AppColors.primary),
                        const SizedBox(width: 3),
                        Expanded(
                          child: Text(
                            l.area,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style:
                                TextStyle(fontSize: 13, color: AppColors.muted),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '₹${inr(l.price)} ${t('/माह', '/month')}',
                      style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: AppColors.primaryDark),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Text(
                          t('पूरी जानकारी देखें', 'View details'),
                          style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.primary),
                        ),
                        const SizedBox(width: 3),
                        Icon(Icons.arrow_forward,
                            size: 14, color: AppColors.primary),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _hintChip(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [
          BoxShadow(
              color: Color(0x33000000), blurRadius: 8, offset: Offset(0, 2)),
        ],
      ),
      child: Text(text,
          textAlign: TextAlign.center,
          style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppColors.text)),
    );
  }

  Widget _body() {
    if (!listingsStore.loaded && listingsStore.error == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (!listingsStore.loaded && listingsStore.error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.wifi_off, size: 40, color: AppColors.muted),
              const SizedBox(height: 8),
              Text(listingsStore.error!,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColors.muted)),
              TextButton(
                onPressed: listingsStore.loading ? null : listingsStore.load,
                child: Text(t('फिर कोशिश करें', 'Try again')),
              ),
            ],
          ),
        ),
      );
    }

    final rooms = _rooms();
    Listing? sel;
    for (final l in rooms) {
      if (l.id == _selId) sel = l;
    }
    return Stack(
      children: [
        Positioned.fill(
          child: FlutterMap(
            options: _opts ??= _options(rooms),
            children: [
              TileLayer(
                urlTemplate: _osmUrl,
                userAgentPackageName: _userAgent,
              ),
              MarkerLayer(markers: rooms.map(_marker).toList()),
            ],
          ),
        ),
        Positioned(
          left: 12,
          right: 12,
          top: 10,
          child: Center(
            child: _hintChip(rooms.isEmpty
                ? t('नक्शे पर अभी कोई कमरा नहीं है',
                    'No rooms on the map yet')
                : t('${rooms.length} कमरे • पिन दबाकर देखें',
                    '${rooms.length} rooms • tap a pin')),
          ),
        ),
        if (sel != null)
          Positioned(
            left: 12,
            right: 12,
            bottom: 12 + MediaQuery.of(context).padding.bottom,
            child: _selectedCard(sel),
          ),
        // नक्शे के श्रेय (OpenStreetMap की शर्त)
        Positioned(
          right: 6,
          top: 56,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
            color: Colors.white70,
            child: const Text('© OpenStreetMap',
                style: TextStyle(fontSize: 10, color: Colors.black87)),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: AppLang.notifier,
      builder: (context, lang, _) => ListenableBuilder(
        listenable: listingsStore,
        builder: (context, _) => Scaffold(
          backgroundColor: AppColors.bg,
          appBar: AppBar(
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
            title: Text(t('नक्शे पर कमरे', 'Rooms on map')),
          ),
          body: _body(),
        ),
      ),
    );
  }
}
