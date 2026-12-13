import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:yogo_kds/data/repositories/order_repo.dart';
import 'package:yogo_kds/providers/settings_provider.dart';
import 'package:yogo_kds/shared/services/error_reporter.dart';
import 'package:yogo_kds/shared/services/socket_service.dart';
import '../data/models/kds_order.dart';
import '../shared/enums/order_enums.dart';

// ── Hold dialog ──────────────────────────────────────────────
final showHoldDialogProvider = StateProvider<bool>((ref) => false);
final holdOrderIdProvider = StateProvider<String>((ref) => '');
final holdModeProvider = StateProvider<int>((ref) => 0);
final holdSelectedMinutesProvider = StateProvider<int>((ref) => 5);

// ── Tick provider — every second: elapsed time + hold/recall expiry ──
// (API poll only while the socket is down — see OrdersNotifier.onTick)
final tickProvider = StreamProvider<int>((ref) {
  return Stream.periodic(const Duration(seconds: 1), (i) {
    ref.read(ordersProvider.notifier).onTick();
    return i;
  });
});

// ── Tab ───────────────────────────────────────────────────────
final kdsTabProvider = StateProvider<KdsTab>((ref) => KdsTab.open);

// ── Drawer ────────────────────────────────────────────────────
final drawerExpandedProvider = StateProvider<bool>((ref) => false);
final showSummaryProvider = StateProvider<bool>((ref) => false);

// ── Action panel ──────────────────────────────────────────────
final selectedOrderIdProvider = StateProvider<String>((ref) => '');
final showActionPanelProvider = StateProvider<bool>((ref) => false);

// ── Recall dialog ─────────────────────────────────────────────
final showRecallDialogProvider = StateProvider<bool>((ref) => false);
final recallPageProvider = StateProvider<int>((ref) => 0);
final expandedRecallIdProvider = StateProvider<String>((ref) => '');

const recallPerPage = 10;

// ── Bump toast ────────────────────────────────────────────────
final lastBumpedOrderProvider = StateProvider<KdsOrder?>((ref) => null);

// ── Orders ────────────────────────────────────────────────────
final ordersProvider =
    StateNotifierProvider<OrdersNotifier, OrdersState>((ref) {
  return OrdersNotifier(ref);
});

// ── Item summary — LOCAL (from open orders), no API call ──
// Recomputes itself whenever order state changes (socket event / bump / ready).
// Respects the routing filter, same as the board.
final itemSummaryProvider = Provider<Map<String, int>>((ref) {
  final open = ref.watch(ordersProvider.select((s) => s.open));
  final routing = ref.watch(routingProvider);
  final summary = <String, int>{};
  for (final o in applyRouting(open, routing)) {
    if (o.isCancelled) continue;
    for (final it in o.items) {
      if (it.isReady) continue; // ready items aren't counted — delete this line to match the server
      summary[it.name] = (summary[it.name] ?? 0) + it.qty;
    }
  }
  return summary;
});

// ── Routing filter ────────────────────────────────────────────
List<KdsOrder> applyRouting(List<KdsOrder> orders, RoutingState routing) {
  final result = <KdsOrder>[];
  for (final order in orders) {
    if (!routing.isSourceOn(order.source)) continue;
    if (!routing.hasHiddenItemTypes) {
      result.add(order);
      continue;
    }
    final visibleItems = order.items
        .where((i) => routing.showsItem(i.itemType))
        .toList();
    if (visibleItems.isEmpty) continue;
    result.add(
      visibleItems.length == order.items.length
          ? order
          : order.withItems(visibleItems),
    );
  }
  return result;
}

