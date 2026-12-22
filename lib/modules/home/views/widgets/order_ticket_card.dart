import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:yogo_kds/providers/settings_provider.dart';
import '../../../../data/models/kds_order.dart';
import '../../../../providers/home_provider.dart';
import '../../../../shared/enums/order_enums.dart';

class OrderTicketCard extends ConsumerWidget {
  const OrderTicketCard({
    super.key,
    required this.order,
    this.dimmed = false,
    this.fullWidth = false,
  });

  final KdsOrder order;
  final bool dimmed;
  final bool fullWidth;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context);
    final isDark = t.brightness == Brightness.dark;
    final selectedId = ref.watch(selectedOrderIdProvider);
    final isSelected = selectedId == order.id;

    final readyColor = Colors.white.withValues(alpha: 0.38);
    const cardLine = Color(0x1FFFFFFF);

    final scale = ref.watch(fontSizeProvider).scale;

    final ordersSettings = ref.watch(ordersSettingsProvider);
    final strikeMods = ordersSettings.strikeIndividualModifiers;
    final itemDisplay = ordersSettings.itemDisplay;

    final displayItems = itemDisplay == ItemDisplayMode.separate
        ? order.items.expand((item) {
            return List.generate(
              item.qty,
              (_) => KdsOrderItem(
                name: item.name,
                qty: 1,
                itemType: item.itemType,
                modifiers: item.modifiers,
                variations: item.variations,
                kitchenNote: item.kitchenNote,
                isReady: item.isReady,
              ),
            );
          }).toList()
        : order.items;

    final separateMode = itemDisplay == ItemDisplayMode.separate;

    return Opacity(
      opacity: dimmed ? 0.55 : 1.0,
      child: Container(
        width: fullWidth ? null : 290,
        constraints: fullWidth ? null : const BoxConstraints(maxHeight: 560),
        margin: fullWidth ? EdgeInsets.zero : const EdgeInsets.only(right: 12),
        decoration: BoxDecoration(
          color: const Color(0xff181b20),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isSelected ? t.colorScheme.primary : cardLine,
            width: isSelected ? 2 : 1,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.07),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final pinBottom = fullWidth && constraints.maxHeight.isFinite;

            final itemsScroll = SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (int i = 0; i < displayItems.length; i++) ...[
                    _ItemBlock(
                      order: order,
                      item: displayItems[i],
                      index: i,
                      scale: scale,
                      dimmed: dimmed,
                      separateMode: separateMode,
                      strikeMods: strikeMods,
                      readyColor: readyColor,
                    ),
                    if (i != displayItems.length - 1)
                      const Divider(height: 1, thickness: 1, color: cardLine),
                  ],
                ],
              ),
            );

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: pinBottom ? MainAxisSize.max : MainAxisSize.min,
              children: [
                // ══ Header (type + token + count + time + vertical ⋮) ══
                _CardHeader(order: order, dimmed: dimmed),

                // ══ Cancelled banner (red) — only when cancelled ══
                if (order.isCancelled)
                  Container(
                    width: double.infinity,
                    color: const Color(0xffD32F2F),
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    alignment: Alignment.center,
                    child: const Text(
                      'Cancelled',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),

                const Divider(height: 1, thickness: 1, color: cardLine),

                // ══ Items ══
                pinBottom
                    ? Expanded(child: itemsScroll)
                    : Flexible(child: itemsScroll),

                // ══ Release button — hold orders only ══
                if (order.isOnHold)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                    child: _ReleaseButton(order: order),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

// ══ Card header — Clover style ════════════════════════════════════════════════
class _CardHeader extends ConsumerWidget {
  const _CardHeader({required this.order, this.dimmed = false});

  final KdsOrder order;
  final bool dimmed;
  String _formatToken(String raw) {
    final t = raw.trim().toUpperCase();
    if (t.length <= 1) return t;
    return '${t[0]} ${t.substring(1)}';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(tickProvider); // live elapsed
    final scale = ref.watch(fontSizeProvider).scale;

    final times = ref.watch(transitionTimesProvider)[order.type]!;
    final statusColors = ref.watch(statusColorsProvider);
    final mins = order.elapsed.inMinutes;

    final Color headerColor;
    if (mins < times.cautionMinutes) {
      headerColor = statusColors.onTime;
    } else if (mins < times.lateMinutes) {
      headerColor = statusColors.caution;
    } else {
      headerColor = statusColors.late;
    }

    // type + token
    final token = _formatToken(order.tokenId);
    final titleText = token.isNotEmpty
        ? '${order.type.label}  $token'
        : order.type.label;

    // total item count (quantity sum)
    final totalQty = order.items.fold<int>(0, (s, i) => s + i.qty);
    final d = order.elapsed;
    final elapsedShort =
        '${d.inMinutes.toString().padLeft(2, '0')}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
      color: headerColor,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── LEFT — info (tap to bump) ──
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: dimmed
                  ? null
                  : () {
                      ref.read(ordersProvider.notifier).bump(order.id);
                      ref.read(lastBumpedOrderProvider.notifier).state = order;
                    },
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          titleText,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 15 * scale,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.3,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 16),
                      // item count pill
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.20),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          '$totalQty',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 13 * scale,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  // line 2: elapsed time
                  Row(
                    children: [
                      Text(
                        elapsedShort,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 14 * scale,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(width: 8),
          InkWell(
            onTap: () {
              ref.read(selectedOrderIdProvider.notifier).state = order.id;
              ref.read(showActionPanelProvider.notifier).state = true;
            },
            borderRadius: BorderRadius.circular(8),
            child: Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(8),
              ),
              alignment: Alignment.center,
              child: const Icon(
                Icons.more_vert,
                color: Color(0xFF1A1A1A),
                size: 35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ══ One item block (UNCHANGED) ════════════════════════════════════════════════
class _ItemBlock extends ConsumerWidget {
  const _ItemBlock({
    required this.order,
    required this.item,
    required this.index,
    required this.scale,
    required this.dimmed,
    required this.separateMode,
    required this.strikeMods,
    required this.readyColor,
  });

  final KdsOrder order;
  final KdsOrderItem item;
  final int index;
  final double scale;
  final bool dimmed;
  final bool separateMode;
  final bool strikeMods;
  final Color readyColor;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isReady = item.isReady;
    final itemTextColor = isReady ? readyColor : Colors.white;
    final double indent = 44 * scale + 14;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Qty + name + check ──
          InkWell(
            onTap: (dimmed || separateMode)
                ? null
                : () => ref
                      .read(ordersProvider.notifier)
                      .toggleItemReadyFor(order.id, item),
            borderRadius: BorderRadius.circular(8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 30 * scale,
                  height: 30 * scale,
                  decoration: BoxDecoration(
                    color: isReady
                        ? const Color.fromARGB(255, 22, 187, 0)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isReady
                          ? const Color.fromARGB(255, 22, 187, 0)
                          : Colors.white.withValues(alpha: 0.45),
                      width: 2,
                    ),
                  ),
                  child: Icon(
                    Icons.check_rounded,
                    size: 18 * scale,
                    color: isReady
                        ? Colors.white
                        : Colors.white.withValues(alpha: 0.6),
                  ),
                ),

                const SizedBox(width: 12),
                Container(
                  width: 30 * scale,
                  height: 30 * scale,
                  decoration: BoxDecoration(
                    color: isReady ? readyColor : Colors.white,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    '${item.qty}',
                    style: TextStyle(
                      color: isReady ? Colors.white : Colors.black,
                      fontSize: 16 * scale,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      item.name.toUpperCase(),
                      style: TextStyle(
                        fontSize: 18 * scale,
                        fontWeight: FontWeight.w800,
                        color: itemTextColor,
                        letterSpacing: 0.3,
                        decoration: isReady ? TextDecoration.lineThrough : null,
                        decorationColor: readyColor,
                        decorationThickness: 2,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // ── Variation lines ──
          ...item.variations.map((v) {
            return Padding(
              padding: EdgeInsets.only(left: indent, top: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 16 * scale,
                    height: 3,
                    margin: EdgeInsets.only(top: 8 * scale, right: 8),
                    decoration: BoxDecoration(
                      color: itemTextColor,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      v.name.toUpperCase(),
                      style: TextStyle(
                        fontSize: 15 * scale,
                        fontWeight: FontWeight.w500,
                        color: itemTextColor,
                        decoration: isReady ? TextDecoration.lineThrough : null,
                        decorationColor: readyColor,
                        decorationThickness: 2,
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),

          // ── Modifier chips (onTap commented — individual modifier off) ──
          if (item.modifiers.isNotEmpty)
            Padding(
              padding: EdgeInsets.only(left: indent, top: 10),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: List.generate(item.modifiers.length, (mi) {
                  final mod = item.modifiers[mi];
                  final modReady = mod.isReady;
                  final chipColor = modReady ? readyColor : itemTextColor;
                  return InkWell(
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.18),
                          width: 1,
                        ),
                      ),
                      child: Text(
                        mod.name,
                        style: TextStyle(
                          color: chipColor,
                          fontSize: 15 * scale,
                          fontWeight: FontWeight.w500,
                          decoration: modReady
                              ? TextDecoration.lineThrough
                              : null,
                          decorationColor: readyColor,
                          decorationThickness: 2,
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ),

          // ── NOTE box (amber) ──
          if (item.kitchenNote.isNotEmpty)
            Padding(
              padding: EdgeInsets.only(left: indent, top: 10),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                decoration: BoxDecoration(
                  color: const Color(0xFF4A3A12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: 'NOTE:  ',
                        style: TextStyle(
                          color: const Color(0xFFD9A441),
                          fontSize: 10 * scale,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.0,
                        ),
                      ),
                      TextSpan(
                        text: item.kitchenNote,
                        style: TextStyle(
                          color: const Color(0xFFE9C877),
                          fontSize: 13 * scale,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ══ Release button (UNCHANGED) ════════════════════════════════════════════════
class _ReleaseButton extends ConsumerWidget {
  const _ReleaseButton({required this.order});

  final KdsOrder order;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(tickProvider);
    final scale = ref.watch(fontSizeProvider).scale;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(
            'Releases in ${order.holdRemainingLabel}',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 15 * scale,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
        ),
        SizedBox(
          height: 50,
          child: ElevatedButton.icon(
            onPressed: () =>
                ref.read(ordersProvider.notifier).release(order.id),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.blue,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
              padding: const EdgeInsets.symmetric(vertical: 8),
            ),
            icon: const Icon(Icons.play_arrow_rounded, size: 18),
            label: const Text(
              'Release',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
          ),
        ),
      ],
    );
  }
}
