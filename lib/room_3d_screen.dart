import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart' show LatLng;

import 'map3d_view.dart';
import 'strings.dart';
import 'theme.dart';

/// Room Details से खुलने वाला पूरा-स्क्रीन 3D नक्शा (सिर्फ देखने के लिए)।
/// किरायेदार इमारतों के बीच घूमकर कमरे की बिल्डिंग तक का रास्ता देख सकता है।
/// MapLibre का कोड map3d_view.dart में ही है; यहाँ सिर्फ स्क्रीन बनी है।
class Room3DScreen extends StatefulWidget {
  final String title;
  final String area;
  final LatLng point;
  final VoidCallback onNavigate;

  const Room3DScreen({
    super.key,
    required this.title,
    required this.area,
    required this.point,
    required this.onNavigate,
  });

  @override
  State<Room3DScreen> createState() => _Room3DScreenState();
}

class _Room3DScreenState extends State<Room3DScreen> {
  static const double _startZoom = 17.5;

  final Map3DController _ctrl = Map3DController();
  bool _satellite = false;

  Widget _roundBtn(IconData icon, VoidCallback onTap) {
    return Material(
      color: AppColors.surface,
      elevation: 3,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 44,
          height: 44,
          child: Icon(icon, color: AppColors.primary),
        ),
      ),
    );
  }

  Widget _modeChips() {
    return Material(
      color: AppColors.surface,
      elevation: 3,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ChoiceChip(
              label: Text(t('नक्शा', 'Map')),
              selected: !_satellite,
              onSelected: (_) => setState(() => _satellite = false),
            ),
            const SizedBox(width: 6),
            ChoiceChip(
              label: Text(t('सैटेलाइट', 'Satellite')),
              selected: _satellite,
              onSelected: (_) => setState(() => _satellite = true),
            ),
          ],
        ),
      ),
    );
  }

  /// बीच में टिका लाल पिन: नोक नक्शे के ठीक बीच (कमरे की जगह) पर रहती है
  Widget _pin() {
    return IgnorePointer(
      child: Center(
        child: Transform.translate(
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
      ),
    );
  }

  Widget _bottomCard() {
    return Container(
      padding: EdgeInsets.fromLTRB(
          14, 12, 14, 12 + MediaQuery.of(context).padding.bottom),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
        boxShadow: const [
          BoxShadow(color: Color(0x33000000), blurRadius: 10),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: AppColors.text),
          ),
          if (widget.area.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(widget.area,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 13, color: AppColors.muted)),
          ],
          const SizedBox(height: 6),
          Text(
            t('दो उंगलियों से नक्शा घुमाएँ या तिरछा करें। छोटे इलाकों में सारी इमारतें 3D में नहीं दिखतीं।',
                'Use two fingers to rotate or tilt the map. In small areas not every building shows in 3D.'),
            style: TextStyle(fontSize: 12, height: 1.4, color: AppColors.muted),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton.icon(
              onPressed: widget.onNavigate,
              icon: const Icon(Icons.directions, size: 20),
              label:
                  Text(t('रास्ता देखें (Navigate)', 'Rasta Dekhein (Navigate)')),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                textStyle:
                    const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        title: Text(t('3D व्यू', '3D View')),
      ),
      body: Column(
        children: [
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                  child: Map3DView(
                    center: widget.point,
                    zoom: _startZoom,
                    satellite: _satellite,
                    controller: _ctrl,
                    onCamera: (c, z) {},
                  ),
                ),
                _pin(),
                Positioned(left: 10, top: 10, child: _modeChips()),
                Positioned(
                  right: 10,
                  top: 10,
                  child: Column(
                    children: [
                      _roundBtn(Icons.add, () => _ctrl.zoomBy(1)),
                      const SizedBox(height: 8),
                      _roundBtn(Icons.remove, () => _ctrl.zoomBy(-1)),
                      const SizedBox(height: 8),
                      _roundBtn(Icons.my_location,
                          () => _ctrl.moveTo(widget.point, _startZoom)),
                    ],
                  ),
                ),
                // नक्शे के श्रेय (OpenStreetMap / OpenFreeMap / Esri की शर्त)
                Positioned(
                  left: 6,
                  bottom: 4,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                    color: Colors.white70,
                    child: Text(
                      _satellite
                          ? 'Imagery © Esri'
                          : '© OpenStreetMap contributors, OpenFreeMap',
                      style: const TextStyle(
                          fontSize: 10, color: Colors.black87),
                    ),
                  ),
                ),
              ],
            ),
          ),
          _bottomCard(),
        ],
      ),
    );
  }
}