// ── Visible orders — what the board actually shows ────────────
// Order-type visibility + routing (source / item type) applied to all three
// lists. The board, tab bar counts and drawer badge all read this, so the
// numbers always match the tickets on screen.
final visibleOrdersProvider = Provider<OrdersState>((ref) {
  final orders = ref.watch(ordersProvider);
  final visibility = ref.watch(orderTypeVisibilityProvider);
  final routing = ref.watch(routingProvider);

  List<KdsOrder> visible(List<KdsOrder> list) => applyRouting(
    list.where((o) => visibility[o.type] ?? true).toList(),
    routing,
  );

  return OrdersState(
    open: visible(orders.open),
    hold: visible(orders.hold),
    completed: visible(orders.completed),
    isLoading: orders.isLoading,
  );
});

// ── Orders state ──────────────────────────────────────────────
class OrdersState {
  final List<KdsOrder> open;
  final List<KdsOrder> hold;
  final List<KdsOrder> completed;
  final bool isLoading;

  const OrdersState({
    this.open = const [],
    this.hold = const [],
    this.completed = const [],
    this.isLoading = false,
  });

  OrdersState copyWith({
    List<KdsOrder>? open,
    List<KdsOrder>? hold,
    List<KdsOrder>? completed,
    bool? isLoading,
  }) =>
      OrdersState(
        open: open ?? this.open,
        hold: hold ?? this.hold,
        completed: completed ?? this.completed,
        isLoading: isLoading ?? this.isLoading,
      );
}

class OrdersNotifier extends StateNotifier<OrdersState> {
  OrdersNotifier(this._ref) : super(const OrdersState()) {
    loadAll();
  }

  final Ref _ref;
  int _tickCounter = 0;

  // #4 — overlap guard: only one loadAll at a time
  bool _isLoadingAll = false;

  // last successful full load — for the resync throttle
  DateTime? _lastFullLoad;
  void _refreshSummary() {}
  final Map<String, DateTime?> _removedAt = {};

  // Mongo ObjectId (24 hex) — to tell whether the payload's `order` field is an id
  static final _mongoId = RegExp(r'^[a-fA-F0-9]{24}$');

  // id → updatedAt of the last applied event — older (out-of-order) events are ignored
  final Map<String, DateTime> _lastEventAt = {};

  // whatever was applied from the socket while loadAll was running — re-applied
  // after the load so the load's stale snapshot doesn't overwrite it
  final Map<String, KdsOrder> _upsertedDuringLoad = {};
  Map<String, dynamic>? _clearedDuringLoad;

  // ── Storage Recall Time — keep only completed orders within window ──
  // Uses completedAt (= bumpedAt) and storageRecallMinutes from General settings:
  // completed orders older than the window are dropped.
  List<KdsOrder> _withinRecallWindow(List<KdsOrder> completed) {
    final minutes = _ref.read(generalSettingsProvider).storageRecallMinutes;
    if (minutes <= 0) return completed; // 0/unset → no filter
    final cutoff = DateTime.now().subtract(Duration(minutes: minutes));
    return completed.where((o) {
      final c = o.completedAt;
      return c == null || c.isAfter(cutoff); // keep the recent ones
    }).toList();
  }

  // ── Load all three tabs (parallel) ─────────────────────────
  Future<void> loadAll() async {
    if (_isLoadingAll) return; // #4 overlap guard
    _isLoadingAll = true;
    _upsertedDuringLoad.clear();
    _clearedDuringLoad = null;
    state = state.copyWith(isLoading: true);
    try {
      final results = await Future.wait([
        ordersRepository.fetchOrders(OrderTab.open),
        ordersRepository.fetchOrders(OrderTab.hold),
        ordersRepository.fetchOrders(OrderTab.completed),
      ]);
      if (!mounted) return;
      // if the socket removed it (tombstone), don't show it even if the API list has it
      bool keep(KdsOrder o) => !_removedAt.containsKey(o.id);
      state = state.copyWith(
        open: results[0].where(keep).toList(),
        hold: results[1].where(keep).toList(),
        completed: _withinRecallWindow(
          results[2].where(keep).toList(),
        ), // recall window filter
      );
      // data that arrived from the socket during the load — newer than the snapshot
      for (final o in _upsertedDuringLoad.values) {
        if (!_removedAt.containsKey(o.id)) _upsertOrder(o);
      }
      // if "orders:cleared" arrived during the load, apply it again
      final cleared = _clearedDuringLoad;
      if (cleared != null) _applyCleared(cleared);
      _lastFullLoad = DateTime.now();
    } catch (e, st) {
      debugPrint('Orders loadAll failed: $e');
      ErrorReporter.report(e, st); // #6
      // keep existing data on failure
    } finally {
      _isLoadingAll = false;
      _upsertedDuringLoad.clear();
      _clearedDuringLoad = null;
      if (mounted) state = state.copyWith(isLoading: false);
    }
  }

