import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../providers/theme_provider.dart';

class ThemeToggle extends ConsumerWidget {
  const ThemeToggle({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = ref.watch(themeModeProvider) == ThemeMode.dark;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          Icons.light_mode_outlined,
          size: 18,
          color: isDark
              ? Theme.of(context).iconTheme.color?.withValues(alpha: 0.4)
              : Theme.of(context).colorScheme.primary,
        ),
        const SizedBox(width: 6),
        Switch(
          value: isDark,
          onChanged: (_) => ref.read(themeModeProvider.notifier).toggle(),
        ),
        const SizedBox(width: 6),
        Icon(
          Icons.dark_mode_outlined,
          size: 18,
          color: isDark
              ? Theme.of(context).colorScheme.primary
              : Theme.of(context).iconTheme.color?.withValues(alpha: 0.4),
        ),
      ],
    );
  }
}