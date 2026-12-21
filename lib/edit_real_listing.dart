import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'data.dart';
import 'facility_chips.dart';
import 'location_picker_screen.dart';
import 'strings.dart';
import 'theme.dart';

/// मालिक अपनी असली लिस्टिंग का शीर्षक, विवरण, किराया, डिपॉजिट, सुविधाएँ (टिक) और नक्शे की लोकेशन बदल सकता है।
/// सुरक्षा: बदलाव के बाद सर्वर खुद कमरे को फिर से जाँच (pending) में भेज देता है।
class EditRealListingScreen extends StatefulWidget {
  final String listingId;
  const EditRealListingScreen({super.key, required this.listingId});

  @override
  State<EditRealListingScreen> createState() => _EditRealListingScreenState();
}

class _EditRealListingScreenState extends State<EditRealListingScreen> {
  final _title = TextEditingController();
  final _desc = TextEditingController();
  final _rent = TextEditingController();
  final _deposit = TextEditingController();
  // सुविधाएँ: _amOrig सर्वर वाली लिस्ट, _am मालिक की मौजूदा टिक
  List<String> _amOrig = [];
  Set<String> _am = <String>{};
  // लोकेशन: सर्वर वाली (_lat/_lng) और मालिक की चुनी नई (_newLat/_newLng)
  double? _lat;
  double? _lng;
  double? _newLat;
  double? _newLng;
  String _city = '';
  String _locality = '';

  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _title.dispose();
    _desc.dispose();
    _rent.dispose();
    _deposit.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final row = await Supabase.instance.client
          .from('room_listings')
          .select(
              'title, description, monthly_rent, security_deposit, amenities, lat, lng, city, locality')
          .eq('id', widget.listingId)
          .single();
      _title.text = (row['title'] ?? '').toString();
      _desc.text = (row['description'] ?? '').toString();
      _rent.text = (row['monthly_rent'] ?? '').toString();
      _deposit.text = (row['security_deposit'] ?? 0).toString();
      _lat = (row['lat'] as num?)?.toDouble();
      _lng = (row['lng'] as num?)?.toDouble();
      _city = (row['city'] ?? '').toString();
      _locality = (row['locality'] ?? '').toString();
      final rawAm = row['amenities'];
      if (rawAm is List) {
        _amOrig = rawAm.map((e) => e.toString()).toList();
        _am = _amOrig.toSet();
      }
      if (!mounted) return;
      setState(() => _loading = false);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = t('लिस्टिंग लोड नहीं हो सकी। इंटरनेट जाँचें।',
            'Could not load the listing. Check your internet.');
      });
    }
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    final rent = int.tryParse(_rent.text.trim());
    final deposit = int.tryParse(_deposit.text.trim()) ?? 0;
    if (title.length < 5) {
      showMsg(context, t('शीर्षक कम से कम 5 अक्षर का लिखें',
          'Title must be at least 5 characters'));
      return;
    }
    if (rent == null || rent <= 0) {
      showMsg(context, t('सही किराया लिखें', 'Enter a valid rent'));
      return;
    }
    setState(() => _saving = true);
    try {
      final data = <String, dynamic>{
        'title': title,
        'description': _desc.text.trim(),
        'monthly_rent': rent,
        'security_deposit': deposit,
      };
      // सुविधाएँ तभी भेजो जब सच में बदली हों
      final amChanged =
          _am.length != _amOrig.length || !_am.containsAll(_amOrig);
      if (amChanged) data['amenities'] = _am.toList();
      // लोकेशन तभी भेजो जब मालिक ने नक्शे पर नई चुनी हो
      if (_newLat != null && _newLng != null) {
        data['lat'] = _newLat;
        data['lng'] = _newLng;
      }
      await Supabase.instance.client
          .from('room_listings')
          .update(data)
          .eq('id', widget.listingId);
      await listingsStore.load();
      if (!mounted) return;
      showMsg(
          context,
          t('बदलाव सेव हुए। कमरा फिर से जाँच में गया है, मंज़ूरी के बाद दिखेगा।',
              'Changes saved. The room is back in review and will show again once approved.'));
      Navigator.of(context).pop(true);
    } on PostgrestException catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showMsg(context, '${t('सेव नहीं हो सका', 'Could not save')}: ${e.message}');
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      showMsg(context, t('इंटरनेट जाँचकर फिर कोशिश करें',
          'Check your internet and try again'));
    }
  }

  /// नक्शे वाली स्क्रीन खोलकर पिन की नई जगह चुनो (सेव करने पर ही लागू होती है)
  Future<void> _pickLocation() async {
    final curLat = _newLat ?? _lat;
    final curLng = _newLng ?? _lng;
    final initial = (curLat != null && curLng != null)
        ? LocationResult(
            lat: curLat,
            lng: curLng,
            address: '',
            city: _city,
            locality: _locality)
        : null;
    final r = await Navigator.of(context).push<LocationResult>(
      MaterialPageRoute<LocationResult>(
        builder: (_) => LocationPickerScreen(initial: initial),
      ),
    );
    if (r == null || !mounted) return;
    setState(() {
      _newLat = r.lat;
      _newLng = r.lng;
    });
  }

  Widget _locationBox() {
    final changed = _newLat != null && _newLng != null;
    final has = changed || (_lat != null && _lng != null);
    final status = changed
        ? t('नई लोकेशन चुनी गई है। "सेव करें" दबाने पर लागू होगी।',
            'New location chosen. It applies when you press Save.')
        : has
            ? t('लोकेशन सेट है। पिन गलत हो तो नक्शे पर बदलें।',
                'Location is set. Change it on the map if the pin is wrong.')
            : t('इस कमरे की लोकेशन सेट नहीं है।',
                'This room has no location set.');
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            t('बिल्डिंग की लोकेशन', 'Building location'),
            style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: AppColors.text),
          ),
          const SizedBox(height: 4),
          Text(status,
              style:
                  TextStyle(fontSize: 12, height: 1.4, color: AppColors.muted)),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _saving ? null : _pickLocation,
            icon: const Icon(Icons.edit_location_alt),
            label: Text(has
                ? t('नक्शे पर लोकेशन बदलें', 'Change location on map')
                : t('नक्शे पर लोकेशन चुनें', 'Choose location on map')),
          ),
        ],
      ),
    );
  }

  Widget _field(String label, TextEditingController c,
      {bool number = false, int lines = 1, int? maxLength}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: TextField(
        controller: c,
        maxLines: lines,
        minLines: 1,
        maxLength: maxLength,
        keyboardType: number ? TextInputType.number : TextInputType.multiline,
        inputFormatters:
            number ? [FilteringTextInputFormatter.digitsOnly] : null,
        decoration: InputDecoration(
          labelText: label,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        ),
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
        title: Text(t('लिस्टिंग बदलें', 'Edit listing')),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(_error!, textAlign: TextAlign.center),
                  ),
                )
              : SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        margin: const EdgeInsets.only(bottom: 16),
                        decoration: BoxDecoration(
                          color: AppColors.tintLight,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Text(
                          t('ध्यान दें: बदलाव सेव करने पर कमरा फिर से जाँच (pending) में जाएगा। मंज़ूरी मिलने तक वह सबको नहीं दिखेगा।',
                              'Note: after saving, the room goes back to review (pending). It will not be public until approved.'),
                          style: const TextStyle(fontSize: 13, height: 1.4),
                        ),
                      ),
                      _field(t('शीर्षक', 'Title'), _title, maxLength: 80),
                      _field(t('विवरण', 'Description'), _desc,
                          lines: 5, maxLength: 600),
                      _field(t('किराया (₹ प्रति माह)', 'Rent (₹ per month)'),
                          _rent,
                          number: true),
                      _field(t('सिक्योरिटी डिपॉजिट (₹)', 'Security deposit (₹)'),
                          _deposit,
                          number: true),
                      Text(
                        t('कमरे के साथ क्या मिलेगा? (टिक करें)',
                            'Room ke saath kya milega? (Tick karein)'),
                        style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: AppColors.text),
                      ),
                      const SizedBox(height: 10),
                      FacilityChips(
                        options: amenityCatalog,
                        selected: _am,
                        onChanged: () => setState(() {}),
                      ),
                      const SizedBox(height: 20),
                      _locationBox(),
                      SizedBox(
                        width: double.infinity,
                        height: 50,
                        child: ElevatedButton(
                          onPressed: _saving ? null : _save,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12)),
                          ),
                          child: _saving
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2, color: Colors.white))
                              : Text(t('सेव करें', 'Save'),
                                  style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700)),
                        ),
                      ),
                    ],
                  ),
                ),
    );
  }
}
