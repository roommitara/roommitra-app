import 'package:flutter/material.dart';

import 'area_picker.dart';
import 'data.dart';
import 'roommate_detail_screen.dart';
import 'roommate_form_screen.dart';
import 'roommate_service.dart';
import 'roommate_widgets.dart';
import 'strings.dart';
import 'theme.dart';

/// रूममेट खोजें: सारी चालू रूममेट प्रोफाइल, फ़िल्टर, और अपनी प्रोफाइल बनाने / देखने का रास्ता
class RoommatesScreen extends StatefulWidget {
  const RoommatesScreen({super.key});

  @override
  State<RoommatesScreen> createState() => _RoommatesScreenState();
}

class _RoommatesScreenState extends State<RoommatesScreen> {
  RoommateFilters _f = RoommateFilters();
  List<RoommateProfile> _items = <RoommateProfile>[];
  RoommateProfile? _mine;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!RoommateService.signedIn) {
      setState(() {
        _loading = false;
        _error = null;
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await RoommateService.list(_f);
      final mine = await RoommateService.mine();
      if (!mounted) return;
      setState(() {
        _items = list;
        _mine = mine;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = roommateErrorText(e);
      });
    }
  }

  Future<void> _openForm() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(builder: (_) => const RoommateFormScreen()),
    );
    if (saved == true) _load();
  }

  Future<void> _openDetail(RoommateProfile p) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => RoommateDetailScreen(profile: p)),
    );
    if (mounted) _load();
  }

  Future<void> _openFilters() async {
    final res = await showModalBottomSheet<RoommateFilters>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => _FilterSheet(initial: _f),
    );
    if (res == null || !mounted) return;
    setState(() => _f = res);
    _load();
  }

  /// मेरी प्रोफाइल से सबसे ज़्यादा मेल खाने वाले (फ़िल्टर न लगे हों तभी), ज़्यादा से कम
  List<RoommateProfile> _matches() {
    final m = _mine;
    if (m == null || m.moderationHidden || _f.activeCount > 0) {
      return <RoommateProfile>[];
    }
    final scored = <MapEntry<RoommateProfile, int>>[];
    for (final p in _items) {
      final sc = roommateMatchScore(m, p);
      if (sc > 0) scored.add(MapEntry<RoommateProfile, int>(p, sc));
    }
    scored.sort((a, b) => b.value.compareTo(a.value));
    return [for (final e in scored.take(5)) e.key];
  }

  Widget _sectionTitle(String title, String sub) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10, top: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: AppColors.primaryDark)),
          if (sub.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(sub,
                style: TextStyle(
                    fontSize: 12.5, height: 1.35, color: AppColors.muted)),
          ],
        ],
      ),
    );
  }

  // ----------------------------------------------------------- हिस्से

  Widget _myCard() {
    final m = _mine;
    if (m == null) {
      return Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.tint,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.people_alt_outlined,
                    size: 26, color: AppColors.primaryDark),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    t('अपनी रूममेट प्रोफाइल बनाएँ', 'Create your roommate profile'),
                    style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: AppColors.primaryDark),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              t('अपनी ज़रूरत, बजट और जगह लिखें। आपकी ज़रूरत से मेल खाते लोग यहीं सबसे ऊपर दिखेंगे और वे भी आपसे संपर्क कर सकेंगे।',
                  'Add your need, budget and area. People who match your need will show up here at the top, and they can contact you too.'),
              style:
                  TextStyle(fontSize: 13, height: 1.4, color: AppColors.text),
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 44,
              child: ElevatedButton.icon(
                onPressed: _openForm,
                icon: const Icon(Icons.add, size: 20),
                label: Text(t('प्रोफाइल बनाएँ', 'Create profile')),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  textStyle: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w800),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ),
          ],
        ),
      );
    }
    String status;
    IconData icon;
    Color color;
    if (m.moderationHidden) {
      status = t('रिपोर्ट के कारण छिपी हुई', 'Hidden after reports');
      icon = Icons.visibility_off_outlined;
      color = AppColors.danger;
    } else if (m.isExpired) {
      status = t('अवधि पूरी हो गई, दोबारा चालू करें', 'Expired, renew it');
      icon = Icons.history;
      color = AppColors.danger;
    } else if (!m.isActive) {
      status = t('रुकी हुई (दूसरों को नहीं दिख रही)', 'Paused (not visible)');
      icon = Icons.pause_circle_outline;
      color = AppColors.muted;
    } else {
      status = t('चालू · ${roommateDate(m.expiresAt)} तक',
          'Active · until ${roommateDate(m.expiresAt)}');
      icon = Icons.check_circle_outline;
      color = AppColors.primary;
    }
    return GestureDetector(
      onTap: () => _openDetail(m),
      child: Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.tint,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            RoommateAvatar(url: m.photoUrl, name: m.fullName, size: 48),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t('मेरी रूममेट प्रोफाइल', 'My roommate profile'),
                    style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: AppColors.primaryDark),
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      Icon(icon, size: 15, color: color),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          status,
                          style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: color),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right, color: AppColors.primaryDark),
          ],
        ),
      ),
    );
  }

  Widget _removable(String text, VoidCallback onRemove) {
    return GestureDetector(
      onTap: onRemove,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
        decoration: BoxDecoration(
          color: AppColors.tint,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(text,
                style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primaryDark)),
            const SizedBox(width: 4),
            Icon(Icons.close, size: 15, color: AppColors.primaryDark),
          ],
        ),
      ),
    );
  }

  List<Widget> _activeChips() {
    final out = <Widget>[];
    if (_f.city != null) {
      out.add(_removable(cityName(_f.city!), () {
        setState(() {
          _f.city = null;
          _f.area = null;
        });
        _load();
      }));
    }
    if (_f.area != null) {
      out.add(_removable(_f.area!, () {
        setState(() => _f.area = null);
        _load();
      }));
    }
    if (_f.gender != null) {
      out.add(_removable(roommateGenderLabel(_f.gender!), () {
        setState(() => _f.gender = null);
        _load();
      }));
    }
    if (_f.sharing != null) {
      out.add(_removable(sharingShort(_f.sharing!), () {
        setState(() => _f.sharing = null);
        _load();
      }));
    }
    if (_f.minBudget != null || _f.maxBudget != null) {
      final lo = _f.minBudget == null ? '' : '₹${inr(_f.minBudget!)}';
      final hi = _f.maxBudget == null ? '+' : '₹${inr(_f.maxBudget!)}';
      final text = _f.minBudget == null
          ? t('₹${inr(_f.maxBudget!)} तक', 'Up to ₹${inr(_f.maxBudget!)}')
          : _f.maxBudget == null
              ? t('$lo से ऊपर', 'Above $lo')
              : '$lo – $hi';
      out.add(_removable(text, () {
        setState(() {
          _f.minBudget = null;
          _f.maxBudget = null;
        });
        _load();
      }));
    }
    return out;
  }

  Widget _filterBar() {
    final n = _f.activeCount;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            GestureDetector(
              onTap: _openFilters,
              child: Container(
                height: 40,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: n > 0 ? AppColors.primary : AppColors.tint,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.tune,
                        size: 18,
                        color: n > 0 ? Colors.white : AppColors.primary),
                    const SizedBox(width: 6),
                    Text(
                      n > 0
                          ? t('फ़िल्टर ($n)', 'Filters ($n)')
                          : t('फ़िल्टर', 'Filters'),
                      style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: n > 0 ? Colors.white : AppColors.primary),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            if (!_loading && _error == null)
              Expanded(
                child: Text(
                  t('${_items.length} प्रोफाइल', '${_items.length} profiles'),
                  style: TextStyle(fontSize: 13, color: AppColors.muted),
                ),
              ),
          ],
        ),
        if (n > 0) ...[
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: _activeChips()),
        ],
        const SizedBox(height: 14),
      ],
    );
  }

  Widget _message(IconData icon, String title, String sub, {Widget? action}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 40, 20, 20),
      child: Column(
        children: [
          Icon(icon, size: 54, color: AppColors.primary),
          const SizedBox(height: 14),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: AppColors.text),
          ),
          const SizedBox(height: 8),
          Text(
            sub,
            textAlign: TextAlign.center,
            style:
                TextStyle(fontSize: 14, height: 1.5, color: AppColors.muted),
          ),
          if (action != null) ...[
            const SizedBox(height: 12),
            action,
          ],
        ],
      ),
    );
  }

  Widget _list() {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.only(top: 60),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null) {
      return _message(
        Icons.wifi_off,
        t('प्रोफाइल लोड नहीं हो सकीं', 'Could not load profiles'),
        _error!,
        action: TextButton(
          onPressed: _load,
          child: Text(t('फिर कोशिश करें', 'Try again')),
        ),
      );
    }
    if (_items.isEmpty) {
      if (_f.activeCount > 0) {
        return _message(
          Icons.search_off,
          t('कोई प्रोफाइल नहीं मिली', 'No profiles found'),
          t('फ़िल्टर बदलकर या हटाकर देखें।',
              'Try changing or removing the filters.'),
          action: TextButton(
            onPressed: () {
              setState(() => _f = RoommateFilters());
              _load();
            },
            child: Text(t('फ़िल्टर हटाएँ', 'Clear filters')),
          ),
        );
      }
      return _message(
        Icons.people_outline,
        t('अभी कोई रूममेट प्रोफाइल नहीं है', 'No roommate profiles yet'),
        t('सबसे पहले अपनी प्रोफाइल बनाएँ, ताकि दूसरे लोग आपको ढूँढ सकें।',
            'Be the first to create a profile so others can find you.'),
      );
    }
    final matches = _matches();
    final matchIds = matches.map((e) => e.id).toSet();
    final rest = _items.where((p) => !matchIds.contains(p.id)).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (matches.isNotEmpty) ...[
          _sectionTitle(
            t('आपके लिए सही मैच (${matches.length})',
                'Best matches for you (${matches.length})'),
            t('आपकी ज़रूरत, शहर, बजट और जेंडर-पसंद से मेल खाते लोग',
                'People who fit your need, city, budget and gender preference'),
          ),
          for (final p in matches)
            RoommateCard(profile: p, onTap: () => _openDetail(p)),
        ],
        if (rest.isNotEmpty) ...[
          if (matches.isNotEmpty)
            _sectionTitle(t('सभी प्रोफाइल', 'All profiles'), ''),
          for (final p in rest)
            RoommateCard(profile: p, onTap: () => _openDetail(p)),
        ],
      ],
    );
  }

  Widget _body() {
    if (!RoommateService.signedIn) {
      return _message(
        Icons.lock_outline,
        t('पहले लॉगिन करें', 'Please log in first'),
        t('रूममेट देखने और अपनी प्रोफाइल बनाने के लिए Google से लॉगिन ज़रूरी है।',
            'You need to log in with Google to see roommates and create your profile.'),
      );
    }
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
      children: [
        if (!_loading && _error == null) _myCard(),
        _filterBar(),
        _list(),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: AppLang.notifier,
      builder: (context, lang, _) => Scaffold(
        backgroundColor: AppColors.bg,
        appBar: AppBar(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          title: Text(t('रूममेट खोजें', 'Find a Roommate')),
        ),
        body: RefreshIndicator(onRefresh: _load, child: _body()),
      ),
    );
  }
}

