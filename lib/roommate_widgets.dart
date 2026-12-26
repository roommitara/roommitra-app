import 'package:flutter/material.dart';

import 'roommate_service.dart';
import 'strings.dart';
import 'theme.dart';

/// गोल प्रोफाइल फोटो; फोटो न हो या न खुले तो नाम का पहला अक्षर
class RoommateAvatar extends StatelessWidget {
  final String url;
  final String name;
  final double size;
  const RoommateAvatar({
    super.key,
    required this.url,
    required this.name,
    this.size = 64,
  });

  Widget _fallback() {
    final n = name.trim();
    final initial = n.isEmpty ? '?' : String.fromCharCode(n.runes.first);
    return Container(
      color: AppColors.tint,
      alignment: Alignment.center,
      child: Text(
        initial,
        style: TextStyle(
            fontSize: size * 0.42,
            fontWeight: FontWeight.w800,
            color: AppColors.primary),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ClipOval(
      child: SizedBox(
        width: size,
        height: size,
        child: url.isEmpty
            ? _fallback()
            : Image.network(
                url,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => _fallback(),
                loadingBuilder: (context, child, progress) =>
                    progress == null ? child : _fallback(),
              ),
      ),
    );
  }
}

/// छोटा गोल टैग (जैसे "कमरा चाहिए")
class RoommateTag extends StatelessWidget {
  final String text;
  final IconData? icon;
  final bool strong;
  const RoommateTag(this.text, {super.key, this.icon, this.strong = false});

  @override
  Widget build(BuildContext context) {
    final fg = strong ? Colors.white : AppColors.primaryDark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: strong ? AppColors.primary : AppColors.tint,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: fg),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: 12, fontWeight: FontWeight.w700, color: fg),
            ),
          ),
        ],
      ),
    );
  }
}

/// लिस्ट का कार्ड: फोटो, नाम, उम्र, काम, जगह, बजट
class RoommateCard extends StatelessWidget {
  final RoommateProfile profile;
  final VoidCallback onTap;
  const RoommateCard({super.key, required this.profile, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = profile;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            RoommateAvatar(url: p.photoUrl, name: p.fullName, size: 68),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          p.fullName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: AppColors.text),
                        ),
                      ),
                      Text(
                        ', ${p.age}',
                        style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: AppColors.muted),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    p.occupation,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, color: AppColors.muted),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(Icons.place_outlined,
                          size: 15, color: AppColors.primary),
                      const SizedBox(width: 3),
                      Expanded(
                        child: Text(
                          p.place,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 13, color: AppColors.text),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    roommateBudget(p.budget),
                    style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: AppColors.primaryDark),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      RoommateTag(sharingShort(p.sharingType)),
                      RoommateTag(
                        t('आना: ${roommateDate(p.moveIn)}',
                            'Move-in: ${roommateDate(p.moveIn)}'),
                        icon: Icons.event_outlined,
                      ),
                      if (p.isMine)
                        RoommateTag(t('आपकी प्रोफाइल', 'Your profile'),
                            strong: true),
                    ],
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
