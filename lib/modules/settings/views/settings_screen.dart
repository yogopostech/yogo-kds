import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:yogo_kds/modules/home/views/widgets/fonts_colors_panel.dart';
import 'package:yogo_kds/modules/settings/widgets/display_mode_panel.dart';
import 'package:yogo_kds/modules/settings/widgets/genaral_panel.dart';
import 'package:yogo_kds/modules/settings/widgets/routing_panel.dart';
import 'package:yogo_kds/modules/settings/widgets/transition_time_panel.dart';
import 'package:yogo_kds/routes/app_routes.dart';
import '../../../providers/settings_provider.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  static const _menuItems = [
    (Icons.settings_outlined, 'General', 0),
    (Icons.desktop_windows_outlined, 'Display Modes', 1),
    (Icons.alt_route_rounded, 'Routing', 2),
    (Icons.timer_outlined, 'Transition Times', 3),
    (Icons.text_fields_outlined, 'Fonts & Colors', 4),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(settingsMenuProvider.notifier).state = 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final selected = ref.watch(settingsMenuProvider);

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go(AppRoutes.home),
        ),
        title: const Text('Settings'),
      ),
      body: SafeArea(
        child: Row(
          children: [
            // ══ Layer 1 — menu list ═══════════════════════════
            Container(
              width: 280,
              decoration: BoxDecoration(
                border: Border(right: BorderSide(color: t.dividerColor)),
              ),
              child: ListView.builder(
                padding: const EdgeInsets.symmetric(vertical: 8),
                itemCount: _menuItems.length,
                itemBuilder: (_, i) {
                  final (icon, label, index) = _menuItems[i];
                  final isSelected = selected == index;
                  return InkWell(
                    onTap: () =>
                        ref.read(settingsMenuProvider.notifier).state = index,
                    child: Container(
                      margin: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 2,
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 14,
                      ),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? t.colorScheme.primary
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            icon,
                            size: 22,
                            color: isSelected
                                ? Colors.white
                                : t.colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 14),
                          Text(
                            label,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: isSelected
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: isSelected
                                  ? Colors.white
                                  : t.colorScheme.onSurface,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),

            // ══ Layer 2 — selected content ════════════════════
            Expanded(child: _buildContent(selected)),
          ],
        ),
      ),
    );
  }

Widget _buildContent(int selected) {
  switch (selected) {
    case 0:
      return const GeneralPanel();
    case 1:
      return const DisplayModesPanel();
    case 2:
      return const RoutingPanel();
    case 3:
      return const TransitionTimesPanel();   // ← was OrdersPanel
    case 4:
      return const FontsColorsPanel();       // ← was TransitionTimesPanel
    default:
      return const Center(
        child: Text('Coming soon', style: TextStyle(fontSize: 16)),
      );
  }
}
}
