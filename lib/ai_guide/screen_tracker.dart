import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// ये नाम supabase/functions/ai-guide/app_knowledge_base.json की "screens"
/// कुंजियों से बिलकुल मेल खाने चाहिए (Mitra AI इन्हीं से "अभी कौन सी स्क्रीन" समझता है)।
const Set<String> kKnownScreens = {
  'HomeScreen',
  'SearchScreen',
  'FilterScreen',
  'DetailScreen',
  'FavoritesScreen',
  'AddListingScreen',
  'LocationPickerScreen',
  'ListingSuccessScreen',
  'ProfileScreen',
  'MyListingsScreen',
  'EditRealListingScreen',
  'MyAlertsScreen',
  'NotificationsScreen',
  'ReportScreen',
  'RoommatesScreen',
  'RoommateFormScreen',
  'RoommateDetailScreen',
  'HelpScreen',
  'InviteScreen',
  'LoginScreen',
};

/// इन स्क्रीन पर Mitra AI का बटन नहीं दिखेगा
const Set<String> kAiHiddenScreens = {
  'SplashScreen',
  'OnboardingScreen',
  'LoginScreen',
};

/// AppShell के 5 टैब (नीचे की बार) का क्रम
const List<String> _tabScreens = [
  'HomeScreen',
  'SearchScreen',
  'AddListingScreen',
  'FavoritesScreen',
  'ProfileScreen',
];

final Set<String> _probe = {
  ...kKnownScreens,
  ...kAiHiddenScreens,
  'AppShell',
};

/// यूज़र अभी किस स्क्रीन पर है - यह पता रखता है।
/// MaterialApp के navigatorObservers में जुड़ता है; सबसे ऊपर वाले पेज में
/// जानी-पहचानी स्क्रीन का widget ढूँढता है (अनजान हो तो 'unknown')।
class AiScreenTracker extends NavigatorObserver {
  AiScreenTracker._() {
    shellTab.addListener(_onTab);
  }

  static final AiScreenTracker instance = AiScreenTracker._();

  /// AppShell में अभी कौन सा टैब खुला है (0 = Home ... 4 = Profile)
  static final ValueNotifier<int> shellTab = ValueNotifier<int>(0);

  /// Mitra AI किसी टैब पर जाने को कहे (जैसे खोज का नतीजा दिखाने के लिए 1); AppShell इसे सुनकर टैब बदलता है
  static final ValueNotifier<int?> tabRequest = ValueNotifier<int?>(null);

  /// अभी की स्क्रीन का नाम ('' = अभी पता नहीं)
  final ValueNotifier<String> current = ValueNotifier<String>('');

  final List<Route<dynamic>> _stack = <Route<dynamic>>[];
  String _base = '';

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is PageRoute) _stack.add(route);
    _refresh();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _stack.remove(route);
    _refresh();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _stack.remove(route);
    _refresh();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (oldRoute != null) _stack.remove(oldRoute);
    if (newRoute is PageRoute) _stack.add(newRoute);
    _refresh();
  }

  void _onTab() {
    if (_base == 'AppShell') _publish();
  }

  void _publish() {
    var name = _base;
    if (name == 'AppShell') {
      final i = shellTab.value;
      name = (i >= 0 && i < _tabScreens.length) ? _tabScreens[i] : 'HomeScreen';
    }
    if (current.value != name) current.value = name;
  }

  void _refresh() {
    WidgetsBinding.instance.addPostFrameCallback((_) => _resolve(0));
  }

  void _resolve(int attempt) {
    if (_stack.isEmpty) return;
    final route = _stack.last;
    String? found;
    try {
      final ctx = route is ModalRoute ? route.subtreeContext : null;
      if (ctx != null && ctx.mounted) found = _find(ctx);
    } catch (_) {
      found = null;
    }
    if (found == null && attempt < 3) {
      Future<void>.delayed(
          const Duration(milliseconds: 300), () => _resolve(attempt + 1));
      return;
    }
    _base = found ?? 'unknown';
    _publish();
  }

  /// पेज के widget-tree में ऊपर से नीचे (level-by-level) पहली जानी-पहचानी स्क्रीन
  String? _find(BuildContext root) {
    final queue = <Element>[];
    root.visitChildElements(queue.add);
    var i = 0;
    while (i < queue.length && i < 6000) {
      final e = queue[i++];
      final name = e.widget.runtimeType.toString();
      if (_probe.contains(name)) return name;
      e.visitChildren(queue.add);
    }
    return null;
  }
}
