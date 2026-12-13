import 'package:flutter/material.dart';

/// Rounded, bordered card used to group rows on the settings panels.
///
/// It is a [Material], not a coloured Container, so the ListTile /
/// SwitchListTile rows inside it can paint their tap ripple on it.
class SettingsCard extends StatelessWidget {
  const SettingsCard({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Material(
      color: t.cardColor,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: t.dividerColor),
      ),
      child: child,
    );
  }
}
