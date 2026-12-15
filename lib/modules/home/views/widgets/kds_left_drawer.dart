import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:yogo_kds/providers/auth_provider.dart';
import 'package:yogo_kds/routes/app_routes.dart';
import '../../../../providers/home_provider.dart';
import '../../../../data/repositories/order_repo.dart';
import '../../../../shared/services/socket_service.dart';

class KdsLeftDrawer extends ConsumerWidget {
  const KdsLeftDrawer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context);
    final expanded = ref.watch(drawerExpandedProvider);

    final ordersState = ref.watch(visibleOrdersProvider);
    final openCount = ordersState.open.length;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      width: expanded ? 130 : 56,
      decoration: BoxDecoration(
        color: t.colorScheme.surface,
        border: Border(right: BorderSide(color: t.dividerColor)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final showLabel = constraints.maxWidth > 90;
          return Column(
            children: [
              InkWell(
                onTap: () =>
                    ref.read(drawerExpandedProvider.notifier).state = !expanded,
                child: SizedBox(
                  height: 56,
                  width: double.infinity,
                  child: Center(
                    child: AnimatedRotation(
                      turns: expanded ? 0.5 : 0,
                      duration: const Duration(milliseconds: 220),
                      child: Icon(
                        Icons.chevron_right_rounded,
                        color: t.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ),
              Divider(height: 1, color: t.dividerColor),
              Expanded(
                child: ListView(
                  padding: EdgeInsets.zero,
                  children: [
                    _DrawerItem(
                      label: 'OPEN',
                      showLabel: showLabel,
                      badge: openCount,
                      onTap: () {},
                    ),
                    Divider(height: 1, color: t.dividerColor),
                    _DrawerItem(
                      icon: ref.watch(showSummaryProvider)
                          ? Icons.visibility_off_outlined
                          : Icons.list_alt_rounded,
                      label: ref.watch(showSummaryProvider)
                          ? 'HIDE\nSUMMARY'
                          : 'SHOW\nSUMMARY',
                      showLabel: showLabel,
                      onTap: () =>
                          ref.read(showSummaryProvider.notifier).state = !ref
                              .read(showSummaryProvider),
                    ),
                    Divider(height: 1, color: t.dividerColor),
                    _DrawerItem(
                      icon: Icons.history_rounded,
                      label: 'RECALL',
                      showLabel: showLabel,
                      onTap: () =>
                          ref.read(showRecallDialogProvider.notifier).state =
                              true,
                    ),
                    Divider(height: 1, color: t.dividerColor),
                    _DrawerItem(
                      icon: Icons.refresh_rounded,
                      label: 'REFRESH',
                      showLabel: showLabel,
                      onTap: () => ref.read(ordersProvider.notifier).loadAll(),
                    ),
                    _DrawerItem(
                      icon: Icons.settings_outlined,
                      label: 'SETTINGS',
                      showLabel: showLabel,
                      onTap: () => context.go(AppRoutes.settings),
                    ),
                    Divider(height: 1, color: t.dividerColor),
                    _DrawerItem(
                      icon: Icons.logout_rounded,
                      label: 'LOGOUT',
                      showLabel: showLabel,
                      onTap: () => _logoutFlow(context, ref),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  // ── Logout / Unpair flow ────────────────────────────────────
  Future<void> _logoutFlow(BuildContext context, WidgetRef ref) async {
    // confirm (unpair destructive)
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Logout / Unpair'),
        content: const Text(
          'This will unpair this screen. You will need a pairing code to set it up again. Continue?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text(
              'Cancel',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 20),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              'Logout',
              style: TextStyle(
                color: Theme.of(ctx).colorScheme.error,
                fontWeight: FontWeight.w700,
                fontSize: 20,
              ),
            ),
          ),
        ],
      ),
    );
    if (yes != true) return;

    // 1) backend unpair — device INACTIVE (logout continues even if it fails)
    try {
      await ordersRepository.unpairDevice();
    } catch (e) {
      debugPrint('unpair failed (still logging out locally): $e');
    }

    // 2) close the socket
    SocketService.instance.disconnect();

    // 3) local auth clear (your existing provider logic)
    await ref.read(authProvider.notifier).logout();

    // 4) pairing screen e
    if (context.mounted) context.go(AppRoutes.pairing);
  }
}

class _DrawerItem extends StatelessWidget {
  const _DrawerItem({
    this.icon,
    required this.label,
    required this.showLabel,
    required this.onTap,
    this.badge = 0,
  });

  final IconData? icon;
  final String label;
  final bool showLabel;
  final VoidCallback onTap;
  final int badge;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);

    final iconWidget = SizedBox(
      width: 28,
      height: 28,
      child: Stack(
        children: [
          Positioned(
            top: 3,
            left: 3,
            child: Icon(icon, size: 22, color: t.colorScheme.onSurfaceVariant),
          ),
          if (badge > 0)
            Positioned(
              top: 0,
              right: 0,
              child: Text(
                '$badge',
                style: const TextStyle(
                  fontSize: 25,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
        ],
      ),
    );

    return InkWell(
      onTap: onTap,
      child: SizedBox(
        height: 80,
        width: double.infinity,
        child: showLabel
            ? Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Column(
                  children: [
                    iconWidget,
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        label,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: t.colorScheme.onSurface,
                          letterSpacing: 0.5,
                          height: 1.2,
                        ),
                      ),
                    ),
                  ],
                ),
              )
            : Center(child: iconWidget),
      ),
    );
  }
}
