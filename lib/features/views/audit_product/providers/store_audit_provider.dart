import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';
import 'package:packer/constants/app_constants.dart';
import 'package:packer/features/views/audit_product/models/audit_type_enum.dart';
import 'package:packer/features/views/audit_product/repos/stock_audit_repo.dart';
import 'package:packer/features/views/damage_products/model/rack_product_model.dart';

enum StoreAuditTagResult { ok, duplicate, invalid, otherProduct }

/// Free-form store audit: scan a rack, then any product's units (no expected
/// count), submit, repeat. Rack can be changed at any time.
class StoreAuditProvider with ChangeNotifier {
  int? auditId;
  String? rack;
  List<Product> rackProducts = [];
  int? productId;
  final Set<String> tags = {};

  bool get hasRack => rack != null;
  bool get hasProduct => productId != null;

  /// Name from the rack's product list; falls back to the id when the
  /// product is not on this rack.
  String get productName {
    for (final p in rackProducts) {
      if (p.id == productId) return p.name;
    }
    return 'Product #$productId';
  }

  bool get productOnRack => rackProducts.any((p) => p.id == productId);

  static bool isRackCode(String code) => code.contains('rack');

  /// Unit tags are `<productId>-...`.
  static int? productIdOf(String tag) => int.tryParse(tag.split('-').first);

  // Progress survives app kill, same box the stock audit uses.
  static const _key = 'store_audit';
  Box? get _box => Hive.isBoxOpen(HiveConstants.auditScanBox)
      ? Hive.box(HiveConstants.auditScanBox)
      : null;
  void _save() => _box?.put(
      _key, {'rack': rack, 'productId': productId, 'tags': tags.toList()});

  /// Restore the saved rack/product/tags; product names are refetched.
  Future<void> restore() async {
    final s = _box?.get(_key);
    if (s is! Map || s['rack'] == null) return changeRack();
    rack = s['rack'] as String;
    productId = s['productId'] as int?;
    tags
      ..clear()
      ..addAll((s['tags'] as List).cast<String>());
    notifyListeners();
    rackProducts = await StockAuditRepo.getRackProducts(rack!);
    notifyListeners();
  }

  Future<void> loadAudit() async {
    auditId = (await StockAuditRepo.getStockAudit()).auditId;
  }

  Future<void> setRack(String code) async {
    rackProducts = await StockAuditRepo.getRackProducts(code);
    rack = code;
    clearProduct();
  }

  /// The first tag picks the product; later tags must belong to it.
  StoreAuditTagResult addTag(String raw) {
    final code = raw.trim();
    final id = productIdOf(code);
    if (id == null) return StoreAuditTagResult.invalid;
    if (productId != null && id != productId) {
      return StoreAuditTagResult.otherProduct;
    }
    productId = id;
    if (!tags.add(code)) return StoreAuditTagResult.duplicate;
    _save();
    notifyListeners();
    return StoreAuditTagResult.ok;
  }

  Future<void> submit() async {
    if (auditId == null) throw 'No active audit found';
    await StockAuditRepo.submitAuditItem(
      auditId: auditId!,
      productId: productId!,
      auditType: AuditType.store.value,
      scannedTags: tags.toList(),
      rackIdentifier: rack,
    );
    clearProduct();
  }

  void clearProduct() {
    productId = null;
    tags.clear();
    _save();
    notifyListeners();
  }

  void changeRack() {
    rack = null;
    rackProducts = [];
    clearProduct();
  }
}
