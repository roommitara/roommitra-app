import 'package:flutter/material.dart';
import 'package:geobase/geobase.dart' show Geographic;
import 'package:latlong2/latlong.dart' show LatLng;
import 'package:maplibre/maplibre.dart' as ml;

/// 3D (तिरछा) नक्शा: MapLibre + OpenFreeMap (मुफ़्त, API key नहीं)।
/// "Map" में इमारतें ऊँची (3D) दिखती हैं; "Satellite" में Esri की फोटो तिरछी दिखती है।
/// MapLibre का सारा कोड सिर्फ इसी फ़ाइल में है, ताकि बाकी ऐप इससे अलग रहे।

const String _libertyStyle = 'https://tiles.openfreemap.org/styles/liberty';

// Esri सैटेलाइट फोटो वाली सादी स्टाइल (टाइल का क्रम z/y/x)
const String _satelliteStyle =
    '{"version":8,"sources":{"esri":{"type":"raster","tiles":["https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}"],"tileSize":256,"maxzoom":18}},"layers":[{"id":"esri","type":"raster","source":"esri"}]}';

/// बाहर से 3D नक्शे को आगे बढ़ाने/ज़ूम करने का हैंडल (My Location, + / - बटन के लिए)
class Map3DController {
  void Function(LatLng p, double zoom)? _move;
  void Function(double delta)? _zoom;

  void moveTo(LatLng p, double zoom) => _move?.call(p, zoom);
  void zoomBy(double delta) => _zoom?.call(delta);
}

class Map3DView extends StatefulWidget {
  /// नक्शा खुलते समय की जगह और ज़ूम (बाद में बदलने पर असर नहीं, नक्शा खुद संभालता है)
  final LatLng center;
  final double zoom;
  final bool satellite;
  final Map3DController controller;

  /// नक्शा खिसकने पर बीच की जगह और ज़ूम बताता है
  final void Function(LatLng center, double zoom) onCamera;

  /// दी गई असली जगह (lat/lng) पर लाल पिन, जो नक्शा खिसकाने/घुमाने/तिरछा करने पर भी
  /// उसी जगह टिका रहता है। खाली रहे तो कोई पिन नहीं बनता (Picker अपना बीच वाला पिन खुद लगाता है)।
  final LatLng? pinAt;

  const Map3DView({
    super.key,
    required this.center,
    required this.zoom,
    required this.satellite,
    required this.controller,
    required this.onCamera,
    this.pinAt,
  });

  @override
  State<Map3DView> createState() => _Map3DViewState();
}

class _Map3DViewState extends State<Map3DView> {
  static const double _tilt = 60;
  static const double _pinSize = 56;

  ml.MapController? _ctrl;
  late LatLng _center;
  late double _zoom;
  double _pitch = _tilt;
  double _bearing = 0;
  late ml.MapOptions _options;
  int _gen = 0;

  ml.MapOptions _buildOptions() {
    return ml.MapOptions(
      style: widget.satellite
          ? ml.MapStyle.json(_satelliteStyle)
          : ml.MapStyle.url(_libertyStyle),
      initCamera: ml.CameraUpdate.position(
        center: Geographic(lon: _center.longitude, lat: _center.latitude),
        zoom: _zoom,
        pitch: _pitch,
        bearing: _bearing,
      ),
      minZoom: 4,
      maxZoom: 20,
      maxPitch: 60,
    );
  }

  @override
  void initState() {
    super.initState();
    _center = widget.center;
    _zoom = widget.zoom;
    _options = _buildOptions();
    widget.controller._move = _moveTo;
    widget.controller._zoom = _zoomBy;
  }

  @override
  void didUpdateWidget(covariant Map3DView oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Satellite <-> Map बदलने पर नक्शा उसी जगह, उसी तिरछे कोण से नई स्टाइल में दोबारा बनता है
    if (oldWidget.satellite != widget.satellite) {
      _gen++;
      _ctrl = null;
      _options = _buildOptions();
    }
  }

  @override
  void dispose() {
    widget.controller._move = null;
    widget.controller._zoom = null;
    super.dispose();
  }

  Future<void> _animate(ml.CameraUpdate update) async {
    try {
      await _ctrl?.animateCamera(update);
    } catch (_) {}
  }

  void _moveTo(LatLng p, double zoom) {
    _center = p;
    _zoom = zoom;
    _animate(ml.CameraUpdate.position(
      center: Geographic(lon: p.longitude, lat: p.latitude),
      zoom: zoom,
    ));
  }

  void _zoomBy(double delta) {
    final cur = _ctrl?.camera?.zoom ?? _zoom;
    final z = (cur + delta).clamp(4.0, 20.0).toDouble();
    _zoom = z;
    _animate(ml.CameraUpdate.position(zoom: z));
  }

  @override
  Widget build(BuildContext context) {
    return ml.MapLibreMap(
      key: ValueKey('map3d_${_gen}_${widget.satellite}'),
      options: _options,
      onMapCreated: (controller) => _ctrl = controller,
      onCameraMove: (event) {
        final c = event.camera;
        _center = LatLng(c.center.lat, c.center.lon);
        _zoom = c.zoom;
        _pitch = c.pitch;
        _bearing = c.bearing;
        widget.onCamera(_center, _zoom);
      },
      children: [
        if (widget.pinAt != null)
          ml.WidgetLayer(
            markers: [
              ml.Marker(
                point: Geographic(
                    lon: widget.pinAt!.longitude, lat: widget.pinAt!.latitude),
                // डिब्बे का बीच = असली जगह। पिन ऊपर वाले आधे हिस्से में है,
                // इसलिए उसकी नोक ठीक उसी जगह पर बैठती है।
                size: const Size(_pinSize, _pinSize * 2),
                child: const SizedBox(
                  width: _pinSize,
                  height: _pinSize * 2,
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: Icon(
                      Icons.location_on,
                      size: _pinSize,
                      color: Colors.red,
                      shadows: [
                        Shadow(
                            color: Color(0x66000000),
                            blurRadius: 8,
                            offset: Offset(0, 3)),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
      ],
    );
  }
}
