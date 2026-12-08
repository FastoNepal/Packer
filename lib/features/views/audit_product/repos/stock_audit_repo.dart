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

  /// The audit for [storeId] (audit-view/), as Stock Verification gets it.
  static Future<int> getAuditView(int storeId) async {
    final response = await DioClient().request(
      // POST only (GET is 405). DioClient drops queryParameters on POST, so
      // the query goes in the URL; the body matches Stock Verification's call.
      requestType: RequestType.postWithToken,
      url: '${AppUrls.getAuditViewUrl}?store_id=$storeId',
      body: {"store_id": storeId},
    );
    final id = int.tryParse('${response.data['audit_id']}');
    if (id == null) throw 'No audit found for this store.';
    return id;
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

  /// Move a product to a rack (same API as Rack Update).
  static Future<void> updateProductRack(
      {required String rack, required int productId}) async {
    await DioClient().request(
      requestType: RequestType.postWithToken,
      url: AppUrls.updateRackUrl,
      body: {'rack_identifier': rack, 'product_id': productId},
    );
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
