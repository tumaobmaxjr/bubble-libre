import 'package:flutter/material.dart';

import '../theme.dart';
import 'board_icons.dart';

/// The soft search pill. [hint] is what shows ("Search", "Name or ID"); [label] is the full phrase for a screen reader.
class SearchField extends StatelessWidget {
  const SearchField({super.key, required this.hint, this.height = 46, this.label, this.controller, this.onChanged, this.autofocus = false});

  final String hint;
  final double height;
  final String? label;
  final TextEditingController? controller;
  final ValueChanged<String>? onChanged;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    // Drawn [height] high, but the field itself is 48 so the tap target is.
    return SizedBox(
      height: height < 48 ? 48 : height,
      child: Stack(alignment: Alignment.center, children: [
        Container(height: height, decoration: BoxDecoration(color: p.soft, borderRadius: BorderRadius.circular(999))),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: height > 40 ? 16 : 14),
          child: Row(spacing: height > 40 ? 10 : 8, children: [
            BoardIcons.search(size: height > 40 ? 18 : 17, color: p.muted),
            Expanded(
              child: Semantics(
                label: label ?? hint,
                textField: true,
                child: TextField(
                  controller: controller,
                  autofocus: autofocus,
                  onChanged: onChanged,
                  style: sheetText(15, color: p.ink),
                  textAlignVertical: TextAlignVertical.center,
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: hint,
                    hintStyle: sheetText(15, color: p.muted),
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    isCollapsed: true,
                    // 14 above and below make the field itself 48 high, so the tap target is
                    contentPadding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
              ),
            ),
          ]),
        ),
      ]),
    );
  }
}
