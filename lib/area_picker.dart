import 'package:flutter/material.dart';

import 'data.dart';
import 'places_service.dart';
import 'strings.dart';
import 'theme.dart';

/// इलाके की category (Supabase में) -> लिस्ट में दिखने वाला नाम। समूह इसी क्रम में दिखते हैं।
/// हर एंट्री: [category, हिंदी नाम, English नाम]
const List<List<String>> _areaGroups = [
  ['Main Bazaar', 'मुख्य बाज़ार', 'Main bazaar'],
  ['Colony', 'कॉलोनी', 'Colonies'],
  ['Mohalla', 'मोहल्ला', 'Mohallas'],
  ['Suburb', 'आसपास के इलाके', 'Suburbs'],
  ['Institutional/Road', 'सड़क व सार्वजनिक जगह', 'Roads & public places'],
];

/// शहर के इलाकों की लिस्ट खोलकर एक चुनवाता है (category हो तो समूहों में)।
/// खोजने का डिब्बा भी है; लिस्ट में न मिले तो "अपना नाम लिखें" का रास्ता भी।
Future<String?> showAreaPicker(BuildContext context, String city) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (_) => _AreaSheet(city: city),
  );
}

class _AreaSheet extends StatefulWidget {
  final String city;
  const _AreaSheet({required this.city});

  @override
  State<_AreaSheet> createState() => _AreaSheetState();
}

class _AreaSheetState extends State<_AreaSheet> {
  List<AreaItem>? _all;
  String _q = '';

  @override
  void initState() {
    super.initState();
    PlacesService.areas(widget.city).then((l) {
      if (mounted) setState(() => _all = l);
    });
  }

  /// category का दिखने वाला नाम (हिंदी/English); category न हो या अनजानी हो तो खाली
  String _catLabel(String? c) {
    for (final g in _areaGroups) {
      if (g[0] == c) return t(g[1], g[2]);
    }
    return '';
  }

  Widget _groupHeader(String title, int n) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
      child: Text('$title · $n',
          style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: AppColors.primaryDark)),
    );
  }

  Widget _areaTile(AreaItem a, {bool showCategory = false}) {
    final cat = showCategory ? _catLabel(a.category) : '';
    return ListTile(
      dense: true,
      leading: Icon(Icons.place_outlined, color: AppColors.primary),
      title: Text(a.name, style: TextStyle(color: AppColors.text)),
      subtitle: cat.isEmpty
          ? null
          : Text(cat, style: TextStyle(fontSize: 12, color: AppColors.muted)),
      onTap: () => Navigator.of(context).pop(a.name),
    );
  }

  /// खोज खाली हो और इलाकों में category हो तो समूहों में (हेडर के साथ);
  /// वरना सीधी लिस्ट (खोजने पर हर इलाके के नीचे उसकी category दिखती है)।
  List<Widget> _areaTiles(List<AreaItem> all, List<AreaItem> list, bool searching) {
    final hasCategories = all.any((a) => (a.category ?? '').isNotEmpty);
    if (!hasCategories || searching) {
      return [for (final a in list) _areaTile(a, showCategory: true)];
    }
    final out = <Widget>[];
    final known = _areaGroups.map((g) => g[0]).toSet();
    for (final g in _areaGroups) {
      final items = list.where((a) => a.category == g[0]).toList();
      if (items.isEmpty) continue;
      out.add(_groupHeader(t(g[1], g[2]), items.length));
      out.addAll(items.map((a) => _areaTile(a)));
    }
    final others = list.where((a) => !known.contains(a.category)).toList();
    if (others.isNotEmpty) {
      out.add(_groupHeader(t('अन्य', 'Other'), others.length));
      out.addAll(others.map((a) => _areaTile(a)));
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.of(context).size.height * 0.8;
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    final all = _all;
    final q = _q.trim().toLowerCase();
    final list = all == null
        ? <AreaItem>[]
        : all
            .where((a) =>
                q.isEmpty ||
                a.name.toLowerCase().contains(q) ||
                (a.nameEn ?? '').toLowerCase().contains(q))
            .toList();
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: SizedBox(
        height: h,
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                    color: AppColors.border,
                    borderRadius: BorderRadius.circular(2))),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                        '${t('इलाका चुनें', 'Choose area')} · ${cityName(widget.city)}',
                        style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: AppColors.text)),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: TextField(
                onChanged: (v) => setState(() => _q = v),
                decoration: InputDecoration(
                  isDense: true,
                  prefixIcon: Icon(Icons.search, color: AppColors.primary),
                  hintText: t('इलाके का नाम खोजें', 'Search area name'),
                  hintStyle: TextStyle(color: AppColors.muted),
                  enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: AppColors.border)),
                  focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: AppColors.primary)),
                ),
              ),
            ),
            Expanded(
              child: all == null
                  ? const Center(child: CircularProgressIndicator())
                  : ListView(
                      children: [
                        ..._areaTiles(all, list, q.isNotEmpty),
                        if (list.isEmpty)
                          Padding(
                            padding: const EdgeInsets.all(20),
                            child: Text(
                                all.isEmpty
                                    ? t('इस शहर के इलाकों की लिस्ट अभी नहीं है। ऊपर डिब्बे में इलाके का नाम लिखें और "खुद का नाम इस्तेमाल करें" दबाएँ।',
                                        'No area list for this city yet. Type the area name in the box above and tap "Use as my own name".')
                                    : t('इस नाम का इलाका नहीं मिला।',
                                        'No area with this name.'),
                                style: TextStyle(color: AppColors.muted)),
                          ),
                        if (all.isEmpty && PlacesService.lastError.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            child: Text('Error: ${PlacesService.lastError}',
                                style: TextStyle(
                                    fontSize: 12, color: AppColors.danger)),
                          ),
                        if (q.length >= 2)
                          ListTile(
                            leading: Icon(Icons.edit, color: AppColors.accent),
                            title: Text(
                                t('"${_q.trim()}" खुद का नाम इस्तेमाल करें',
                                    'Use "${_q.trim()}" as my own name'),
                                style: TextStyle(
                                    color: AppColors.text,
                                    fontWeight: FontWeight.w700)),
                            onTap: () => Navigator.of(context).pop(_q.trim()),
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
