import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'data.dart';
import 'detail_screen.dart' show DetailScreen;
import 'edit_real_listing.dart';
import 'home_screen.dart' show RoomMitraLogo;
import 'listing_service.dart';
import 'strings.dart';
import 'theme.dart';

/// approved लिस्टिंग की 15-दिन वाली हालत (auto-expire)।
enum _Life { none, active, expiringSoon, expired }

/// डेमो: सिर्फ इस फोन में जोड़ी गई लिस्टिंग (ऑनलाइन सेव नहीं होतीं)।
/// असली लिस्टिंग नीचे MyRealListingsStore में Supabase से आती हैं।
class MyListing {
  final String id;
  String title;
  String area;
  int price;
  String typeLabel;
  int sqft;
  String floor;
  String desc;
  final String image;
  final int photos;
  String status; // active, inactive, pending
  final int views;
  final int inquiries;

  /// English रूप (खाली हो तो मूल टेक्स्ट ही दिखता है)
  String titleEn;
  String descEn;

  MyListing({
    required this.id,
    required this.title,
    required this.area,
    required this.price,
    required this.typeLabel,
    required this.sqft,
    required this.floor,
    required this.desc,
    required this.image,
    required this.photos,
    required this.status,
    required this.views,
    required this.inquiries,
    this.titleEn = '',
    this.descEn = '',
  });

  /// चुनी हुई भाषा में टाइटल
  String get displayTitle =>
      (AppLang.isHindi || titleEn.isEmpty) ? title : titleEn;

  /// चुनी हुई भाषा में विवरण
  String get displayDesc => (AppLang.isHindi || descEn.isEmpty) ? desc : descEn;
}

final ValueNotifier<List<MyListing>> myListings =
    ValueNotifier<List<MyListing>>(<MyListing>[]);

void _refresh() {
  myListings.value = List<MyListing>.of(myListings.value);
}

/// साइन-इन मालिक की अपनी असली लिस्टिंग (Supabase room_listings से)
class MyRealListingsStore extends ChangeNotifier {
  List<Listing> items = <Listing>[];
  bool loading = false;
  bool loaded = false;
  bool notSignedIn = false;
  String? error;
  String? _uid;

  /// listing id -> expires_at (कब तक सक्रिय; auto-expire के लिए)
  Map<String, DateTime> expiresAt = <String, DateTime>{};

  /// listing id -> कितने अलग-अलग लोगों ने देखा (कुल / पिछले 7 दिन)
  Map<String, int> viewers = <String, int>{};
  Map<String, int> viewers7d = <String, int>{};

  Future<void> load() async {
    if (loading) return;
    final user = Supabase.instance.client.auth.currentUser;
    // दूसरे अकाउंट की पुरानी लिस्टिंग न दिखें
    if (_uid != user?.id) {
      _uid = user?.id;
      items = <Listing>[];
      expiresAt = <String, DateTime>{};
      viewers = <String, int>{};
      viewers7d = <String, int>{};
      loaded = false;
    }
    loading = true;
    error = null;
    notifyListeners();
    try {
      if (user == null) {
        notSignedIn = true;
        items = <Listing>[];
        loaded = true;
      } else {
        notSignedIn = false;
        final rows = await Supabase.instance.client
            .from('room_listings')
            .select(
                'id, owner_id, title, description, city, locality, monthly_rent, photo_urls, amenities, is_available, status, expires_at')
            .eq('owner_id', user.id);
        final list = <Listing>[];
        final exp = <String, DateTime>{};
        var i = 0;
        for (final r in rows) {
          final row = Map<String, dynamic>.from(r);
          list.add(Listing.fromRow(row, i));
          final e = DateTime.tryParse('${row['expires_at'] ?? ''}');
          if (e != null) exp['${row['id']}'] = e.toLocal();
          i++;
        }
        items = list;
        expiresAt = exp;
        // कितने लोगों ने कमरे देखे (सिर्फ गिनती)। यह फेल हो तो लिस्टिंग फिर भी दिखें।
        try {
          final vr =
              await Supabase.instance.client.rpc('get_my_listing_views');
          final vm = <String, int>{};
          final v7 = <String, int>{};
          for (final r in (vr as List)) {
            final m = Map<String, dynamic>.from(r as Map);
            vm['${m['listing_id']}'] = (m['viewers'] as num?)?.toInt() ?? 0;
            v7['${m['listing_id']}'] = (m['viewers_7d'] as num?)?.toInt() ?? 0;
          }
          viewers = vm;
          viewers7d = v7;
        } catch (_) {}
        loaded = true;
      }
    } catch (e) {
      error = t('आपकी लिस्टिंग लोड नहीं हो सकीं। इंटरनेट जाँचकर फिर कोशिश करें।',
          'Could not load your listings. Check your internet and try again.');
    }
    loading = false;
    notifyListeners();
  }
}