  List<KdsOrder> get openOrders => state.open;
  List<KdsOrder> get holdOrders => state.hold;
  List<KdsOrder> get completedOrders => state.completed;
  bool get isLoading => state.isLoading;

  /// Called on socket (re)connect (KdsRealtime.onResync).
  /// Skipped if a full load ran within the last 15s — stops the double load on
  /// app start and API spam in a reconnect loop.
  Future<void> resync() async {
    final last = _lastFullLoad;
    if (last != null &&
        DateTime.now().difference(last) < const Duration(seconds: 15)) {
      debugPrint('[ORDERS] resync skip — last full load ${DateTime.now().difference(last).inSeconds}s ago');
      return;
    }
    await loadAll();
  }

  // ── Tick — every second ────────────────────────────────────
  // Data updates come from socket events (applyOrderUpsert etc.).
  // API poll only while the socket is DOWN, every 60s (fallback).
  void onTick() {
    if (SocketService.instance.isConnected) {
      _tickCounter = 0; // no API calls while the socket is up
    } else if (++_tickCounter >= 60) {
      _tickCounter = 0;
      loadAll(); // socket down → fallback poll
    }
    _checkExpiredHoldsLocal();
    _checkExpiredRecallsLocal();
  }

  void _checkExpiredHoldsLocal() {
    final now = DateTime.now();
    final expired = state.hold
        .where((o) => o.holdUntil != null && now.isAfter(o.holdUntil!))
        .toList();
    if (expired.isEmpty) return;

    final stillHeld = state.hold
        .where((o) => !(o.holdUntil != null && now.isAfter(o.holdUntil!)))
        .toList();

    for (final o in expired) {
      o.isOnHold = false;
      o.holdUntil = null;
    }

    state = state.copyWith(
      hold: stillHeld,
      open: [...state.open, ...expired],
    );
    _refreshSummary();

    for (final o in expired) {
      ordersRepository.releaseOrder(o.id).catchError((_) => false);
    }
  }

  // Auto-removed from the completed/recall list once Storage Recall Time has passed
  void _checkExpiredRecallsLocal() {
    if (state.completed.isEmpty) return;
    final kept = _withinRecallWindow(state.completed);
    if (kept.length != state.completed.length) {
      state = state.copyWith(completed: kept);
    }
  }

  KdsOrder? _find(String id) {
    for (final o in [...state.open, ...state.hold, ...state.completed]) {
      if (o.id == id) return o;
    }
    return null;
  }

  void _touch() {
    state = state.copyWith(
      open: [...state.open],
      hold: [...state.hold],
      completed: [...state.completed],
    );
  }

  void _revertToOpen(KdsOrder order) {
    order.isCompleted = false;
    order.isOnHold = false;
    order.holdUntil = null;
    order.completedAt = null;
    state = state.copyWith(
      completed: state.completed.where((o) => o.id != order.id).toList(),
      hold: state.hold.where((o) => o.id != order.id).toList(),
      open: [order, ...state.open.where((o) => o.id != order.id)],
    );
    _refreshSummary();
  }
  List<String> _idCandidates(Map<String, dynamic> raw) {
    final out = <String>[];
    void add(dynamic v) {
      final s = v?.toString() ?? '';
      if (s.isNotEmpty && !out.contains(s)) out.add(s);
    }

    final o = raw['order'];
    if (o is Map) {
      add(o['id']);
      add(o['_id']);
    } else if (o is String && _mongoId.hasMatch(o)) {
      add(o);
    }
    add(raw['id']);
    add(raw['_id']);
    return out;
  }

