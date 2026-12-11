import 'dart:async';

import 'package:flutter/material.dart';
import 'package:ikuku/features/Inventory/model/inventoryitem.dart';
import 'package:ikuku/shared/offline/offline_services.dart';
import 'package:uuid/uuid.dart';

/// The farm store's items, read from and written to the device first.
/// Changes reach the server in the background whenever there is a
/// connection.
class InventoryProvider extends ChangeNotifier {
  InventoryProvider({SyncEngine? sync}) : _syncOverride = sync;

  final SyncEngine? _syncOverride;
  SyncEngine get _sync => _syncOverride ?? OfflineServices.instance.sync;

  StreamSubscription<String>? _subscription;
  final List<InventoryItem> _inventory = [];
  bool _isloading = false;

  List<InventoryItem> get inventory => _inventory;
  bool get isloading => _isloading;

  List<InventoryItem> get feeds =>
      _inventory.where((item) => item.category == 'feeds').toList();

  List<InventoryItem> get medicines =>
      _inventory.where((item) => item.category == 'medicines').toList();

  List<InventoryItem> get others =>
      _inventory.where((item) => item.category == 'others').toList();

  List get lowStockFeeds {
    return feeds
        .where((item) => (item.quantity as num).toDouble() < 30.0)
        .toList();
  }

  void _watch() {
    _subscription ??= _sync.store.changes
        .where((table) => table == LocalTables.inventoryItems)
        .listen((_) => _load());
  }

  void _load() {
    final loaded = <InventoryItem>[];
    for (final row in _sync.store.rows(LocalTables.inventoryItems)) {
      try {
        loaded.add(InventoryItem.fromJson(row));
      } catch (e) {
        debugPrint('Skipping unreadable inventory item ${row['id']}: $e');
      }
    }
    loaded.sort((a, b) => b.addedOn.compareTo(a.addedOn));
    _inventory
      ..clear()
      ..addAll(loaded);
    notifyListeners();
  }

  /// Shows the items on the device at once, then refreshes them from the
  /// server if it can be reached.
  Future<void> fetchInventory() async {
    if (_sync.currentUserId == null) return;
    _watch();
    _load();

    // Only a first-ever load waits on the server; otherwise the device's
    // copy is shown straight away.
    final firstLoad =
        _inventory.isEmpty && _sync.lastPulledAt == null && _sync.isOnline;
    if (firstLoad) {
      _isloading = true;
      notifyListeners();
    }
    try {
      await _sync.refresh();
    } finally {
      if (_isloading) {
        _isloading = false;
        notifyListeners();
      }
    }
  }

  /// Adds a new item. The first stock is also a purchase, so its cost
  /// counts as an expense.
  Future<void> addInventoryItem(InventoryItem item) async {
    final userId = _sync.currentUserId;
    _watch();
    await _sync.saveRow(LocalTables.inventoryItems, item.toJson());

    if (userId != null && item.quantity > 0) {
      await _sync.saveRow(LocalTables.storePurchases, {
        'id': const Uuid().v4(),
        'user_id': userId,
        'store_item_id': item.id,
        'purchase_date': DateTime.now().toIso8601String().split('T')[0],
        'quantity': item.quantity,
        'price_per_unit': item.price,
        'total_cost': item.quantity * item.price,
        'voided': false,
        'created_at': DateTime.now().toUtc().toIso8601String(),
      });
    }
  }

  Future<void> deleteInventoryItem(String id) async {
    _watch();
    await _sync.deleteRow(LocalTables.inventoryItems, id);
  }

  /// Raises stock with no cost recorded. Use only for corrections;
  /// restocks must go through [restock].
  Future<void> incrementQuantity(String id, int amount) async {
    final index = _inventory.indexWhere((item) => item.id == id);
    if (index == -1) return;

    _watch();
    await _sync.updateRow(
      LocalTables.inventoryItems,
      localId: id,
      values: {'quantity': _inventory[index].quantity + amount},
      match: {'id': id},
    );
  }

