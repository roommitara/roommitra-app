import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data.dart' show Filters, appState, searchPreset;
import '../push_service.dart' show rootNavigatorKey;
import '../strings.dart';
import '../theme.dart';
import 'ai_guide_chat.dart';
import 'ai_guide_audio.dart';
import 'screen_tracker.dart';

/// हर स्क्रीन के ऊपर तैरने वाला "Mitra AI" बटन (उँगली से कहीं भी खिसका सकते हैं)।
/// MaterialApp के builder में Navigator के ऊपर लगता है।
class AiGuideOverlay extends StatefulWidget {
  const AiGuideOverlay({super.key});

  @override
  State<AiGuideOverlay> createState() => _AiGuideOverlayState();
}

class _AiGuideOverlayState extends State<AiGuideOverlay> {
  static const double _w = 62;
  static const double _h = 76;
  static const double _gap = 8;

  Offset? _pos; // बटन का ऊपर-बायाँ कोना
  bool _chatOpen = false;
  StreamSubscription<AuthState>? _authSub;

  @override
  void initState() {
    super.initState();
    try {
      _authSub = Supabase.instance.client.auth.onAuthStateChange.listen((_) {
        if (mounted) setState(() {});
      });
    } catch (_) {}
  }

  @override
  void dispose() {
    _authSub?.cancel();
    super.dispose();
  }

  bool _loggedIn() {
    try {
      return Supabase.instance.client.auth.currentSession != null;
    } catch (_) {
      return false;
    }
  }