  /// Order number (like J260-9845-8761) — KdsOrder.orderNumber on the board
  String _orderNumberFrom(
    Map<String, dynamic> raw,
    Map<String, dynamic> json,
  ) =>
      (json['orderId'] ?? raw['orderId'])?.toString() ?? '';

  /// Socket payload → the REST /kds/orders shape (the one KdsOrder.fromJson understands).
  /// The KDS record's status/holdUntil/bumpedAt + everything else from the inner `order`.
  Map<String, dynamic> _eventOrderJson(Map<String, dynamic> raw) {
    final o = raw['order'];
    if (o is! Map) return raw; // flat (like REST) / removed payload
    final order = Map<String, dynamic>.from(o);
    final override = raw['orderTypeOverride'];
    return {
      ...order,
      'id': order['id'] ?? order['_id'], // board id = the actual order's id
      'kdsStatus': raw['status'] ?? order['kdsStatus'],
      'holdUntil': raw['holdUntil'],
      'bumpedAt': raw['bumpedAt'],
      'clearedAt': raw['clearedAt'],
      if (override != null && '$override'.isNotEmpty) 'orderType': override,
      'createdAt': order['createdAt'] ?? raw['orderCreatedAt'],
      // version = KDS record or order — whichever changed later
      'updatedAt': _laterIso(raw['updatedAt'], order['updatedAt']),
    };
  }

  String? _laterIso(dynamic a, dynamic b) {
    final x = DateTime.tryParse('${a ?? ''}');
    final y = DateTime.tryParse('${b ?? ''}');
    if (x == null) return y?.toIso8601String();
    if (y == null) return x.toIso8601String();
    return (x.isAfter(y) ? x : y).toIso8601String();
  }

  /// Finds this order on the board — first by the id candidates, otherwise by order number
  /// (the number matches only if exactly one order on the board has it, so the wrong order is never moved)
  KdsOrder? _matchOnBoard(List<String> ids, String number) {
    for (final id in ids) {
      final o = _find(id);
      if (o != null) return o;
    }
    if (number.isEmpty) return null;
    final hits = [...state.open, ...state.hold, ...state.completed]
        .where((o) => o.orderNumber == number)
        .toList();
    return hits.length == 1 ? hits.first : null;
  }

  /// updatedAt is AFTER the removal + not cancel/delete/void → can be shown again
  bool _isRevived(String id, Map<String, dynamic> json) {
    final removedAt = _removedAt[id];
    final at = DateTime.tryParse('${json['updatedAt'] ?? ''}');
    final cancelled =
        json['orderStatus']?.toString().toUpperCase() == 'CANCELLED';
    final gone = json['isDeleted'] == true || json['isVoid'] == true;
    return !cancelled &&
        !gone &&
        removedAt != null &&
        at != null &&
        at.isAfter(removedAt);
  }

  /// updatedAt older than this order's previous event → true (out-of-order)
  bool _isStaleEvent(String id, Map<String, dynamic> json) {
    final at = DateTime.tryParse('${json['updatedAt'] ?? ''}');
    if (at == null) return false;
    final last = _lastEventAt[id];
    if (last != null && at.isBefore(last)) return true;
    _lastEventAt[id] = at;
    return false;
  }

