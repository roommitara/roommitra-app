import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import 'data.dart';
import 'places_service.dart';

enum NearbyStatus {
  idle,
  loading,
  ready,
  denied,
  deniedForever,
  serviceOff,
  error,
}

/// फोन की मौजूदा जगह और "नज़दीकी कमरे" के लिए दूरी निकालना।
/// ऐप खुलते ही refresh() चलता है और इजाज़त माँगता है।
class NearbyService extends ChangeNotifier {
  NearbyService._();
  static final NearbyService instance = NearbyService._();

  NearbyStatus status = NearbyStatus.idle;
  double? lat;
  double? lng;

  bool get hasPosition => lat != null && lng != null;

  /// "आप यहाँ हैं": आपकी जगह का इलाका और शहर, Google (हमारे सर्वर के ज़रिए) से पता किया हुआ।
  /// खाली हो तो अभी पता नहीं चला (या Google से जवाब नहीं आया)।
  String areaLocality = '';
  String areaCity = '';
  double? _areaLat;
  double? _areaLng;
  bool _areaBusy = false;

  void _set(NearbyStatus s) {
    status = s;
    notifyListeners();
  }

  /// मौजूदा जगह का इलाका Google से पूछो। एक ही जगह (300 m के अंदर) के लिए दोबारा नहीं पूछता,
  /// ताकि हर बार रिफ्रेश पर फालतू Google कॉल न जाए। जवाब न आए तो अगली बार फिर कोशिश होगी।
  Future<void> _updateArea() async {
    final la = lat, ln = lng;
    if (la == null || ln == null || _areaBusy) return;
    final pla = _areaLat, pln = _areaLng;
    if (pla != null && pln != null &&
        Geolocator.distanceBetween(pla, pln, la, ln) < 300) {
      return;
    }
    _areaBusy = true;
    try {
      final r = await PlacesService.reverse(la, ln);
      if (r != null) {
        areaLocality = r.locality.trim();
        areaCity = r.city.trim();
        _areaLat = la;
        _areaLng = ln;
        notifyListeners();
      }
    } catch (_) {
      // इलाके का नाम सिर्फ एक सुविधा है; न मिले तो कुछ नहीं बिगड़ता
    } finally {
      _areaBusy = false;
    }
  }

  /// ask = true हो तो इजाज़त का डिब्बा दिखाओ
  Future<void> refresh({bool ask = true}) async {
    if (status == NearbyStatus.loading) return;
    _set(NearbyStatus.loading);
    try {
      final enabled = await Geolocator.isLocationServiceEnabled();
      if (!enabled) {
        _set(NearbyStatus.serviceOff);
        return;
      }
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied && ask) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.deniedForever) {
        _set(NearbyStatus.deniedForever);
        return;
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.unableToDetermine) {
        _set(NearbyStatus.denied);
        return;
      }

      // पहले पुरानी जानी-पहचानी जगह (तेज़), फिर ताज़ा जगह
      try {
        final last = await Geolocator.getLastKnownPosition();
        if (last != null) {
          lat = last.latitude;
          lng = last.longitude;
          appState.autoCityFrom(last.latitude, last.longitude);
          _set(NearbyStatus.ready);
        }
      } catch (_) {}

      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 15),
        ),
      );
      lat = pos.latitude;
      lng = pos.longitude;
      appState.autoCityFrom(pos.latitude, pos.longitude);
      _set(NearbyStatus.ready);
      unawaited(_updateArea());
    } on TimeoutException {
      _set(hasPosition ? NearbyStatus.ready : NearbyStatus.error);
      if (hasPosition) unawaited(_updateArea());
    } catch (_) {
      _set(hasPosition ? NearbyStatus.ready : NearbyStatus.error);
      if (hasPosition) unawaited(_updateArea());
    }
  }

  /// मेरी जगह से कमरे तक की दूरी (km). जगह पता न हो तो null.
  double? distanceKm(double? roomLat, double? roomLng) {
    if (!hasPosition || roomLat == null || roomLng == null) return null;
    final m = Geolocator.distanceBetween(lat!, lng!, roomLat, roomLng);
    return m / 1000.0;
  }

  /// "850 m" या "2.4 km"
  static String formatKm(double km) {
    if (km < 1) {
      final m = (km * 1000 / 10).round() * 10;
      return '${m < 10 ? 10 : m} m';
    }
    return '${km.toStringAsFixed(km < 10 ? 1 : 0)} km';
  }
}
