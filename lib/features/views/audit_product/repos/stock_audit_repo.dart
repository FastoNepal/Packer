import 'package:packer/constants/app_urls.dart';
import 'package:packer/controllers/api/dio_client.dart';
import 'package:packer/controllers/services/api/enum/request_type.dart';
import 'package:packer/features/views/audit_product/models/stock_audit_model.dart';
import 'package:packer/features/views/damage_products/model/rack_product_model.dart';

class StockAuditRepo {
  /// Fetch one page of the stock audit list, with optional filters.
  static Future<StockAuditPage> getStockAudit({
    int? storeId,
    String? auditType,
    bool? isCompleted,
    int page = 1,
  }) async {
    try {
      final response = await DioClient().request(
        requestType: RequestType.getWithToken,
        url: AppUrls.stockAuditUrl,
        queryParameters: {
          if (storeId != null) "store_id": storeId,
          if (auditType != null && auditType.isNotEmpty)
            "audit_type": auditType,
          if (isCompleted != null) "is_completed": isCompleted,
          "page": page,
        },
      );
      return StockAuditPage.fromJson(response.data as Map<String, dynamic>);
    } catch (e) {
      rethrow;
    }
  }

  /// Start a new stock audit session.
  static Future<void> startAudit() async {
    try {
      await DioClient().request(
        requestType: RequestType.postWithToken,
        url: AppUrls.stockAuditStartUrl,
      );
    } catch (e) {
      rethrow;
    }
  }

  /// Submit the scanned tags for one audited product.
  static Future<void> submitAuditItem({
    required int auditId,
    required int productId,
    required String auditType,
    required List<String> scannedTags,
  }) async {
    try {
      await DioClient().request(
        requestType: RequestType.postWithToken,
        url: AppUrls.stockAuditItemUrl,
        body: {
          "audit_id": auditId,
          "product_id": productId,
          "audit_type": auditType,
          "scanned_tags": scannedTags,
        },
      );
    } catch (e) {
      rethrow;
    }
  }

  /// Audits open for [storeId], as (id, label). Accepts a list (bare or
  /// under `results`/`data`) or a single `{"audit_id": ...}`.
  static Future<List<({int id, String label})>> getAuditView(
      int storeId) async {
    final response = await DioClient().request(
      requestType: RequestType.getWithToken,
      url: AppUrls.getAuditViewUrl,
      queryParameters: {"store_id": storeId},
    );
    final data = response.data;
    final List items = data is List
        ? data
        : data is Map && data['results'] is List
            ? data['results']
            : data is Map && data['data'] is List
                ? data['data']
                : [data];
    return [
      for (final e in items.whereType<Map>())
        if (int.tryParse('${e['id'] ?? e['audit_id']}') case final id?)
          (
            id: id,
            label: '${e['name'] ?? e['title'] ?? 'Audit #$id'}',
          ),
    ];
  }

  /// Rack Audit: units counted for one product on one rack. Same endpoint
  /// as Stock Verification.
  static Future<void> submitRackAudit({
    required int auditId,
    required int productId,
    required List<String> units,
    required String rack,
  }) async {
    await DioClient().request(
      requestType: RequestType.postWithToken,
      url: AppUrls.stockVerificationUrl,
      body: {
        "audit_id": auditId,
        "product": productId,
        "product_units": units,
        "rack_id": rack,
      },
    );
  }

  /// Products placed on the scanned rack (same endpoint the Lost Item flow uses).
  static Future<List<Product>> getRackProducts(String rackIdentifier) async {
    final response = await DioClient().request(
      requestType: RequestType.postWithToken,
      url: AppUrls.scanRackDamageUrl,
      body: {'unique_identifier': rackIdentifier},
    );
    return ProductsResponse.fromJson(response.data as Map<String, dynamic>)
        .products;
  }

  /// Mark the whole audit session complete.
  static Future<void> completeAudit({required int auditId}) async {
    try {
      await DioClient().request(
        requestType: RequestType.postWithToken,
        url: AppUrls.stockAuditCompleteUrl,
        body: {"audit_id": auditId},
      );
    } catch (e) {
      rethrow;
    }
  }
}