  // order:created + order:updated
  void applyOrderUpsert(Map<String, dynamic> raw) {
    final json = _eventOrderJson(raw);
    final ids = _idCandidates(raw);
    final number = _orderNumberFrom(raw, json);
    if (ids.isEmpty) {
      debugPrint('[ORDERS] upsert skip — payload has no order id: $raw');
      return;
    }

    // if it was removed under any id — bring it back only if it became active after the removal
    final removedKey =
        ids.firstWhere(_removedAt.containsKey, orElse: () => '');
    if (removedKey.isNotEmpty) {
      if (!_isRevived(removedKey, json)) {
        debugPrint('[ORDERS] upsert skip — #$number already removed');
        return;
      }
      for (final x in ids) {
        _removedAt.remove(x); // became active again after the removal
      }
    }

    // deleted / void → not kept on the board, same as the list API
    if (json['isDeleted'] == true || json['isVoid'] == true) {
      _removeOrder(raw);
      return;
    }

    // completed list has been cleared → not kept on the board (no tombstone,
    // so it can come back later if recalled)
    if (json['clearedAt'] != null) {
      final match = _matchOnBoard(ids, number);
      final gone = <String>{...ids, if (match != null) match.id};
      _upsertedDuringLoad.removeWhere((k, _) => gone.contains(k));
      _removeIds(gone);
      return;
    }

    // without items this isn't a full order — building a card from it would wipe
    // the items. So do one full load instead of corrupting the board.
    final itemsRaw = json['items'] ?? json['carts'];
    if (itemsRaw is! List) {
      debugPrint('[ORDERS] #$number payload has no items → full load: $raw');
      loadAll();
      return;
    }

    // keep the id it already has on the board (the REST id) → no duplicate card
    final existing = _matchOnBoard(ids, number);
    final id = existing?.id ?? ids.first;

    if (_isStaleEvent(id, json)) {
      debugPrint('[ORDERS] upsert skip — stale event for #$number');
      return;
    }

    final KdsOrder order;
    try {
      order = KdsOrder.fromJson({...json, 'id': id});
    } catch (e, st) {
      debugPrint('[ORDERS] order parse failed (#$number): $e');
      ErrorReporter.report(e, st);
      return;
    }

    _upsertOrder(order);
    _refreshSummary();
    // loadAll is running — so its stale snapshot doesn't overwrite this
    if (_isLoadingAll) _upsertedDuringLoad[order.id] = order;
  }

  void _removeIds(Set<String> ids) {
    if (ids.isEmpty) return;
    state = state.copyWith(
      open: state.open.where((o) => !ids.contains(o.id)).toList(),
      hold: state.hold.where((o) => !ids.contains(o.id)).toList(),
      completed: state.completed.where((o) => !ids.contains(o.id)).toList(),
    );
    _refreshSummary();
  }

  void _upsertOrder(KdsOrder order) {
    final open = [...state.open];
    final hold = [...state.hold];
    final completed = [...state.completed];

    final iOpen = open.indexWhere((o) => o.id == order.id);
    final iHold = hold.indexWhere((o) => o.id == order.id);
    final iComp = completed.indexWhere((o) => o.id == order.id);

    final toCompleted = order.isCompleted;
    final toHold = !order.isCompleted && order.isOnHold;

    if (!toCompleted && !toHold && iOpen != -1) {
      open[iOpen] = order;
    } else if (toHold && iHold != -1) {
      hold[iHold] = order;
    } else if (toCompleted && iComp != -1) {
      completed[iComp] = order;
    } else {
      if (iOpen != -1) open.removeAt(iOpen);
      if (iHold != -1) hold.removeAt(iHold);
      if (iComp != -1) completed.removeAt(iComp);
      if (toCompleted) {
        completed.insert(0, order);
      } else if (toHold) {
        hold.insert(0, order);
      } else {
        open.add(order);
      }
    }
    state = state.copyWith(open: open, hold: hold, completed: completed);
  }

  // order:removed — when cancelled / deleted in the POS
  // payload: {id: <socket record id>, order: <order id>, orderId: <number>}
  void applyOrderRemoved(Map<String, dynamic> raw) => _removeOrder(raw);

