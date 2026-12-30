import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import 'area_picker.dart';
import 'data.dart';
import 'home_screen.dart' show RoomMitraLogo;
import 'listing_service.dart';
import 'listing_success_screen.dart';
import 'location_picker_screen.dart';
import 'places_service.dart';
import 'strings.dart';
import 'theme.dart';

// फॉर्म के हिस्से (फोटो, किराया, लोकेशन, वैकल्पिक जानकारी) add_listing_steps.dart में हैं
// (यह उसी फ़ाइल का हिस्सा है)
part 'add_listing_steps.dart';

/// "फॉर्म नहीं भरना? WhatsApp पर भेजें" दबाने पर यही चैट खुलती है
const String _kWhatsappHelpUrl =
    'https://wa.me/917559772533?text=Namaste,%20mujhe%20Room%20Mitra%20par%20apna%20room%20list%20karwana%20hai.';

/// GPS की जगह से सबसे पास का शहर (60 km के अंदर और ऐप की शहर-सूची में हो तभी)
String? _nearestCityKey(double lat, double lng) {
  String? best;
  var bestKm = 1e9;
  for (final e in cityMapCenters.entries) {
    final c = e.value;
    final dLat = (c[0] - lat) * 111.0;
    final dLng = (c[1] - lng) * 111.0 * math.cos(lat * math.pi / 180);
    final km = math.sqrt(dLat * dLat + dLng * dLng);
    if (km < bestKm) {
      bestKm = km;
      best = e.key;
    }
  }
  if (best != null && bestKm <= 60 && allCities.contains(best)) return best;
  return null;
}

class AddListingScreen extends StatefulWidget {
  final VoidCallback onDone;
  const AddListingScreen({super.key, required this.onDone});

  @override
  State<AddListingScreen> createState() => _AddListingScreenState();
}

class _AddListingScreenState extends State<AddListingScreen> {
  // steps फ़ाइल (extension) में static नहीं दिखते, इसलिए ये getter हैं
  int get _minPhotos => 1;
  int get _maxPhotos => 12;

  List<String> get _photoLabels => [
        t('कमरे की मुख्य फोटो', 'Main room photo'),
        t('दूसरी एंगल', 'Second angle'),
        t('किचन', 'Kitchen'),
        t('बाथरूम', 'Bathroom'),
        t('बालकनी / खिड़की', 'Balcony / window'),
        t('दरवाज़ा', 'Door'),
        t('बाहर से बिल्डिंग', 'Building outside'),
        t('आसपास का रास्ता', 'Road nearby'),
      ];

  final ScrollController _scroll = ScrollController();
  final ImagePicker _picker = ImagePicker();
  final ExpansionTileController _optCtrl = ExpansionTileController();

  /// कमरे का प्रकार; खाली = अभी चुना नहीं (चुनना ज़रूरी है, ताकि Search/Filter सही चले)
  String _category = '';
  String _gender = 'male';
  String _city = 'Nahan';
  int _rooms = 1;
  bool _submitting = false;
  bool _locBusy = false;

  /// "Room Post Karein" दबाने के बाद ही लाल गड़बड़ी-संदेश दिखाओ
  bool _showErrors = false;
  LocationResult? _loc; // GPS या मैप से सेट की गई जगह

  final _title = TextEditingController();
  final _area = TextEditingController();
  final _desc = TextEditingController();
  final _rent = TextEditingController();
  final _deposit = TextEditingController();
  final _sqft = TextEditingController();
  final _floor = TextEditingController();
  final _address = TextEditingController();
  final _landmark = TextEditingController();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _whatsapp = TextEditingController();

  final List<XFile> _photos = [];
  final Set<String> _amen = <String>{};

  List<TextEditingController> get _controllers => [
        _title,
        _area,
        _desc,
        _rent,
        _deposit,
        _sqft,
        _floor,
        _address,
        _landmark,
        _name,
        _phone,
        _whatsapp,
      ];

  // steps फ़ाइल (extension) से setState चलाने के लिए
  void _set(VoidCallback f) => setState(f);

  void _msg(String text) {
    if (mounted) showMsg(context, text);
  }

  @override
  void dispose() {
    _scroll.dispose();
    for (final c in _controllers) {
      c.dispose();
    }
    super.dispose();
  }