  Future<void> _open() async {
    final ctx = rootNavigatorKey.currentContext;
    if (ctx == null || _chatOpen) return;
    setState(() => _chatOpen = true);
    try {
      await showModalBottomSheet<void>(
        context: ctx,
        isScrollControlled: true,
        useSafeArea: true,
        enableDrag: false,
        backgroundColor: Colors.transparent,
        builder: (_) => const AiChatSheet(),
      );
    } catch (_) {
      // शीट न खुले तो बटन वापस दिखे
    } finally {
      if (mounted) setState(() => _chatOpen = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: AiScreenTracker.instance.current,
      builder: (context, screen, _) {
        final mq = MediaQuery.of(context);
        final hidden = _chatOpen ||
            screen.isEmpty ||
            kAiHiddenScreens.contains(screen) ||
            mq.viewInsets.bottom > 0 ||
            !_loggedIn();
        if (hidden) return const SizedBox.shrink();

        final size = mq.size;
        final minTop = mq.padding.top + _gap;
        var maxTop = size.height - mq.padding.bottom - _h - _gap;
        if (maxTop < minTop) maxTop = minTop;
        var maxLeft = size.width - _w - _gap;
        if (maxLeft < _gap) maxLeft = _gap;
        final start = _pos ?? Offset(maxLeft, size.height * 0.55);
        final left = start.dx.clamp(_gap, maxLeft).toDouble();
        final top = start.dy.clamp(minTop, maxTop).toDouble();

        return Stack(
          children: [
            Positioned(
              left: left,
              top: top,
              child: Material(
                type: MaterialType.transparency,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _open,
                  onPanUpdate: (d) => setState(
                      () => _pos = Offset(left + d.delta.dx, top + d.delta.dy)),
                  onPanEnd: (_) {
                    // छोड़ने पर नज़दीकी किनारे से चिपक जाए
                    final p = _pos ?? Offset(left, top);
                    final snapLeft =
                        (p.dx + _w / 2) < size.width / 2 ? _gap : maxLeft;
                    setState(() => _pos = Offset(snapLeft, p.dy));
                  },
                  child: Semantics(
                    button: true,
                    label: 'Mitra AI',
                    child: SizedBox(
                      width: _w,
                      height: _h,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 54,
                            height: 54,
                            decoration: BoxDecoration(
                              color: AppColors.primary,
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 2),
                              boxShadow: const [
                                BoxShadow(
                                  color: Color(0x55000000),
                                  blurRadius: 8,
                                  offset: Offset(0, 3),
                                ),
                              ],
                            ),
                            child: const Icon(Icons.auto_awesome,
                                color: Colors.white, size: 26),
                          ),
                          const SizedBox(height: 3),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: const Color(0xCC0A0A0A),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Text(
                              'Mitra AI',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// नीचे से खुलने वाली चैट शीट
class AiChatSheet extends StatefulWidget {
  const AiChatSheet({super.key});

  @override
  State<AiChatSheet> createState() => _AiChatSheetState();
}

class _AiChatSheetState extends State<AiChatSheet> {
  final TextEditingController _input = TextEditingController();
  final ScrollController _scroll = ScrollController();
  final AiGuideChat _chat = AiGuideChat.instance;
  final AiAudio _audio = AiAudio.instance;

  /// जिस लिखे हुए विवरण को अभी "कॉपी करें" दबाया गया
  String? _copiedDesc;

  @override
  void initState() {
    super.initState();
    _chat.addListener(_onChat);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _toBottom();
      // चैट खाली (नई) हो तभी "नमस्ते, मैं Mitra हूँ" की आवाज़ बजे
      if (mounted && _chat.messages.isEmpty) _audio.play(AiAudio.greeting);
    });
  }

  @override
  void dispose() {
    _chat.removeListener(_onChat);
    _input.dispose();
    _scroll.dispose();
    // शीट बंद होते ही आवाज़ भी बंद (पेड़ पूरी तरह हटने के बाद)
    scheduleMicrotask(_audio.stop);
    super.dispose();
  }

  void _onChat() {
    if (!mounted) return;
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) => _toBottom());
  }

  void _toBottom() {
    if (!mounted || !_scroll.hasClients) return;
    _scroll.animateTo(
      _scroll.position.maxScrollExtent,
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
    );
  }

  String _screen() {
    final s = AiScreenTracker.instance.current.value;
    return s.isEmpty ? 'unknown' : s;
  }

  /// जिन तय सवालों का रिकॉर्ड किया हुआ जवाब है (हिंदी/English दोनों नाम)
  String? _audioFor(String question) {
    // हर सवाल का हिंदी और अंग्रेज़ी पाठ (जैसा _chips में लिखा है) और उसकी रिकॉर्डिंग
    const answers = <List<String>>[
      ['रूम कैसे अपलोड करूँ?', 'How do I upload a room?', AiAudio.qUpload],
      ['यह स्क्रीन क्या करती है?', 'What does this screen do?', AiAudio.qScreen],
      ['रूम कैसे खोजूँ?', 'How do I search for a room?', AiAudio.qSearch],
      ['कौन सी जानकारी ज़रूरी है?', 'What details are required?', AiAudio.qInfo],
      ['मालिक से कैसे बात करूँ?', 'How do I contact the owner?', AiAudio.qOwner],
      ['इस रूम की शिकायत कैसे करूँ?', 'How do I report this room?', AiAudio.qReport],
      ['मेरा रूम किराये पर लग गया, क्या करूँ?', 'My room is rented, what should I do?', AiAudio.qRented],
      ['रूम का समय कैसे बढ़ाऊँ?', 'How do I extend my room listing?', AiAudio.qExtend],
      ['रूममेट कैसे खोजूँ?', 'How do I find a roommate?', AiAudio.qRoommate],
    ];
    for (final a in answers) {
      if (question == a[0] || question == a[1]) return a[2];
    }
    return null;
  }

  /// सवाल-बटन दबा: रिकॉर्डिंग हो तो वही बजाओ, वरना AI से पूछो
  void _onChip(String question) {
    final a = _audioFor(question);
    if (a == null) {
      _send(question);
      return;
    }
    if (_chat.sending) return;
    _audio.stop();
    _chat.addLocalAnswer(
      question,
      t('इस सवाल का जवाब आवाज़ में बज रहा है। रोकने या फिर से सुनने के लिए नीचे का बटन दबाएँ।',
          'The answer to this question is playing as voice. Use the button below to stop or listen again.'),
      a,
    );
    _audio.play(a);
  }

  void _send([String? preset]) {
    final text = (preset ?? _input.text).trim();
    if (text.isEmpty || _chat.sending) return;
    _input.clear();
    _audio.stop();
    _chat.send(text, _screen());
  }

  /// अभी की स्क्रीन के हिसाब से तुरंत पूछने वाले सवाल
  List<String> _chips(String screen) {
    switch (screen) {
      case 'AddListingScreen':
      case 'LocationPickerScreen':
        return [
          t('रूम कैसे अपलोड करूँ?', 'How do I upload a room?'),
          t('कौन सी जानकारी ज़रूरी है?', 'What details are required?'),
          t('मेरे रूम का विवरण लिख दो', 'Write my room description'),
        ];
      case 'DetailScreen':
        return [
          t('मालिक से कैसे बात करूँ?', 'How do I contact the owner?'),
          t('इस रूम की शिकायत कैसे करूँ?', 'How do I report this room?'),
        ];
      case 'ProfileScreen':
      case 'MyListingsScreen':
      case 'EditRealListingScreen':
        return [
          t('मेरा रूम किराये पर लग गया, क्या करूँ?',
              'My room is rented, what should I do?'),
          t('रूम का समय कैसे बढ़ाऊँ?', 'How do I extend my room listing?'),
          t('मेरे रूम की मियाद बढ़ा दो', 'Extend my room for 15 days'),
        ];
      case 'SearchScreen':
        return [
          t('रूम कैसे अपलोड करूँ?', 'How do I upload a room?'),
          t('यह स्क्रीन क्या करती है?', 'What does this screen do?'),
          t('रूम कैसे खोजूँ?', 'How do I search for a room?'),
          t('5000 तक का सिंगल रूम दिखाओ', 'Show single rooms up to ₹5000'),
        ];
      case 'RoommatesScreen':
      case 'RoommateFormScreen':
      case 'RoommateDetailScreen':
        return [
          t('रूममेट कैसे खोजूँ?', 'How do I find a roommate?'),
          t('अपनी रूममेट प्रोफाइल कैसे बनाऊँ?',
              'How do I make my roommate profile?'),
        ];
      default:
        return [
          t('रूम कैसे अपलोड करूँ?', 'How do I upload a room?'),
          t('यह स्क्रीन क्या करती है?', 'What does this screen do?'),
          t('रूम कैसे खोजूँ?', 'How do I search for a room?'),
        ];
    }
  }

  Widget _bubble(AiMsg m, double maxW, {String? audio}) {
    final Color bg;
    final Color fg;
    BoxBorder? border;
    if (m.fromUser) {
      bg = AppColors.primary;
      fg = Colors.white;
    } else if (m.isError) {
      bg = AppColors.tintLight;
      fg = AppColors.danger;
      border = Border.all(color: AppColors.danger.withOpacity(0.5));
    } else {
      bg = AppColors.tint;
      fg = AppColors.text;
    }
    return Align(
      alignment: m.fromUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(maxWidth: maxW),
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: bg,
          border: border,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              m.text,
              style: TextStyle(color: fg, fontSize: 15, height: 1.35),
            ),
            if (m.proposal != null) _proposalCard(m.proposal!),
            if (m.description != null) _descCard(m.description!),
            if (m.search != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: FilledButton.icon(
                  onPressed: () => _openSearch(m.search!),
                  icon: const Icon(Icons.search, size: 18),
                  label: Text(t('खोज दिखाओ', 'Show results')),
                ),
              ),
            if (audio != null)
              ValueListenableBuilder<String?>(
                valueListenable: _audio.playing,
                builder: (context, current, _) {
                  final on = current == audio;
                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => on ? _audio.stop() : _audio.play(audio),
                    child: Padding(
                      padding: const EdgeInsets.only(top: 6, bottom: 2),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                              on
                                  ? Icons.stop_circle_outlined
                                  : Icons.volume_up_rounded,
                              size: 20,
                              color: AppColors.primary),
                          const SizedBox(width: 4),
                          Text(
                            on
                                ? t('रोकें', 'Stop')
                                : t('फिर से सुनें', 'Listen again'),
                            style: TextStyle(
                                color: AppColors.primary,
                                fontSize: 13,
                                fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  /// AI का बनाया फ़िल्टर खोज स्क्रीन पर लगाओ (वही तरीका जो होम की श्रेणी टाइल इस्तेमाल करती हैं)
  void _openSearch(AiSearch s) {
    final f = Filters(
      minPrice: s.minRent ?? 1000,
      maxPrice: s.maxRent ?? 25000,
      rooms: s.rooms ?? 0,
      kind: s.kind,
    );
    if (s.city != null) appState.setCity(s.city!);
    searchPreset.value = f;
    // चैट बंद करो और सबसे पहली स्क्रीन (AppShell) तक लौटकर खोज टैब खोलो
    rootNavigatorKey.currentState?.popUntil((r) => r.isFirst);
    AiScreenTracker.tabRequest.value = 1;
  }

  /// AI का लिखा विवरण, "कॉपी करें" बटन के साथ (यूज़र देखकर खुद Add Room में चिपकाएगा)
  Widget _descCard(String d) {
    final copied = _copiedDesc == d;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SelectableText(
            d,
            style: TextStyle(color: AppColors.text, fontSize: 14.5, height: 1.4),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: d));
              if (mounted) setState(() => _copiedDesc = d);
            },
            icon: Icon(copied ? Icons.check : Icons.copy, size: 18),
            label: Text(copied ? t('कॉपी हो गया', 'Copied') : t('कॉपी करें', 'Copy')),
          ),
        ],
      ),
    );
  }

  /// "हाँ … / नहीं" कार्ड: काम तभी होता है जब "हाँ" दबे
  Widget _proposalCard(AiProposal p) {
    switch (p.state) {
      case AiProposalState.pending:
        final yes = p.action == AiAction.extend
            ? t('हाँ, बढ़ाओ', 'Yes, extend')
            : p.action == AiAction.relist
                ? t('हाँ, फिर से लिस्ट करो', 'Yes, list again')
                : t('हाँ, छिपाओ', 'Yes, hide it');
        return Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              FilledButton(
                onPressed: () => _chat.confirmAction(p),
                child: Text(yes),
              ),
              OutlinedButton(
                onPressed: () => _chat.cancelAction(p),
                child: Text(t('नहीं', 'No')),
              ),
            ],
          ),
        );
      case AiProposalState.working:
        return Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: AppColors.primary),
              ),
              const SizedBox(width: 8),
              Text(t('हो रहा है…', 'Working…'),
                  style: TextStyle(color: AppColors.muted, fontSize: 13)),
            ],
          ),
        );
      case AiProposalState.done:
        return _proposalNote(t('हो गया', 'Done'), Icons.check_circle);
      case AiProposalState.cancelled:
        return _proposalNote(t('रद्द किया', 'Cancelled'), Icons.cancel_outlined);
      case AiProposalState.error:
        return _proposalNote(t('नहीं हो सका', 'Could not do it'), Icons.error_outline);
    }
  }

  Widget _proposalNote(String text, IconData icon) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18, color: AppColors.muted),
          const SizedBox(width: 6),
          Text(text,
              style: TextStyle(
                  color: AppColors.muted,
                  fontSize: 13,
                  fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }

  Widget _typing() {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: AppColors.tint,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(
                  strokeWidth: 2, color: AppColors.primary),
            ),
            const SizedBox(width: 8),
            Text(
              t('सोच रहा हूँ…', 'Thinking…'),
              style: TextStyle(color: AppColors.muted, fontSize: 14),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final maxBubble = mq.size.width * 0.82;
    return ValueListenableBuilder<String>(
      valueListenable: AppLang.notifier,
      builder: (context, _, __) {
        final msgs = _chat.messages;
        final extra = _chat.sending ? 1 : 0;
        return Padding(
          padding: EdgeInsets.only(bottom: mq.viewInsets.bottom),
          child: FractionallySizedBox(
            heightFactor: 0.85,
            child: Container(
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(20)),
              ),
              child: Column(
                children: [
                  // हेडर
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 6, 6),
                    child: Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: AppColors.primary,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.auto_awesome,
                              color: Colors.white, size: 20),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Mitra AI',
                                  style: TextStyle(
                                      color: AppColors.text,
                                      fontSize: 17,
                                      fontWeight: FontWeight.w800)),
                              Text(t('ऐप गाइड', 'App guide'),
                                  style: TextStyle(
                                      color: AppColors.muted, fontSize: 12)),
                            ],
                          ),
                        ),
                        if (msgs.isNotEmpty)
                          IconButton(
                            onPressed: _chat.sending ? null : _chat.clear,
                            icon: Icon(Icons.delete_outline,
                                color: AppColors.muted),
                          ),
                        IconButton(
                          onPressed: () => Navigator.of(context).pop(),
                          icon: Icon(Icons.close, color: AppColors.text),
                        ),
                      ],
                    ),
                  ),
                  // चेतावनी
                  Container(
                    width: double.infinity,
                    color: AppColors.tintLight,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    child: Text(
                      t('AI गलती कर सकता है। फोन नंबर, पता या कोई निजी जानकारी न लिखें।',
                          'AI can make mistakes. Do not type phone numbers, addresses or personal details.'),
                      style: TextStyle(color: AppColors.muted, fontSize: 12),
                    ),
                  ),
                  // बातचीत
                  Expanded(
                    child: ListView.builder(
                      controller: _scroll,
                      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                      itemCount: msgs.length + extra + 1,
                      itemBuilder: (context, i) {
                        if (i == 0) {
                          return _bubble(
                            AiMsg(
                                false,
                                t('नमस्ते! मैं Mitra AI हूँ। मैं बताता हूँ कि RoomMitra ऐप में कौन सा बटन क्या करता है और कोई काम कैसे करें। नीचे से सवाल चुनें या अपना सवाल लिखें।',
                                    'Hi! I am Mitra AI. I explain what each button does in RoomMitra and how to get things done. Pick a question below or type your own.')),
                            maxBubble,
                            audio: AiAudio.greeting,
                          );
                        }
                        final idx = i - 1;
                        if (idx >= msgs.length) return _typing();
                        return _bubble(msgs[idx], maxBubble,
                            audio: msgs[idx].audio);
                      },
                    ),
                  ),
                  // जल्दी पूछने वाले सवाल
                  SizedBox(
                    height: 42,
                    child: ValueListenableBuilder<String>(
                      valueListenable: AiScreenTracker.instance.current,
                      builder: (context, screen, _) {
                        final chips = _chips(screen);
                        return ListView.separated(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 4),
                          itemCount: chips.length,
                          separatorBuilder: (_, __) => const SizedBox(width: 8),
                          itemBuilder: (context, i) => ActionChip(
                            label: Text(chips[i],
                                style: TextStyle(
                                    color: AppColors.primary, fontSize: 13)),
                            backgroundColor: AppColors.tint,
                            side: BorderSide(color: AppColors.border),
                            onPressed:
                                _chat.sending ? null : () => _onChip(chips[i]),
                          ),
                        );
                      },
                    ),
                  ),
                  // लिखने की जगह
                  Padding(
                    padding: EdgeInsets.fromLTRB(12, 4, 8,
                        10.0 + (mq.viewInsets.bottom > 0 ? 0.0 : mq.padding.bottom)),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _input,
                            minLines: 1,
                            maxLines: 3,
                            maxLength: AiGuideChat.maxChars,
                            textInputAction: TextInputAction.newline,
                            style: TextStyle(color: AppColors.text),
                            decoration: InputDecoration(
                              counterText: '',
                              hintText: t('अपना सवाल लिखें…', 'Type your question…'),
                              hintStyle: TextStyle(color: AppColors.muted),
                              isDense: true,
                              filled: true,
                              fillColor: AppColors.tintLight,
                              contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 11),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(22),
                                borderSide: BorderSide(color: AppColors.border),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(22),
                                borderSide: BorderSide(color: AppColors.border),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(22),
                                borderSide:
                                    BorderSide(color: AppColors.primary),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        IconButton(
                          onPressed: _chat.sending ? null : _send,
                          icon: Icon(Icons.send_rounded,
                              color: _chat.sending
                                  ? AppColors.muted
                                  : AppColors.primary),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
