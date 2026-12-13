import 'package:flutter/material.dart';
import 'package:yogo_kds/modules/settings/widgets/settings_card.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../providers/settings_provider.dart';

class RoutingPanel extends ConsumerStatefulWidget {
  const RoutingPanel({super.key});

  @override
  ConsumerState<RoutingPanel> createState() => _RoutingPanelState();
}

class _RoutingPanelState extends ConsumerState<RoutingPanel> {
  @override
  void initState() {
    super.initState();
    // refresh the item type list each time the panel opens
    Future.microtask(
      () => ref.read(routingProvider.notifier).loadItemTypes(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final routing = ref.watch(routingProvider);
    final notifier = ref.read(routingProvider.notifier);

    final itemTypes = routing.itemTypes;
    final offCount = routing.hiddenItemTypeCount;

    return Column(
      children: [
        // ── Header ─────────────────────────────────────────
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 18),
          child: Text(
            'Routing',
            style: t.textTheme.headlineMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
        Divider(height: 1, color: t.dividerColor),

        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              // ── Explanation ──────────────────────────────
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: t.colorScheme.primary.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.info_outline,
                        size: 20, color: t.colorScheme.primary),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'By default this screen displays all orders it receives. '
                        'Turn off a source or item type below to hide those items from this screen.',
                        style: t.textTheme.bodyMedium?.copyWith(fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // ── Ordering sources ─────────────────────────
            const  _SectionLabel('ORDERING SOURCES'),
              SettingsCard(
                child: Column(
                  children: List.generate(routing.sources.length, (i) {
                    final source = routing.sources.keys.elementAt(i);
                    final isLast = i == routing.sources.length - 1;
                    return Column(
                      children: [
                        SwitchListTile(
                          title: Text(source),
                          value: routing.isSourceOn(source),
                          onChanged: (_) => ref
                              .read(routingProvider.notifier)
                              .toggleSource(source),
                        ),
                        if (!isLast)
                          Divider(height: 1, color: t.dividerColor),
                      ],
                    );
                  }),
                ),
              ),
              const SizedBox(height: 28),

              // ── Item types header + bulk actions ─────────
              Row(
                children: [
                  const Expanded(child: _SectionLabel('ITEM TYPES')),
                  if (routing.isLoadingItemTypes && itemTypes.isNotEmpty)
                    const Padding(
                      padding: EdgeInsets.only(right: 8),
                      child: SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  if (itemTypes.isNotEmpty) ...[
                    TextButton(
                      onPressed: notifier.enableAllItemTypes,
                      child:
                          const Text('All on', style: TextStyle(fontSize: 12)),
                    ),
                    TextButton(
                      onPressed: notifier.disableAllItemTypes,
                      child:
                          const Text('All off', style: TextStyle(fontSize: 12)),
                    ),
                  ],
                ],
              ),
              SettingsCard(
                child: itemTypes.isEmpty
                    ? _ItemTypesPlaceholder(
                        loading: routing.isLoadingItemTypes,
                        failed: routing.itemTypesFailed,
                        onRetry: notifier.loadItemTypes,
                      )
                    : Column(
                        children: List.generate(itemTypes.length, (i) {
                          final type = itemTypes[i];
                          final isLast = i == itemTypes.length - 1;
                          return Column(
                            children: [
                              SwitchListTile(
                                title: Text(type.label),
                                value: routing.isItemTypeOn(type),
                                onChanged: (_) =>
                                    notifier.toggleItemType(type),
                              ),
                              if (!isLast)
                                Divider(height: 1, color: t.dividerColor),
                            ],
                          );
                        }),
                      ),
              ),

              // list is on screen but the refresh failed
              if (routing.itemTypesFailed && itemTypes.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 10, left: 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Could not refresh item types. Showing the last loaded list.',
                          style: t.textTheme.bodyMedium?.copyWith(
                            fontSize: 12,
                            color: t.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: notifier.loadItemTypes,
                        child: const Text(
                          'Try again',
                          style: TextStyle(fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ),

              if (offCount > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 10, left: 4),
                  child: Row(
                    children: [
                      Icon(Icons.visibility_off_outlined,
                          size: 15, color: t.colorScheme.error),
                      const SizedBox(width: 6),
                      Text(
                        '$offCount ${offCount == 1 ? "item type is" : "item types are"} hidden from this screen',
                        style: t.textTheme.bodyMedium?.copyWith(
                          fontSize: 12,
                          color: t.colorScheme.error,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

}

// ── Shown in place of the item type list: loading / failed / none ─────────────
class _ItemTypesPlaceholder extends StatelessWidget {
  const _ItemTypesPlaceholder({
    required this.loading,
    required this.failed,
    required this.onRetry,
  });

  final bool loading;
  final bool failed;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final Widget child;
    if (loading) {
      child = const SizedBox(
        width: 22,
        height: 22,
        child: CircularProgressIndicator(strokeWidth: 2),
      );
    } else {
      child = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            failed
                ? 'Could not load item types.'
                : 'No item types have been set up yet.',
            style: t.textTheme.bodyMedium?.copyWith(fontSize: 13),
          ),
          const SizedBox(height: 6),
          TextButton(
            onPressed: onRetry,
            child: Text(failed ? 'Try again' : 'Refresh'),
          ),
        ],
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Center(child: child),
    );
  }
}

// ── Section label ─────────────────────────────────────────────────────────────
class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text,
        style: t.textTheme.labelSmall?.copyWith(
          letterSpacing: 1,
          color: t.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}