  // ------------------------------------------------------------ जाँच

  /// मालिक का मोबाइल नंबर: ठीक 10 अंक, और 6-9 से शुरू (भारतीय मोबाइल)
  bool get _phoneOk => RegExp(r'^[6-9][0-9]{9}$').hasMatch(_phone.text.trim());

  /// ज़रूरी चीज़ें: कमरे का प्रकार, फोटो, किराया, लोकेशन और मालिक का मोबाइल नंबर।
  /// बाकी सब वैकल्पिक है। (WhatsApp भरा है तो 10 अंक, वरना सर्वर सेव नहीं करता)
  String? _validate() {
    if (_category.isEmpty) {
      return t('कमरे का प्रकार चुनें (सिंगल, डबल, दुकान आदि)',
          'Choose the room type (single, double, shop, etc.)');
    }
    if (_photos.length < _minPhotos) {
      return t('कम से कम $_minPhotos फोटो जोड़ें',
          'Add at least $_minPhotos photo');
    }
    final rent = int.tryParse(_rent.text.trim()) ?? 0;
    if (rent <= 0) {
      return t('किराया लिखें (0 से ज़्यादा)', 'Enter the rent (more than 0)');
    }
    if (_loc == null) {
      return t('पहले अपनी बिल्डिंग की लोकेशन सेट करें',
          'Please set your building location first');
    }
    if (!_phoneOk) {
      return t('अपना 10 अंकों का मोबाइल नंबर लिखें',
          'Enter your 10-digit mobile number');
    }
    final w = _whatsapp.text.trim();
    if (w.isNotEmpty && w.length != 10) {
      try {
        _optCtrl.expand();
      } catch (_) {}
      return t('WhatsApp नंबर 10 अंकों का लिखें, या खाली छोड़ दें',
          'Enter a 10-digit WhatsApp number, or leave it empty');
    }
    return null;
  }

  void _back() {
    if (_submitting) return;
    widget.onDone();
  }

  String _errorText(Object e) {
    final code = e is ListingError ? e.code : 'save';
    switch (code) {
      case 'login':
        return t('पहले लॉगिन करें, फिर लिस्टिंग डालें',
            'Please log in first, then add your listing');
      case 'upload':
        return t('फोटो अपलोड नहीं हो सकीं। इंटरनेट जाँचकर दोबारा कोशिश करें',
            'Photos could not be uploaded. Check your internet and try again');
      case 'limit':
        return t('आप अधिकतम 10 लिस्टिंग रख सकते हैं',
            'You can keep a maximum of 10 listings');
      case 'photos_min':
        return t('अभी सर्वर पर कम से कम 3 फोटो चाहिए। 3 फोटो जोड़कर फिर कोशिश करें',
            'The server currently needs at least 3 photos. Add 3 photos and try again');
      default:
        return t('लिस्टिंग सेव नहीं हो सकी, दोबारा कोशिश करें',
            'Could not save the listing, please try again');
    }
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final err = _validate();
    if (err != null) {
      setState(() => _showErrors = true);
      showMsg(context, err);
      // कमरे का प्रकार सबसे ऊपर है: न चुना हो तो वहीं ले चलो
      if (_category.isEmpty && _scroll.hasClients) {
        _scroll.animateTo(0,
            duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      }
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _submitting = true);
    try {
      final needsGender = _category == 'sharing' || _category == 'girls_boys';
      final loc = _loc!;

      // खाली छोड़े गए वैकल्पिक फ़ील्ड के लिए अपने आप की वैल्यू
      final area = _area.text.trim();
      final where = area.isNotEmpty ? area : _city;
      final typedTitle = _title.text.trim();
      final title = typedTitle.length >= 3 ? typedTitle : 'Room for Rent in $where';
      var locality = area.isNotEmpty
          ? area
          : (loc.locality.isNotEmpty ? loc.locality : _city);
      if (locality.length > 80) locality = locality.substring(0, 80);

      var address = _address.text.trim();
      if (address.isEmpty) address = loc.address.trim();
      final landmark = _landmark.text.trim();
      if (landmark.isNotEmpty) {
        address = address.isEmpty
            ? 'Landmark: $landmark'
            : '$address\nLandmark: $landmark';
      }
      if (address.length > 290) address = address.substring(0, 290);

      await ListingService.submit(
        category: _category,
        roomType: roomTypeFor(_category, _rooms),
        title: title,
        description: _desc.text.trim(),
        city: _city,
        locality: locality,
        rooms: _rooms,
        monthlyRent: int.tryParse(_rent.text.trim()) ?? 0,
        securityDeposit: int.tryParse(_deposit.text.trim()) ?? 0,
        sqft: int.tryParse(_sqft.text.trim()),
        floorLabel: _floor.text.trim(),
        amenities: _amen.toList(),
        suitableFor: needsGender ? <String>[_gender] : <String>[],
        girlsOnly: _category == 'girls_boys' && _gender == 'female',
        commercial: _category == 'shop',
        fullAddress: address,
        lat: loc.lat,
        lng: loc.lng,
        ownerName: _name.text.trim(),
        phone: _phone.text.trim(),
        whatsapp: _whatsapp.text.trim(),
        photos: List<XFile>.from(_photos),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      showMsg(context, _errorText(e));
      return;
    }

    if (!mounted) return;
    setState(() => _submitting = false);
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => const ListingSuccessScreen()),
    );
    if (!mounted) return;
    _resetForm();
    widget.onDone();
  }