  void _removeOrder(Map<String, dynamic> raw) {
    final json = _eventOrderJson(raw);
    final ids = _idCandidates(raw);
    final number = _orderNumberFrom(raw, json);
    final match = _matchOnBoard(ids, number);
    final all = <String>{...ids, if (match != null) match.id};
    if (all.isEmpty) {
      debugPrint('[ORDERS] remove skip — payload has no order id: $raw');
      return;
    }
    // tombstone: won't come back via a late update / replayed create / full load
    final at =
        DateTime.tryParse('${json['updatedAt'] ?? raw['updatedAt'] ?? ''}');
    for (final x in all) {
      _removedAt[x] = at;
    }
    _upsertedDuringLoad.removeWhere((k, _) => all.contains(k));
    debugPrint(
      '[ORDERS] removed #$number (${match?.id ?? all.first}) '
      '— board e chilo: ${match != null}',
    );
    if (match == null) debugPrint('[ORDERS] removed payload → $raw');
    _removeIds(all);
  }

  // orders:cleared → no API needed, handled locally
  void applyOrdersCleared(Map<String, dynamic> json) {
    if (_isLoadingAll) _clearedDuringLoad = json; // re-apply after the load finishes
    _applyCleared(json);
  }

  void _applyCleared(Map<String, dynamic> json) {
    final clearedAt = DateTime.tryParse('${json['clearedAt'] ?? ''}')?.toLocal();
    if (clearedAt == null) {
      state = state.copyWith(completed: const []);
      _refreshSummary();
      return;
    }
    state = state.copyWith(
      completed: state.completed.where((o) {
        final b = o.completedAt;
        return b != null && b.isAfter(clearedAt);
      }).toList(),
    );
    _refreshSummary();
  }

  // ── Item ready toggle, by the item shown on the card ────────
  // Routing can hide some of an order's items, so the card's position is not
  // the item's position in the order — find the item itself.
  Future<void> toggleItemReadyFor(String orderId, KdsOrderItem shown) async {
    final order = _find(orderId);
    if (order == null) return;
    var index = order.items.indexWhere((i) => identical(i, shown));
    if (index == -1 && shown.id.isNotEmpty) {
      index = order.items.indexWhere((i) => i.id == shown.id);
    }
    if (index == -1) return;
    await toggleItemReady(orderId, index);
  }

  // ── Item ready toggle — item + ALL its modifiers ───────────
  Future<void> toggleItemReady(String orderId, int itemIndex) async {
    final order = _find(orderId);
    if (order == null || itemIndex >= order.items.length) return;
    final item = order.items[itemIndex];

    final prevItemReady = item.isReady;
    final prevMods = item.modifiers.map((m) => m.isReady).toList();
    final newReady = !item.isReady;

    // optimistic: item + all modifiers
    item.isReady = newReady;
    for (final mod in item.modifiers) {
      mod.isReady = newReady;
    }
    _touch();

    // #12 — no _id (custom product) → skip the backend call, local-only
    if (order.id.isEmpty || item.id.isEmpty) {
      debugPrint('toggleItemReady: missing _id — local only');
      _refreshSummary();
      return;
    }

    try {
      await ordersRepository.setItemReady(order.id, item.id, newReady);

      for (final mod in item.modifiers) {
        if (mod.id.isEmpty) continue; // #12 — skip modifier without _id
        ordersRepository
            .setModifierReady(order.id, item.id, mod.id, newReady)
            .catchError((e) {
          debugPrint('modifier ready sync failed: $e');
        });
      }
      _refreshSummary();
    } catch (e, st) {
      debugPrint('setItemReady failed: $e');
      ErrorReporter.report(e, st); // #6
      item.isReady = prevItemReady;
      for (var k = 0; k < item.modifiers.length; k++) {
        item.modifiers[k].isReady = prevMods[k];
      }
      _touch();
      _refreshSummary();
    }
  }


  // ── Bump — open/hold → completed ───────────────────────────
  Future<void> bump(String id) async {
    final order = _find(id);
    if (order == null) return;

    order.isCompleted = true;
    order.isOnHold = false;
    order.completedAt = DateTime.now();
    state = state.copyWith(
      open: state.open.where((o) => o.id != id).toList(),
      hold: state.hold.where((o) => o.id != id).toList(),
      completed: [order, ...state.completed],
    );
    _refreshSummary();

    try {
      final ok = await ordersRepository.bumpOrder(id);
      if (!ok) _revertToOpen(order);
    } catch (_) {
      _revertToOpen(order);
    }
  }

