import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'data.dart' show showMsg;
import 'login_screen.dart';
import 'strings.dart';
import 'theme.dart';

/// "खाता हटाएँ": पहले साफ़ चेतावनी और हाँ, फिर सर्वर फ़ंक्शन `delete-my-account`
/// खाता, लिस्टिंग, फोटो, पसंदीदा, अलर्ट वगैरह हमेशा के लिए हटा देता है।
/// (Play Store का नियम: ऐप के अंदर से खाता हटाने का रास्ता होना चाहिए।)
Future<void> confirmAndDeleteAccount(BuildContext context) async {
  final db = Supabase.instance.client;
  if (db.auth.currentUser == null) {
    showMsg(context, t('पहले लॉगिन करें', 'Please log in first'));
    return;
  }

  final ok = await showDialog<bool>(
    context: context,
    builder: (_) => const _DeleteAccountDialog(),
  );
  if (ok != true || !context.mounted) return;

  // await के बाद context इस्तेमाल न करना पड़े, इसलिए पहले ही पकड़ लो
  final nav = Navigator.of(context, rootNavigator: true);
  final messenger = ScaffoldMessenger.of(context);

  // काम चलते समय "इंतज़ार" बॉक्स (इसे बीच में बंद नहीं किया जा सकता)
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => PopScope(
      canPop: false,
      child: AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        content: Row(
          children: [
            const SizedBox(
              width: 26,
              height: 26,
              child: CircularProgressIndicator(strokeWidth: 3),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                t('खाता हटाया जा रहा है…', 'Deleting your account…'),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  String? problem;
  try {
    await db.functions.invoke('delete-my-account', body: {'confirm': true});
  } catch (e) {
    final s = e.toString();
    if (s.contains('admin_account')) {
      problem = t(
        'यह एडमिन खाता है, इसे यहाँ से नहीं हटाया जा सकता। roommitara@gmail.com पर लिखें।',
        'This is an admin account and cannot be deleted here. Please write to roommitara@gmail.com.',
      );
    } else if (s.contains('not_signed_in') || s.contains('401')) {
      problem = t(
        'लॉगिन पुराना हो गया है। फिर से लॉगिन करके कोशिश करें।',
        'Your login has expired. Please log in again and retry.',
      );
    } else {
      problem = t(
        'खाता हटाने में दिक्कत आई। इंटरनेट देखकर फिर कोशिश करें, या roommitara@gmail.com पर लिखें।',
        'Could not delete the account. Check your internet and try again, or write to roommitara@gmail.com.',
      );
    }
  }

  // इंतज़ार वाला बॉक्स बंद करो
  if (nav.mounted) nav.pop();

  if (problem != null) {
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(content: Text(problem), duration: const Duration(seconds: 6)),
    );
    return;
  }

  // खाता सर्वर पर हट चुका है, अब इस फोन का लॉगिन भी साफ़ करो
  try {
    await db.auth.signOut(scope: SignOutScope.local);
  } catch (_) {
    // यहाँ दिक्कत हो तो भी आगे बढ़ो
  }
  if (!nav.mounted) return;

  nav.pushAndRemoveUntil(
    MaterialPageRoute<void>(builder: (_) => const LoginScreen()),
    (route) => false,
  );
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      content: Text(
        t('आपका खाता और डेटा हटा दिया गया है।',
            'Your account and data have been deleted.'),
      ),
      duration: const Duration(seconds: 5),
    ),
  );
}

class _DeleteAccountDialog extends StatefulWidget {
  const _DeleteAccountDialog();

  @override
  State<_DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<_DeleteAccountDialog> {
  bool _agree = false;

  @override
  Widget build(BuildContext context) {
    final points = <String>[
      t('आपकी प्रोफ़ाइल और लॉगिन खाता', 'Your profile and login account'),
      t('आपकी सभी कमरे की लिस्टिंग और उनकी फोटो',
          'All your room listings and their photos'),
      t('आपके पसंदीदा, अलर्ट और नोटिफिकेशन',
          'Your favourites, alerts and notifications'),
    ];

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: Row(
        children: [
          Icon(Icons.warning_amber_rounded, color: AppColors.danger),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              t('खाता हमेशा के लिए हटाएँ?', 'Delete account forever?'),
            ),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              t('नीचे की सब चीज़ें हट जाएँगी और वापस नहीं आएँगी:',
                  'Everything below will be removed and cannot be recovered:'),
              style: const TextStyle(height: 1.4),
            ),
            const SizedBox(height: 8),
            for (final p in points)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('•  '),
                    Expanded(child: Text(p, style: const TextStyle(height: 1.35))),
                  ],
                ),
              ),
            const SizedBox(height: 6),
            CheckboxListTile(
              value: _agree,
              onChanged: (v) => setState(() => _agree = v ?? false),
              controlAffinity: ListTileControlAffinity.leading,
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text(
                t('मैं समझता/समझती हूँ कि यह वापस नहीं हो सकता',
                    'I understand this cannot be undone'),
                style: const TextStyle(fontSize: 13.5, height: 1.3),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(t('रद्द करें', 'Cancel')),
        ),
        TextButton(
          onPressed: _agree ? () => Navigator.of(context).pop(true) : null,
          style: TextButton.styleFrom(foregroundColor: AppColors.danger),
          child: Text(t('हमेशा के लिए हटाएँ', 'Delete forever')),
        ),
      ],
    );
  }
}