  void _resetForm() {
    for (final c in _controllers) {
      if (identical(c, _phone)) continue; // मोबाइल नंबर अगली लिस्टिंग के लिए रखें
      c.clear();
    }
    setState(() {
      _photos.clear();
      _amen.clear();
      _category = '';
      _gender = 'male';
      _city = 'Nahan';
      _rooms = 1;
      _loc = null;
      _showErrors = false;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  // ------------------------------------------------------------ फोटो चुनना

  Future<void> _pick(ImageSource src) async {
    if (_photos.length >= _maxPhotos) {
      showMsg(
          context,
          t('अधिकतम $_maxPhotos फोटो ही जोड़ सकते हैं',
              'You can add a maximum of $_maxPhotos photos'));
      return;
    }
    try {
      List<XFile> picked;
      if (src == ImageSource.gallery) {
        picked = await _picker.pickMultiImage(
            maxWidth: 1280, maxHeight: 1280, imageQuality: 80);
      } else {
        final x = await _picker.pickImage(
            source: src, maxWidth: 1280, maxHeight: 1280, imageQuality: 80);
        picked = x == null ? <XFile>[] : <XFile>[x];
      }
      var skipped = 0;
      for (final f in picked) {
        if (_photos.length >= _maxPhotos) {
          skipped++;
          continue;
        }
        final size = await f.length();
        if (size > 5 * 1024 * 1024) {
          skipped++;
          continue;
        }
        _photos.add(f);
      }
      if (!mounted) return;
      setState(() {});
      if (skipped > 0) {
        showMsg(
            context,
            t('$skipped फोटो छोड़ी गईं (5MB से बड़ी या सीमा पूरी)',
                '$skipped photos were skipped (larger than 5MB or limit reached)'));
      }
    } catch (e) {
      if (!mounted) return;
      showMsg(
          context,
          t('फोटो नहीं चुन सके, दोबारा कोशिश करें',
              'Could not pick photos, please try again'));
    }
  }

  // ------------------------------------------------------------ लोकेशन

  /// जगह मिलने पर खाली फ़ील्ड (पता, इलाका, शहर) अपने आप भर दो; मालिक बाद में बदल सकता है
  void _applyLocation(LocationResult r) {
    _loc = r;
    final oldCity = _city;
    if (allCities.contains(r.city)) {
      _city = r.city;
    } else {
      final near = _nearestCityKey(r.lat, r.lng);
      if (near != null) _city = near;
    }
    if (_city != oldCity) _area.clear();
    if (_address.text.trim().isEmpty && r.address.isNotEmpty) {
      _address.text = r.address;
    }
    if (_area.text.trim().isEmpty && r.locality.isNotEmpty) {
      _area.text = r.locality;
    }
  }

  /// एक टच में GPS से बिल्डिंग की जगह (latitude/longitude) लेना
  Future<void> _useGps() async {
    if (_locBusy || _submitting) return;
    setState(() => _locBusy = true);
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
      if (perm == LocationPermission.deniedForever) {
        _msg(t('लोकेशन की इजाज़त बंद है। फोन की सेटिंग में ऐप को इजाज़त दें',
            'Location permission is blocked. Allow it for the app in phone settings'));
        await Geolocator.openAppSettings();
        return;
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.unableToDetermine) {
        _msg(t('लोकेशन की इजाज़त नहीं मिली। आप "मैप पर एडजस्ट करें" से भी जगह चुन सकते हैं',
            'Location permission denied. You can also choose the spot with "Map pe adjust karein"'));
        return;
      }
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 20),
        ),
      );

      // पता/इलाका पाने की कोशिश (न मिले तो भी जगह सेव हो जाती है)
      var address = '';
      var city = '';
      var locality = '';
      try {
        final info = await PlacesService.reverse(pos.latitude, pos.longitude)
            .timeout(const Duration(seconds: 8));
        if (info != null) {
          address = info.address;
          city = info.city;
          locality = info.locality;
        }
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _applyLocation(LocationResult(
          lat: pos.latitude,
          lng: pos.longitude,
          address: address,
          city: city,
          locality: locality,
        ));
      });
    } on TimeoutException {
      _msg(t('GPS से जगह नहीं मिली। खुली जगह में जाकर फिर कोशिश करें',
          'Could not get a GPS fix. Go to an open area and try again'));
    } catch (_) {
      _msg(t('GPS से लोकेशन नहीं मिल सकी। "मैप पर एडजस्ट करें" से जगह चुनें',
          'Could not get location from GPS. Choose the spot with "Map pe adjust karein"'));
    } finally {
      if (mounted) setState(() => _locBusy = false);
    }
  }

  /// "Map pe adjust karein": पहले से बना मैप-पिन स्क्रीन
  Future<void> _pickLocation() async {
    final r = await Navigator.of(context).push<LocationResult>(
      MaterialPageRoute<LocationResult>(
        builder: (_) => LocationPickerScreen(initial: _loc),
      ),
    );
    if (r == null || !mounted) return;
    setState(() => _applyLocation(r));
  }

  Future<void> _openWhatsapp() async {
    try {
      final ok = await launchUrl(Uri.parse(_kWhatsappHelpUrl),
          mode: LaunchMode.externalApplication);
      if (!ok) {
        _msg(t('WhatsApp नहीं खुल सका', 'Could not open WhatsApp'));
      }
    } catch (_) {
      _msg(t('WhatsApp नहीं खुल सका', 'Could not open WhatsApp'));
    }
  }

  // ------------------------------------------------------------ छोटे विजेट

  Widget _topBar() {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [AppColors.primaryDark, AppColors.primary],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      padding:
          EdgeInsets.fromLTRB(4, MediaQuery.of(context).padding.top + 6, 12, 10),
      child: Row(
        children: [
          IconButton(
            onPressed: _back,
            icon: const Icon(Icons.arrow_back, color: Colors.white),
          ),
          const Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: RoomMitraLogo(),
              ),
            ),
          ),
          const Icon(Icons.help_outline, color: Colors.white),
        ],
      ),
    );
  }

  Widget _headerCard(IconData icon, String title, String sub) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.tint,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: AppColors.primary,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: Colors.white, size: 26),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: AppColors.text)),
                const SizedBox(height: 2),
                Text(sub,
                    style: TextStyle(
                        fontSize: 12.5, height: 1.3, color: AppColors.text)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _card(Widget child, {bool error = false}) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: error ? AppColors.danger : AppColors.border,
          width: error ? 1.5 : 1,
        ),
      ),
      child: child,
    );
  }

  Widget _errText(String text) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Text(
        text,
        style: TextStyle(
            fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColors.danger),
      ),
    );
  }

  Widget _label(String text, {bool required = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6, top: 4),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: text,
              style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AppColors.text),
            ),
            if (required)
              TextSpan(
                text: ' *',
                style: TextStyle(color: AppColors.danger, fontSize: 14),
              ),
          ],
        ),
      ),
    );
  }

  InputDecoration _deco(String hint, {IconData? icon, String? error}) {
    OutlineInputBorder b(Color c) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: c),
        );
    return InputDecoration(
      hintText: hint,
      errorText: error,
      hintStyle: TextStyle(fontSize: 14, color: AppColors.muted),
      prefixIcon:
          icon == null ? null : Icon(icon, color: AppColors.primary, size: 22),
      filled: true,
      fillColor: AppColors.surface,
      isDense: true,
      contentPadding:
          const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      enabledBorder: b(AppColors.border),
      focusedBorder: b(AppColors.primary),
      errorBorder: b(AppColors.danger),
      focusedErrorBorder: b(AppColors.danger),
      border: b(AppColors.border),
    );
  }

  Widget _field(
    String label,
    TextEditingController c, {
    String hint = '',
    bool required = false,
    IconData? icon,
    TextInputType? keyboard,
    int? maxLength,
    int maxLines = 1,
    bool digitsOnly = false,
    String? error,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _label(label, required: required),
        TextField(
          controller: c,
          keyboardType: keyboard,
          maxLength: maxLength,
          maxLines: maxLines,
          inputFormatters:
              digitsOnly ? [FilteringTextInputFormatter.digitsOnly] : null,
          onChanged: (_) => setState(() {}),
          style: TextStyle(fontSize: 15, color: AppColors.text),
          decoration: _deco(hint, icon: icon, error: error),
        ),
        const SizedBox(height: 10),
      ],
    );
  }

  Widget _dropdown<T>(
    String label,
    T value,
    List<DropdownMenuItem<T>> items,
    ValueChanged<T?> onChanged, {
    bool required = false,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _label(label, required: required),
        Container(
          height: 50,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.border),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<T>(
              value: value,
              isExpanded: true,
              icon: Icon(Icons.keyboard_arrow_down,
                  color: AppColors.text),
              items: items,
              onChanged: onChanged,
            ),
          ),
        ),
        const SizedBox(height: 10),
      ],
    );
  }

  // ------------------------------------------------------------ नीचे का बटन

  Widget _bottomBar() {
    return Container(
      padding: EdgeInsets.fromLTRB(
          16, 10, 16, 10 + MediaQuery.of(context).padding.bottom),
      decoration: BoxDecoration(
        color: AppColors.surface,
        boxShadow: [
          BoxShadow(
              color: Color(0x14000000), blurRadius: 10, offset: Offset(0, -2)),
        ],
      ),
      child: SizedBox(
        width: double.infinity,
        height: 54,
        child: ElevatedButton.icon(
          onPressed: _submitting ? null : _submit,
          icon: _submitting
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                      strokeWidth: 2.5, color: Colors.white),
                )
              : const Icon(Icons.send, size: 20),
          label: Text(_submitting
              ? t('पोस्ट हो रहा है...', 'Posting...')
              : t('रूम पोस्ट करें', 'Room Post Karein')),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
            disabledBackgroundColor: AppColors.primary,
            disabledForegroundColor: Colors.white70,
            textStyle:
                const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14)),
          ),
        ),
      ),
    );
  }

  /// फोटो अपलोड + सेव के दौरान पूरी स्क्रीन पर लोडिंग (बीच में दोबारा दबाना बंद)
  Widget _submitOverlay() {
    return Positioned.fill(
      child: AbsorbPointer(
        child: Container(
          color: const Color(0x80000000),
          alignment: Alignment.center,
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 40),
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const CircularProgressIndicator(),
                const SizedBox(height: 14),
                Text(
                  t('फोटो अपलोड हो रही हैं और रूम सेव हो रहा है...\nकृपया थोड़ा रुकें',
                      'Uploading photos and saving your room...\nPlease wait a moment'),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 14,
                      height: 1.4,
                      fontWeight: FontWeight.w600,
                      color: AppColors.text),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: AppLang.notifier,
      builder: (context, lang, _) {
        return Scaffold(
          backgroundColor: AppColors.bg,
          body: Stack(
            children: [
              Column(
                children: [
                  _topBar(),
                  Expanded(
                    child: SingleChildScrollView(
                      controller: _scroll,
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                      child: _body(),
                    ),
                  ),
                  _bottomBar(),
                ],
              ),
              if (_submitting) _submitOverlay(),
            ],
          ),
        );
      },
    );
  }
}