  Future<void> undoBump(String id) async {
    await recall(id);
  }

  // ── Recall — completed → open, reset items ─────────────────
  Future<void> recall(String id) async {
    final order = _find(id);
    if (order == null) return;

    order.isCompleted = false;
    order.completedAt = null;
    order.isOnHold = false;
    for (final item in order.items) {
      item.isReady = false;
      for (final mod in item.modifiers) {
        mod.isReady = false;
      }
    }
    state = state.copyWith(
      completed: state.completed.where((o) => o.id != id).toList(),
      open: [order, ...state.open],
    );
    _refreshSummary();

    try {
      await ordersRepository.recallOrder(id);
    } catch (e) {
      debugPrint('recallOrder failed: $e');
    }
  }

  void changeOrderType(String id, OrderType newType) {
    final order = _find(id);
    if (order == null) return;
    order.type = newType;
    _touch();
  }

  // ── Clear all completed orders (backend + local) ───────────
  Future<void> clearCompleted() async {
    final prev = state.completed;
    state = state.copyWith(completed: []); // optimistic
    try {
      await ordersRepository.clearCompletedOrders();
    } catch (e) {
      debugPrint('clearCompleted failed: $e');
      state = state.copyWith(completed: prev); // revert
    }
  }

  // ── Hold with timer — open → hold ──────────────────────────
  Future<void> holdWithTimer(String id, int minutes) async {
    final order = _find(id);
    if (order == null) return;

    final until = DateTime.now().add(Duration(minutes: minutes));
    order.isOnHold = true;
    order.holdUntil = until;
    state = state.copyWith(
      open: state.open.where((o) => o.id != id).toList(),
      hold: [order, ...state.hold],
    );
    _refreshSummary();

    try {
      final ok = await ordersRepository.holdOrder(id, until);
      if (!ok) _revertToOpen(order);
    } catch (_) {
      _revertToOpen(order);
    }
  }

  // ── Release — hold → open ──────────────────────────────────
  Future<void> release(String id) async {
    final order = _find(id);
    if (order == null) return;

    order.isOnHold = false;
    order.holdUntil = null;
    state = state.copyWith(
      hold: state.hold.where((o) => o.id != id).toList(),
      open: [order, ...state.open],
    );
    _refreshSummary();

    try {
      await ordersRepository.releaseOrder(id);
    } catch (e) {
      debugPrint('releaseOrder failed: $e');
    }
  }

  // ── Queue ordering (within open) ───────────────────────────
  void moveToFront(String id) {
    final list = [...state.open];
    final idx = list.indexWhere((o) => o.id == id);
    if (idx <= 0) return;
    list.insert(0, list.removeAt(idx));
    state = state.copyWith(open: list);
  }

  void moveForward(String id) {
    final list = [...state.open];
    final idx = list.indexWhere((o) => o.id == id);
    if (idx <= 0) return;
    list.insert(idx - 1, list.removeAt(idx));
    state = state.copyWith(open: list);
  }

  void moveBackward(String id) {
    final list = [...state.open];
    final idx = list.indexWhere((o) => o.id == id);
    if (idx < 0 || idx >= list.length - 1) return;
    list.insert(idx + 1, list.removeAt(idx));
    state = state.copyWith(open: list);
  }

  void moveToBack(String id) {
    final list = [...state.open];
    final idx = list.indexWhere((o) => o.id == id);
    if (idx < 0) return;
    list.add(list.removeAt(idx));
    state = state.copyWith(open: list);
  }

  void moveLeft(String id) {
    final list = [...state.open];
    final idx = list.indexWhere((o) => o.id == id);
    if (idx <= 0) return;
    list.insert(idx - 1, list.removeAt(idx));
    state = state.copyWith(open: list);
  }
}