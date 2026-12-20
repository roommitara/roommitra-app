import 'package:flutter/material.dart';

import 'data.dart';
import 'theme.dart';

/// सुविधाओं के टिक-चिप्स (फ़िल्टर और "लिस्टिंग बदलें" में इस्तेमाल)।
/// [selected] सेट को सीधे बदलता है और फिर [onChanged] बुलाता है (वहाँ setState कर दें)।
class FacilityChips extends StatelessWidget {
  final List<Amenity> options;
  final Set<String> selected;
  final VoidCallback onChanged;

  const FacilityChips({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: options.map((a) {
        final on = selected.contains(a.id);
        return FilterChip(
          avatar: Icon(a.icon,
              size: 18, color: on ? Colors.white : AppColors.primary),
          label: Text(a.label),
          selected: on,
          selectedColor: AppColors.primary,
          backgroundColor: AppColors.tint,
          checkmarkColor: Colors.white,
          labelStyle: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: on ? Colors.white : AppColors.primary,
          ),
          side: BorderSide(color: on ? AppColors.primary : AppColors.border),
          onSelected: (v) {
            if (v) {
              selected.add(a.id);
            } else {
              selected.remove(a.id);
            }
            onChanged();
          },
        );
      }).toList(),
    );
  }
}