// ------------------------------------------------------------------ फ़िल्टर शीट

class _FilterSheet extends StatefulWidget {
  final RoommateFilters initial;
  const _FilterSheet({required this.initial});

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  static const double _minB = 500;
  static const double _maxB = 20000;

  late RoommateFilters _f;
  late RangeValues _range;

  @override
  void initState() {
    super.initState();
    _f = widget.initial.copy();
    _range = RangeValues(
      (_f.minBudget ?? _minB.toInt()).clamp(_minB.toInt(), _maxB.toInt()).toDouble(),
      (_f.maxBudget ?? _maxB.toInt()).clamp(_minB.toInt(), _maxB.toInt()).toDouble(),
    );
  }

  Widget _title(String s) => Padding(
        padding: const EdgeInsets.only(top: 14, bottom: 8),
        child: Text(s,
            style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: AppColors.text)),
      );

  Widget _chip(String label, bool sel, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: sel ? AppColors.primary : AppColors.tint,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
            color: sel ? Colors.white : AppColors.primary,
          ),
        ),
      ),
    );
  }

  Future<void> _pickArea() async {
    final c = _f.city;
    if (c == null) return;
    final a = await showAreaPicker(context, c);
    if (a == null || !mounted) return;
    setState(() => _f.area = a);
  }

  void _apply() {
    final r = _f.copy();
    r.minBudget = _range.start <= _minB ? null : _range.start.round();
    r.maxBudget = _range.end >= _maxB ? null : _range.end.round();
    Navigator.of(context).pop(r);
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    final lo = _range.start <= _minB ? t('कोई भी', 'Any') : '₹${inr(_range.start.round())}';
    final hi = _range.end >= _maxB
        ? '₹${inr(_maxB.toInt())}+'
        : '₹${inr(_range.end.round())}';
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: bottom),
        child: ConstrainedBox(
          constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.88),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 10),
              Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                      color: AppColors.border,
                      borderRadius: BorderRadius.circular(2))),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(t('फ़िल्टर', 'Filters'),
                          style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: AppColors.text)),
                    ),
                    TextButton(
                      onPressed: () => setState(() {
                        _f = RoommateFilters();
                        _range = const RangeValues(_minB, _maxB);
                      }),
                      child: Text(t('रीसेट', 'Reset')),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _title(t('शहर', 'City')),
                      Container(
                        height: 48,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String>(
                            value: _f.city ?? '',
                            isExpanded: true,
                            icon: Icon(Icons.keyboard_arrow_down,
                                color: AppColors.text),
                            items: [
                              DropdownMenuItem<String>(
                                  value: '',
                                  child: Text(t('सभी शहर', 'All cities'))),
                              for (final c in allCities)
                                DropdownMenuItem<String>(
                                    value: c, child: Text(cityName(c))),
                            ],
                            onChanged: (v) => setState(() {
                              final nv = (v == null || v.isEmpty) ? null : v;
                              if (nv != _f.city) _f.area = null;
                              _f.city = nv;
                            }),
                          ),
                        ),
                      ),
                      if (_f.city != null) ...[
                        _title(t('इलाका (वैकल्पिक)', 'Area (optional)')),
                        GestureDetector(
                          onTap: _pickArea,
                          child: Container(
                            height: 48,
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: AppColors.border),
                            ),
                            child: Row(
                              children: [
                                Icon(Icons.place_outlined,
                                    size: 20, color: AppColors.primary),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    _f.area ??
                                        t('इलाका चुनें', 'Choose area'),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                        fontSize: 14.5,
                                        color: _f.area == null
                                            ? AppColors.muted
                                            : AppColors.text),
                                  ),
                                ),
                                if (_f.area != null)
                                  GestureDetector(
                                    onTap: () => setState(() => _f.area = null),
                                    child: Icon(Icons.close,
                                        size: 20, color: AppColors.muted),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ],
                      _title(t('रूममेट का जेंडर', 'Roommate gender')),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _chip(t('सभी', 'All'), _f.gender == null,
                              () => setState(() => _f.gender = null)),
                          for (final g in roommateGenders)
                            _chip(g.label, _f.gender == g.code,
                                () => setState(() => _f.gender = g.code)),
                        ],
                      ),
                      _title(t('क्या चाहिए', 'Looking for')),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _chip(t('सभी', 'All'), _f.sharing == null,
                              () => setState(() => _f.sharing = null)),
                          for (final s in roommateSharingTypes)
                            _chip(s.shortLabel, _f.sharing == s.code,
                                () => setState(() => _f.sharing = s.code)),
                        ],
                      ),
                      _title(t('मासिक बजट', 'Monthly budget')),
                      Text('$lo  –  $hi',
                          style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: AppColors.primaryDark)),
                      RangeSlider(
                        values: _range,
                        min: _minB,
                        max: _maxB,
                        divisions: 39,
                        onChanged: (v) => setState(() => _range = v),
                      ),
                      const SizedBox(height: 6),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton(
                    onPressed: _apply,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      textStyle: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w800),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14)),
                    ),
                    child: Text(t('लागू करें', 'Apply')),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