  /// Records a restock as its own purchase row and raises the stock.
  /// Both writes are saved on the device and queued in order.
  Future<void> restock({
    required String itemId,
    required DateTime date,
    required num quantity,
    required num pricePerUnit,
  }) async {
    final userId = _sync.currentUserId;
    if (userId == null || quantity <= 0 || pricePerUnit < 0) return;
    _watch();

    await _sync.saveRow(LocalTables.storePurchases, {
      'id': const Uuid().v4(),
      'user_id': userId,
      'store_item_id': itemId,
      'purchase_date': date.toIso8601String().split('T')[0],
      'quantity': quantity,
      'price_per_unit': pricePerUnit,
      'total_cost': quantity * pricePerUnit,
      'voided': false,
      'created_at': DateTime.now().toUtc().toIso8601String(),
    });

    final index = _inventory.indexWhere((item) => item.id == itemId);
    if (index == -1) return;
    await _sync.updateRow(
      LocalTables.inventoryItems,
      localId: itemId,
      values: {
        'quantity': _inventory[index].quantity + quantity.round(),
        'price': pricePerUnit, // "last price", display only
      },
      match: {'id': itemId},
    );
  }

  /// Marks a purchase void (never deletes it) and takes its quantity
  /// back out of stock.
  Future<void> voidPurchase(String purchaseId) async {
    final p = _sync.store.row(LocalTables.storePurchases, purchaseId);
    if (p == null || p['voided'] == true) return;
    _watch();

    await _sync.updateRow(
      LocalTables.storePurchases,
      localId: purchaseId,
      values: {
        'voided': true,
        'voided_at': DateTime.now().toUtc().toIso8601String(),
      },
      match: {'id': purchaseId},
    );

    final itemId = '${p['store_item_id']}';
    final index = _inventory.indexWhere((item) => item.id == itemId);
    if (index == -1) return;
    await _sync.updateRow(
      LocalTables.inventoryItems,
      localId: itemId,
      values: {
        'quantity':
            _inventory[index].quantity - (p['quantity'] as num).round(),
      },
      match: {'id': itemId},
    );
  }

  void clearInventory() {
    _inventory.clear();
    notifyListeners();
  }
   /// Applies an edit of stock and/or price as a correction. The change in
  /// stock is applied to the latest purchase (void + replace), so the
  /// expense follows. Returns false if the correction can't be applied.
  Future<bool> correctItem({
    required String itemId,
    required int newQuantity,
    required double newPrice,
  }) async {
    final index = _inventory.indexWhere((i) => i.id == itemId);
    if (index == -1) return false;
    final item = _inventory[index];
    final delta = newQuantity - item.quantity;
    final priceChanged = newPrice != item.price;
    if (delta == 0 && !priceChanged) return true;
    _watch();

    final latest = _sync.store
        .rows(LocalTables.storePurchases)
        .where((p) => p['store_item_id'] == itemId && p['voided'] != true)
        .toList()
      ..sort((a, b) {
        final byDate =
            '${b['purchase_date']}'.compareTo('${a['purchase_date']}');
        return byDate != 0
            ? byDate
            : '${b['created_at']}'.compareTo('${a['created_at']}');
      });

    if (latest.isNotEmpty) {
      final old = latest.first;
      final newPurchaseQty = (old['quantity'] as num) + delta;
      if (newPurchaseQty <= 0) return false; // would need to touch older purchases

      await _sync.updateRow(
        LocalTables.storePurchases,
        localId: '${old['id']}',
        values: {
          'voided': true,
          'voided_at': DateTime.now().toUtc().toIso8601String(),
        },
        match: {'id': '${old['id']}'},
      );
      await _sync.saveRow(LocalTables.storePurchases, {
        'id': const Uuid().v4(),
        'user_id': old['user_id'],
        'store_item_id': itemId,
        'purchase_date': old['purchase_date'],
        'quantity': newPurchaseQty,
        'price_per_unit': newPrice,
        'total_cost': newPurchaseQty * newPrice,
        'voided': false,
        'created_at': DateTime.now().toUtc().toIso8601String(),
      });
    }
    // Items with no purchase rows (older data) just get the stock/price set.

    await _sync.updateRow(
      LocalTables.inventoryItems,
      localId: itemId,
      values: {'quantity': newQuantity, 'price': newPrice},
      match: {'id': itemId},
    );
    return true;
  }

  /// Saves an item's new details on the device and queues them for the
  /// server. Corrections only: quantity or price changes made here do not
  /// create purchases.
  Future<void> updateInventoryItem(InventoryItem updatedItem) async {
    _watch();
    await _sync.updateRow(
      LocalTables.inventoryItems,
      localId: updatedItem.id,
      values: {'name': updatedItem.name, 'unit': updatedItem.unit},
      match: {'id': updatedItem.id},
    );
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}