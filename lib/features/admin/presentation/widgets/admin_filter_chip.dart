import 'package:flutter/material.dart';

/// Filter/Choice chip dùng chung cho toàn bộ Admin Portal (SRP).
/// Đảm bảo độ tương phản cao (WCAG AA/AAA) ở cả Light Mode lẫn Dark Mode.
class AdminFilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final ValueChanged<bool> onSelected;
  final Color selectedColor;
  final double fontSize;

  const AdminFilterChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onSelected,
    this.selectedColor = const Color(0xFFF43F5E),
    this.fontSize = 12,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final effectiveSelectedColor =
        isDark && selectedColor == const Color(0xFF0F172A)
            ? const Color(0xFFF43F5E)
            : selectedColor;

    final unselectedBg = isDark ? const Color(0xFF262A36) : const Color(0xFFF1F5F9);
    final unselectedBorder = isDark ? Colors.white24 : const Color(0xFFCBD5E1);
    final unselectedText = isDark ? const Color(0xFFE2E8F0) : const Color(0xFF1E293B);

    return ChoiceChip(
      label: Text(
        label,
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          color: selected ? Colors.white : unselectedText,
        ),
      ),
      selected: selected,
      backgroundColor: unselectedBg,
      selectedColor: effectiveSelectedColor,
      checkmarkColor: Colors.white,
      side: BorderSide(
        color: selected ? effectiveSelectedColor : unselectedBorder,
        width: 1,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
      ),
      onSelected: onSelected,
    );
  }
}
