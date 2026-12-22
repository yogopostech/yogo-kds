import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../providers/home_provider.dart';
import '../../../../shared/enums/order_enums.dart';

class KdsTabBar extends ConsumerWidget {
  const KdsTabBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context);
    final active = ref.watch(kdsTabProvider);

    // Filtered lists (order type + routing) — counts match the board
    final ordersState = ref.watch(visibleOrdersProvider);
    final openCount = ordersState.open.length;
    final holdCount = ordersState.hold.length;
    final completedCount = ordersState.completed.length;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: t.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(10),
      ),
      padding: const EdgeInsets.all(4),
      child: Row(
        children: [
          _Tab(
            label: 'Completed',
            count: completedCount,
            isActive: active == KdsTab.completed,
            onTap: () =>
                ref.read(kdsTabProvider.notifier).state = KdsTab.completed,
          ),
          _Tab(
            label: 'Open',
            count: openCount,
            isActive: active == KdsTab.open,
            onTap: () => ref.read(kdsTabProvider.notifier).state = KdsTab.open,
          ),
          _Tab(
            label: 'Hold',
            count: holdCount,
            isActive: active == KdsTab.hold,
            onTap: () => ref.read(kdsTabProvider.notifier).state = KdsTab.hold,
          ),
        ],
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({
    required this.label,
    required this.count,
    required this.isActive,
    required this.onTap,
  });

  final String label;
  final int count;
  final bool isActive;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final primary = t.colorScheme.primary;
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: isActive ? t.colorScheme.surface : Colors.transparent,
            borderRadius: BorderRadius.circular(7),
            // Transparent when inactive so the tab size never shifts
            border: Border.all(
              color: isActive ? primary : Colors.transparent,
              width: 1.5,
            ),
            boxShadow: isActive
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.08),
                      blurRadius: 4,
                      offset: const Offset(0, 1),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: isActive ? primary : t.colorScheme.onSurfaceVariant,
                ),
              ),
              if (count > 0) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: isActive
                        ? primary
                        : t.colorScheme.onSurfaceVariant.withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '$count',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: isActive
                          ? Colors.white
                          : t.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