final MyRealListingsStore myRealListings = MyRealListingsStore();

Widget _topBar(BuildContext context) {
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
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(Icons.arrow_back, color: Colors.white),
        ),
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: RoomMitraLogo(),
            ),
          ),
        ),
      ],
    ),
  );
}

class MyListingsScreen extends StatefulWidget {
  /// "नई लिस्टिंग जोड़ें" दबाने पर चलेगा
  final VoidCallback onAdd;
  const MyListingsScreen({super.key, required this.onAdd});

  @override
  State<MyListingsScreen> createState() => _MyListingsScreenState();
}

class _MyListingsScreenState extends State<MyListingsScreen> {
  String? _busyId;

  @override
  void initState() {
    super.initState();
    myRealListings.load();
  }

  Widget _ownerCard() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.tint,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              color: AppColors.primary,
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.person, color: Colors.white, size: 34),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t('नमस्ते, मकान मालिक', 'Hello, house owner'),
                  style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: AppColors.text),
                ),
                const SizedBox(height: 3),
                Text(
                  t('आपका मालिक डैशबोर्ड', 'Your owner dashboard'),
                  style:
                      TextStyle(fontSize: 12.5, color: AppColors.text),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _statTile(IconData icon, String number, String label) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          children: [
            Icon(icon, color: AppColors.primary, size: 24),
            const SizedBox(height: 4),
            Text(
              number,
              style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: AppColors.text),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 2,
              style: TextStyle(fontSize: 11, color: AppColors.muted),
            ),
          ],
        ),
      ),
    );
  }

  Widget _stats(List<Listing> items) {
    final live =
        items.where((l) => l.status == 'approved' && l.isAvailable).length;
    final rented = items.where((l) => l.status == 'rented').length;
    final pending = items.where((l) => l.status == 'pending').length;
    return Row(
      children: [
        _statTile(Icons.home, '${items.length}',
            t('कुल लिस्टिंग', 'Total listings')),
        const SizedBox(width: 8),
        _statTile(Icons.check_circle_outline, '$live',
            t('सार्वजनिक', 'Live')),
        const SizedBox(width: 8),
        _statTile(Icons.key, '$rented', t('किराये पर चढ़ी', 'Rented')),
        const SizedBox(width: 8),
        _statTile(Icons.hourglass_empty, '$pending', t('लंबित', 'Pending')),
      ],
    );
  }

  // ---------------------------------------------------------------------
  // असली लिस्टिंग (Supabase)
  // ---------------------------------------------------------------------

  /// Active / Expiring Soon (3 दिन या कम बचे) / Expired (auto-hide हो चुकी)
  _Life _life(Listing l) {
    if (l.status != 'approved') return _Life.none;
    final exp = myRealListings.expiresAt[l.id];
    if (exp == null) return l.isAvailable ? _Life.active : _Life.none;
    final left = exp.difference(DateTime.now());
    if (l.isAvailable) {
      return left <= const Duration(days: 3)
          ? _Life.expiringSoon
          : _Life.active;
    }
    return left <= Duration.zero ? _Life.expired : _Life.none;
  }

  int _daysLeft(Listing l) {
    final exp = myRealListings.expiresAt[l.id];
    if (exp == null) return 0;
    final hours = exp.difference(DateTime.now()).inHours;
    return hours <= 0 ? 0 : (hours / 24).ceil();
  }

  Widget _realStatusChip(Listing l) {
    Color bg;
    String text;
    switch (l.status) {
      case 'approved':
        final life = _life(l);
        if (life == _Life.expiringSoon) {
          bg = const Color(0xFFB45309);
          text = t('जल्द समाप्त होगी', 'Expiring Soon');
        } else if (life == _Life.expired) {
          bg = AppColors.danger;
          text = t('छिपी / समाप्त', 'Hidden / Expired');
        } else if (l.isAvailable) {
          bg = AppColors.primary;
          text = t('सार्वजनिक (सक्रिय)', 'Active');
        } else {
          bg = AppColors.muted;
          text = t('अनुपलब्ध', 'Unavailable');
        }
        break;
      case 'pending':
        bg = const Color(0xFF8A5A00);
        text = t('अप्रूवल के लिए लंबित', 'Pending approval');
        break;
      case 'rented':
        bg = AppColors.primaryDark;
        text = t('किराये पर चढ़ गया', 'Rented');
        break;
      case 'rejected':
        bg = AppColors.danger;
        text = t('अस्वीकृत', 'Rejected');
        break;
      case 'hidden':
        bg = AppColors.muted;
        text = t('छिपी हुई', 'Hidden');
        break;
      case 'draft':
        bg = AppColors.muted;
        text = t('ड्राफ्ट', 'Draft');
        break;
      default:
        bg = AppColors.muted;
        text = l.status;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: const TextStyle(
            fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white),
      ),
    );
  }

  String _statusNote(Listing l) {
    switch (l.status) {
      case 'approved':
        final life = _life(l);
        if (life == _Life.expiringSoon) {
          final d = _daysLeft(l);
          final whenHi = d <= 0 ? 'आज ही' : '$d दिन में';
          final whenEn = d <= 0 ? 'today' : 'in $d day(s)';
          return t(
              'यह लिस्टिंग $whenHi अपने-आप छिप जाएगी। कमरा अभी खाली है तो कन्फ़र्म करें।',
              'This listing will auto-hide $whenEn. Confirm if the room is still available.');
        }
        if (life == _Life.expired) {
          return t(
              'कन्फ़र्म न होने से यह लिस्टिंग अपने-आप छिप गई है। दोबारा सक्रिय करने पर 15 दिन के लिए फिर दिखेगी।',
              'This listing was auto-hidden because it was not confirmed. Activate it again to show it for 15 more days.');
        }
        return '';
      case 'pending':
        return t(
            'एडमिन की मंज़ूरी का इंतज़ार है। मंज़ूरी तक यह सार्वजनिक नहीं दिखेगी।',
            'Waiting for admin approval. It will not be public until approved.');
      case 'rejected':
        return t('यह लिस्टिंग मंज़ूर नहीं हुई, इसलिए सार्वजनिक नहीं है।',
            'This listing was not approved, so it is not public.');
      case 'hidden':
        return t('यह लिस्टिंग अभी छिपी हुई है, सार्वजनिक नहीं दिख रही।',
            'This listing is currently hidden and not shown publicly.');
      case 'draft':
        return t('यह ड्राफ्ट है, अभी सार्वजनिक नहीं।',
            'This is a draft and is not public yet.');
      case 'rented':
        return t('यह कमरा किराये पर चढ़ चुका है, सार्वजनिक सूची में नहीं दिखता।',
            'This room is rented and is not shown in public listings.');
      default:
        return '';
    }
  }

  Future<bool> _confirm(String title, String body, String yes) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(title),
        content: Text(body, style: const TextStyle(height: 1.4)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(t('रहने दें', 'Cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(yes),
          ),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _changeRental(Listing l, {required bool rented}) async {
    final ok = rented
        ? await _confirm(
            t('किराये पर चढ़ गया?', 'Mark as rented?'),
            t('"${l.title}" को "किराये पर चढ़ गया" चिह्नित करें? यह कमरा सार्वजनिक सूची से हट जाएगा।',
                'Mark "${l.title}" as rented? This room will be removed from the public listings.'),
            t('हाँ, चढ़ गया', 'Yes, rented'))
        : await _confirm(
            t('फिर से लिस्ट करें?', 'List again?'),
            t('यह कमरा फिर से मंज़ूरी (pending) में जाएगा। मंज़ूरी मिलने तक यह सार्वजनिक नहीं दिखेगा।',
                'This room will go back to pending approval. It will not be public until it is approved.'),
            t('फिर से लिस्ट करें', 'List again'));
    if (!ok || !mounted) return;

    setState(() => _busyId = l.id);
    String? err;
    try {
      await Supabase.instance.client.rpc(
        'set_listing_rental_status',
        params: {'p_listing': l.id, 'p_rented': rented},
      );
    } on PostgrestException catch (e) {
      err = e.message;
    } catch (_) {
      err = t('इंटरनेट जाँचकर फिर कोशिश करें',
          'Check your internet and try again');
    }
    if (err == null) {
      await myRealListings.load();
      await listingsStore.load();
    }
    if (!mounted) return;
    setState(() => _busyId = null);

    if (err != null) {
      showMsg(context,
          '${t('बदलाव नहीं हो सका', 'Could not make the change')}: $err');
      return;
    }
    final after = myRealListings.items.where((x) => x.id == l.id).toList();
    final status = after.isEmpty ? '' : after.first.status;
    if (rented && status == 'rented') {
      showMsg(
          context,
          t('लिस्टिंग "किराये पर चढ़ गया" चिह्नित हो गई। अब यह सार्वजनिक सूची में नहीं दिखेगी।',
              'Listing marked as rented. It will no longer show in public listings.'));
    } else if (!rented && status == 'pending') {
      showMsg(
          context,
          t('लिस्टिंग फिर से लिस्ट हुई। यह मंज़ूरी (pending) में गई है, मंज़ूरी तक सार्वजनिक नहीं दिखेगी।',
              'Listing listed again. It is now pending approval and will not be public until approved.'));
    } else {
      showMsg(context, t('बदलाव सेव हो गया', 'Change saved'));
    }
  }

  /// "अभी खाली है" / "दोबारा सक्रिय करें": 15 दिन का नया समय (RPC confirm_listing_available)
  Future<void> _confirmAvailable(Listing l, {required bool reactivate}) async {
    setState(() => _busyId = l.id);
    String? err;
    try {
      await Supabase.instance.client.rpc(
        'confirm_listing_available',
        params: {'p_listing': l.id},
      );
    } on PostgrestException catch (e) {
      err = e.message;
    } catch (_) {
      err = t('इंटरनेट जाँचकर फिर कोशिश करें',
          'Check your internet and try again');
    }
    if (err == null) {
      await myRealListings.load();
      await listingsStore.load();
    }
    if (!mounted) return;
    setState(() => _busyId = null);
    if (err != null) {
      showMsg(context,
          '${t('बदलाव नहीं हो सका', 'Could not make the change')}: $err');
      return;
    }
    showMsg(
        context,
        reactivate
            ? t('लिस्टिंग फिर से सक्रिय हो गई। अगले 15 दिन दिखेगी।',
                'Listing is active again. It will show for the next 15 days.')
            : t('ठीक है! लिस्टिंग 15 दिन और सक्रिय रहेगी।',
                'Done! Your listing stays active for 15 more days.'));
  }

  Future<void> _deleteReal(Listing l) async {
    final ok = await _confirm(
        t('लिस्टिंग हटाएं?', 'Delete listing?'),
        t('"${l.title}" हमेशा के लिए हट जाएगी। यह वापस नहीं आएगी।',
            '"${l.title}" will be deleted permanently. It cannot be restored.'),
        t('हाँ, हटाएं', 'Yes, delete'));
    if (!ok || !mounted) return;
    setState(() => _busyId = l.id);
    String? err;
    try {
      await ListingService.deleteListing(l.id);
    } on PostgrestException catch (e) {
      err = e.message;
    } catch (_) {
      err = t('इंटरनेट जाँचकर फिर कोशिश करें',
          'Check your internet and try again');
    }
    if (err == null) {
      await myRealListings.load();
      await listingsStore.load();
    }
    if (!mounted) return;
    setState(() => _busyId = null);
    showMsg(
        context,
        err == null
            ? t('लिस्टिंग हटा दी गई', 'Listing deleted')
            : '${t('हट नहीं सकी', 'Could not delete')}: $err');
  }

  /// कितने लोगों ने कमरा देखा (सिर्फ गिनती; देखने वालों के नाम मालिक को नहीं दिखते)
  Widget _viewsRow(Listing l) {
    final n = myRealListings.viewers[l.id] ?? 0;
    final w = myRealListings.viewers7d[l.id] ?? 0;
    final String text;
    if (n == 0) {
      text = t('अभी तक किसी ने नहीं देखा', 'Not viewed by anyone yet');
    } else {
      final total = n == 1
          ? t('1 व्यक्ति ने देखा', '1 person viewed')
          : t('$n लोगों ने देखा', '$n people viewed');
      text = w > 0 ? '$total  •  ${t('इस हफ्ते $w', '$w this week')}' : total;
    }
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.tintLight,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Icon(Icons.visibility_outlined, size: 18, color: AppColors.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.text),
            ),
          ),
        ],
      ),
    );
  }

  Widget _realCard(Listing l) {
    final busy = _busyId == l.id;
    final life = _life(l);
    final canKeep = life == _Life.active || life == _Life.expiringSoon;
    final canReactivate = life == _Life.expired;
    final canMarkRented =
        l.status == 'approved' && (l.isAvailable || canReactivate);
    final canRelist = l.status == 'rented';
    final note = _statusNote(l);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 108,
                height: 118,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ListingImage(listing: l, fit: BoxFit.cover),
                      if (l.photoUrls.isNotEmpty)
                        Positioned(
                          left: 6,
                          bottom: 6,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 7, vertical: 3),
                            decoration: BoxDecoration(
                              color: const Color(0x99000000),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.photo_camera,
                                    size: 13, color: Colors.white),
                                const SizedBox(width: 4),
                                Text(
                                  t('${l.photoUrls.length} फोटो',
                                      '${l.photoUrls.length} photos'),
                                  style: const TextStyle(
                                      fontSize: 11,
                                      color: Colors.white,
                                      fontWeight: FontWeight.w600),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: AppColors.text),
                    ),
                    const SizedBox(height: 4),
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
                            style: TextStyle(
                                fontSize: 12.5, color: AppColors.primary),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: AppColors.tint,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '₹${inr(l.price)}${t('/माह', '/month')}',
                            style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: AppColors.primary),
                          ),
                        ),
                        _realStatusChip(l),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (l.status == 'approved' || l.status == 'rented') ...[
            const SizedBox(height: 10),
            _viewsRow(l),
          ],
          if (note.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              note,
              style: TextStyle(
                  fontSize: 12.5, height: 1.35, color: AppColors.muted),
            ),
          ],
          const SizedBox(height: 10),
          if (busy)
            Row(
              children: [
                const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2.5),
                ),
                const SizedBox(width: 10),
                Text(
                  t('बदल रहे हैं...', 'Updating...'),
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppColors.text),
                ),
              ],
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _actionBtn(Icons.visibility_outlined, t('देखें', 'View'), () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => DetailScreen(listing: l),
                    ),
                  );
                }),
                _actionBtn(Icons.edit_outlined, t('बदलें', 'Edit'), () async {
                  final changed = await Navigator.of(context).push<bool>(
                    MaterialPageRoute<bool>(
                      builder: (_) => EditRealListingScreen(listingId: l.id),
                    ),
                  );
                  if (changed == true) await myRealListings.load();
                }),
                if (canKeep)
                  _actionBtn(
                      Icons.check_circle_outline,
                      t('अभी खाली है (सक्रिय रखें)',
                          'Abhi Khali Hai (Keep Active)'),
                      () => _confirmAvailable(l, reactivate: false)),
                if (canReactivate)
                  _actionBtn(
                      Icons.refresh,
                      t('दोबारा सक्रिय करें', 'Dobara Active Karein'),
                      () => _confirmAvailable(l, reactivate: true)),
                if (canMarkRented)
                  _actionBtn(
                      Icons.key,
                      t('किराये पर चढ़ गया (छिपाएं)',
                          'Rent pe Lag Gaya (Hide)'),
                      () => _changeRental(l, rented: true)),
                if (canRelist)
                  _actionBtn(
                      Icons.replay,
                      t('फिर से लिस्ट करें', 'List again'),
                      () => _changeRental(l, rented: false)),
                _actionBtn(Icons.delete_outline, t('हटाएं', 'Delete'),
                    () => _deleteReal(l),
                    color: AppColors.danger),
              ],
            ),
        ],
      ),
    );
  }

  Widget _realSection() {
    final s = myRealListings;
    if (!s.loaded && s.error == null) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 40),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (!s.loaded) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 30, 16, 30),
        child: Column(
          children: [
            Icon(Icons.wifi_off, size: 48, color: AppColors.muted),
            const SizedBox(height: 10),
            Text(
              s.error ?? '',
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.muted),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: s.loading ? null : s.load,
              child: Text(t('फिर कोशिश करें', 'Try again')),
            ),
          ],
        ),
      );
    }
    if (s.notSignedIn) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(24, 30, 24, 30),
        child: Text(
          t('अपनी लिस्टिंग देखने के लिए पहले लॉगिन करें।',
              'Please log in first to see your listings.'),
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 14.5, color: AppColors.muted),
        ),
      );
    }
    if (s.items.isEmpty) return _empty();
    return Column(children: s.items.map(_realCard).toList());
  }

  // ---------------------------------------------------------------------
  // डेमो लिस्टिंग (सिर्फ इस फोन में)
  // ---------------------------------------------------------------------

  Widget _statusChip(String status) {
    Color bg;
    String text;
    if (status == 'active') {
      bg = AppColors.primary;
      text = t('सक्रिय', 'Active');
    } else if (status == 'inactive') {
      bg = AppColors.muted;
      text = t('निष्क्रिय', 'Inactive');
    } else {
      bg = const Color(0xFF8A5A00);
      text = t('अप्रूवल के लिए लंबित', 'Pending approval');
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: const TextStyle(
            fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white),
      ),
    );
  }

  Widget _stat(IconData icon, String text) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: AppColors.primary),
        const SizedBox(width: 4),
        Text(text,
            style: TextStyle(fontSize: 11.5, color: AppColors.muted)),
      ],
    );
  }

  Future<void> _confirmDelete(MyListing m) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(t('लिस्टिंग हटाएं?', 'Delete listing?')),
        content: Text(
          t('"${m.displayTitle}" हमेशा के लिए हट जाएगी। यह वापस नहीं आएगी।',
              '"${m.displayTitle}" will be deleted permanently. It cannot be restored.'),
          style: const TextStyle(height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(t('रहने दें', 'Keep it')),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(t('हटाएं', 'Delete'),
                style: TextStyle(color: AppColors.danger)),
          ),
        ],
      ),
    );
    if (ok == true) {
      myListings.value =
          myListings.value.where((x) => x.id != m.id).toList();
      if (mounted) {
        showMsg(context, t('लिस्टिंग हटा दी गई', 'Listing deleted'));
      }
    }
  }

  void _toggleActive(MyListing m, bool on) {
    m.status = on ? 'active' : 'inactive';
    _refresh();
  }

  Widget _actionBtn(IconData icon, String label, VoidCallback onTap,
      {Color? color}) {
    final c = color ?? AppColors.primary;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: c.withValues(alpha: 0.5)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 18, color: c),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                  fontSize: 13, fontWeight: FontWeight.w700, color: c),
            ),
          ],
        ),
      ),
    );
  }

  Widget _card(MyListing m) {
    final pending = m.status == 'pending';
    final active = m.status == 'active';
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 108,
                height: 118,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Image.asset(m.image, fit: BoxFit.cover),
                      Positioned(
                        left: 6,
                        bottom: 6,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 7, vertical: 3),
                          decoration: BoxDecoration(
                            color: const Color(0x99000000),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.photo_camera,
                                  size: 13, color: Colors.white),
                              const SizedBox(width: 4),
                              Text(
                                t('${m.photos} फोटो', '${m.photos} photos'),
                                style: const TextStyle(
                                    fontSize: 11,
                                    color: Colors.white,
                                    fontWeight: FontWeight.w600),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      m.displayTitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: AppColors.text),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(Icons.location_on,
                            size: 15, color: AppColors.primary),
                        const SizedBox(width: 3),
                        Expanded(
                          child: Text(
                            m.area,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 12.5, color: AppColors.primary),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 10,
                      runSpacing: 4,
                      children: [
                        _stat(Icons.home_outlined, m.typeLabel),
                        _stat(Icons.square_foot, '${m.sqft} sq ft'),
                        _stat(Icons.apartment, m.floor),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: AppColors.tint,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '₹${inr(m.price)}${t('/माह', '/month')}',
                            style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: AppColors.primary),
                          ),
                        ),
                        _statusChip(m.status),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _actionBtn(Icons.edit, t('बदलें', 'Edit'), () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => EditListingScreen(item: m),
                  ),
                );
              }),
              _actionBtn(Icons.photo_library, t('फोटो', 'Photos'), () {
                showMsg(
                    context,
                    t('फोटो अपडेट की सुविधा Supabase जुड़ने पर आएगी',
                        'Photo update will be available once Supabase is connected'));
              }),
              GestureDetector(
                onTap: pending
                    ? () => showMsg(
                        context,
                        t('एडमिन के approve करने के बाद ही लिस्टिंग सक्रिय होगी',
                            'The listing will become active only after the admin approves it'))
                    : null,
                child: Container(
                  height: 40,
                  padding: const EdgeInsets.only(left: 10, right: 2),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        active ? t('सक्रिय', 'Active') : t('निष्क्रिय', 'Inactive'),
                        style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: AppColors.text),
                      ),
                      Switch(
                        value: active,
                        onChanged:
                            pending ? null : (v) => _toggleActive(m, v),
                        materialTapTargetSize:
                            MaterialTapTargetSize.shrinkWrap,
                      ),
                    ],
                  ),
                ),
              ),
              _actionBtn(
                  Icons.delete_outline, t('हटाएं', 'Delete'), () => _confirmDelete(m),
                  color: AppColors.danger),
            ],
          ),
        ],
      ),
    );
  }

  Widget _demoSection(List<MyListing> demo) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 8),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppTheme.isDark ? const Color(0xFF3A3115) : const Color(0xFFFFF6E0),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppTheme.isDark ? const Color(0xFF6B5A22) : const Color(0xFFE8C77A)),
          ),
          child: Text(
            t('डेमो लिस्टिंग: ये अभी सिर्फ इस फोन में हैं, ऑनलाइन सेव नहीं हुईं और दूसरों को नहीं दिखेंगी।',
                'Demo listings: these exist only on this phone, are not saved online and are not visible to others.'),
            style: TextStyle(
                fontSize: 12.5, height: 1.35, color: AppColors.text),
          ),
        ),
        const SizedBox(height: 10),
        ...demo.map(_card),
      ],
    );
  }

  Widget _empty() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 40, 24, 40),
      child: Column(
        children: [
          Icon(Icons.home_work_outlined,
              size: 64, color: AppColors.muted),
          const SizedBox(height: 12),
          Text(
            t('अभी कोई लिस्टिंग नहीं है', 'No listings yet'),
            style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: AppColors.text),
          ),
          const SizedBox(height: 6),
          Text(
            t('नीचे के बटन से अपना पहला कमरा जोड़ें।',
                'Add your first room using the button below.'),
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 14, color: AppColors.muted),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: AppLang.notifier,
      builder: (context, lang, _) => _buildBody(context),
    );
  }

  Widget _buildBody(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: Column(
        children: [
          _topBar(context),
          Expanded(
            child: ListenableBuilder(
              listenable: Listenable.merge([myRealListings, myListings]),
              builder: (context, _) {
                final real = myRealListings.items;
                final demo = myListings.value;
                return RefreshIndicator(
                  onRefresh: () => myRealListings.load(),
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                    children: [
                      _ownerCard(),
                      const SizedBox(height: 12),
                      _stats(real),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Icon(Icons.home,
                              color: AppColors.primary, size: 22),
                          const SizedBox(width: 8),
                          Text(
                            t('मेरी लिस्टिंग (${real.length})',
                                'My listings (${real.length})'),
                            style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                                color: AppColors.text),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      _realSection(),
                      if (demo.isNotEmpty) _demoSection(demo),
                    ],
                  ),
                );
              },
            ),
          ),
          Container(
            padding: EdgeInsets.fromLTRB(
                16, 10, 16, 10 + MediaQuery.of(context).padding.bottom),
            decoration: BoxDecoration(
              color: AppColors.surface,
              boxShadow: [
                BoxShadow(
                    color: Color(0x14000000),
                    blurRadius: 10,
                    offset: Offset(0, -2)),
              ],
            ),
            child: SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton.icon(
                onPressed: () {
                  Navigator.of(context).pop();
                  widget.onAdd();
                },
                icon: const Icon(Icons.add_circle_outline, size: 22),
                label: Text(t('नई लिस्टिंग जोड़ें', 'Add new listing')),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  textStyle: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w700),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// लिस्टिंग बदलने का फॉर्म (सिर्फ डेमो लिस्टिंग के लिए)
// ---------------------------------------------------------------------------

class EditListingScreen extends StatefulWidget {
  final MyListing item;
  const EditListingScreen({super.key, required this.item});

  @override
  State<EditListingScreen> createState() => _EditListingScreenState();
}

class _EditListingScreenState extends State<EditListingScreen> {
  late final TextEditingController _title;
  late final TextEditingController _area;
  late final TextEditingController _rent;
  late final TextEditingController _sqft;
  late final TextEditingController _floor;
  late final TextEditingController _desc;

  @override
  void initState() {
    super.initState();
    final m = widget.item;
    _title = TextEditingController(text: m.displayTitle);
    _area = TextEditingController(text: m.area);
    _rent = TextEditingController(text: '${m.price}');
    _sqft = TextEditingController(text: '${m.sqft}');
    _floor = TextEditingController(text: m.floor);
    _desc = TextEditingController(text: m.displayDesc);
  }

  @override
  void dispose() {
    for (final c in [_title, _area, _rent, _sqft, _floor, _desc]) {
      c.dispose();
    }
    super.dispose();
  }

  void _save() {
    final rent = int.tryParse(_rent.text.trim()) ?? 0;
    if (_title.text.trim().length < 3) {
      showMsg(context, t('लिस्टिंग का शीर्षक लिखें', 'Enter the listing title'));
      return;
    }
    if (_area.text.trim().isEmpty) {
      showMsg(context, t('इलाका/एरिया लिखें', 'Enter the area/locality'));
      return;
    }
    if (rent < 500) {
      showMsg(
          context,
          t('सही किराया लिखें (कम से कम ₹500)',
              'Enter a valid rent (at least ₹500)'));
      return;
    }
    if (_desc.text.trim().length < 10) {
      showMsg(
          context,
          t('विवरण कम से कम 10 अक्षर का लिखें',
              'Write a description of at least 10 characters'));
      return;
    }
    final m = widget.item;
    m.title = _title.text.trim();
    m.titleEn = '';
    m.area = _area.text.trim();
    m.price = rent;
    m.sqft = int.tryParse(_sqft.text.trim()) ?? m.sqft;
    m.floor = _floor.text.trim().isEmpty ? m.floor : _floor.text.trim();
    m.desc = _desc.text.trim();
    m.descEn = '';
    _refresh();
    showMsg(context, t('बदलाव सेव हो गए', 'Changes saved'));
    Navigator.of(context).pop();
  }

  InputDecoration _deco(String hint) {
    OutlineInputBorder b(Color c) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: c),
        );
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(fontSize: 14, color: AppColors.muted),
      filled: true,
      fillColor: AppColors.surface,
      isDense: true,
      contentPadding:
          const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      enabledBorder: b(AppColors.border),
      focusedBorder: b(AppColors.primary),
      border: b(AppColors.border),
    );
  }

  Widget _field(String label, TextEditingController c,
      {TextInputType? keyboard,
      int maxLength = 60,
      int maxLines = 1,
      bool digitsOnly = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
              label,
              style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AppColors.text),
            ),
          ),
          TextField(
            controller: c,
            keyboardType: keyboard,
            maxLength: maxLength,
            maxLines: maxLines,
            inputFormatters:
                digitsOnly ? [FilteringTextInputFormatter.digitsOnly] : null,
            style: TextStyle(fontSize: 15, color: AppColors.text),
            decoration: _deco(''),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: AppLang.notifier,
      builder: (context, lang, _) => _buildBody(context),
    );
  }

  Widget _buildBody(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: Column(
        children: [
          _topBar(context),
          Expanded(
            child: SingleChildScrollView(
              keyboardDismissBehavior:
                  ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.all(16),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.edit,
                            color: AppColors.primary, size: 22),
                        const SizedBox(width: 8),
                        Text(
                          t('लिस्टिंग बदलें', 'Edit listing'),
                          style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: AppColors.text),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    _field(t('शीर्षक', 'Title'), _title),
                    _field(t('इलाका/एरिया', 'Area/Locality'), _area,
                        maxLength: 60),
                    _field(t('किराया (₹ प्रति माह)', 'Rent (₹ per month)'),
                        _rent,
                        keyboard: TextInputType.number,
                        maxLength: 6,
                        digitsOnly: true),
                    _field(t('एरिया (sq ft)', 'Area (sq ft)'), _sqft,
                        keyboard: TextInputType.number,
                        maxLength: 5,
                        digitsOnly: true),
                    _field(t('मंज़िल', 'Floor'), _floor, maxLength: 20),
                    _field(t('विवरण', 'Description'), _desc,
                        maxLength: 500, maxLines: 4),
                  ],
                ),
              ),
            ),
          ),
          Container(
            padding: EdgeInsets.fromLTRB(
                16, 10, 16, 10 + MediaQuery.of(context).padding.bottom),
            decoration: BoxDecoration(
              color: AppColors.surface,
              boxShadow: [
                BoxShadow(
                    color: Color(0x14000000),
                    blurRadius: 10,
                    offset: Offset(0, -2)),
              ],
            ),
            child: SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton.icon(
                onPressed: _save,
                icon: const Icon(Icons.check, size: 22),
                label: Text(t('बदलाव सेव करें', 'Save changes')),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  textStyle: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w700),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
