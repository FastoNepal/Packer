import 'package:flutter/material.dart';
import 'package:packer/constants/app_colors.dart';
import 'package:packer/constants/navigation_constants.dart';
import 'package:packer/controllers/api/error_handler.dart';
import 'package:packer/controllers/services/navigate.dart';
import 'package:packer/features/views/audit_product/providers/store_audit_provider.dart';
import 'package:packer/features/views/audit_product/repos/stock_audit_repo.dart';
import 'package:packer/features/views/stock_verification/model/store_model.dart';
import 'package:packer/features/views/stock_verification/provider/stock_verification_provider.dart';
import 'package:packer/features/views/widgets/custom_loading_indicator.dart';
import 'package:packer/features/views/widgets/general_appbar.dart';
import 'package:provider/provider.dart';

/// Full Stock Audit entry: store cards (stores/). Start Audit gets the store's
/// audit (audit-view/) and opens the rack scanner.
class RackAuditStoreScreen extends StatefulWidget {
  const RackAuditStoreScreen({super.key});

  @override
  State<RackAuditStoreScreen> createState() => _RackAuditStoreScreenState();
}

class _RackAuditStoreScreenState extends State<RackAuditStoreScreen> {
  // Same cached store list Stock Verification uses.
  late final Future<void> _loading =
      context.read<StockVerificationProvider>().fetchStores();

  Future<void> _start(Store store) async {
    showLoading(context);
    try {
      final auditId = await StockAuditRepo.getAuditView(store.id);
      if (!mounted) return;
      removeLoading(context);
      context.read<StoreAuditProvider>().auditId = auditId;
      navigate(context, route: NavigationConstants.storeAuditScanRoute);
    } catch (e) {
      if (!mounted) return;
      removeLoading(context);
      ErrorHandler.alertDialog(context, e, () => navigatePop(context));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const GeneralAppBar(middleWidget: Text('Full Stock Audit')),
      body: FutureBuilder(
        future: _loading,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final stores = context.watch<StockVerificationProvider>().storeList;
          if (stores.isEmpty) {
            return const Center(child: Text('No stores found.'));
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: stores.length,
            separatorBuilder: (_, __) => const SizedBox(height: 12),
            itemBuilder: (context, i) => _StoreCard(
              store: stores[i],
              onStart: () => _start(stores[i]),
            ),
          );
        },
      ),
    );
  }
}

class _StoreCard extends StatelessWidget {
  const _StoreCard({required this.store, required this.onStart});

  final Store store;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            const Icon(Icons.store, size: 32, color: AppColors.primaryColor),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(store.name,
                      style: text.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w600)),
                  if (store.type.isNotEmpty)
                    Text(store.type, style: text.bodySmall),
                ],
              ),
            ),
            const SizedBox(width: 12),
            FilledButton(
              style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primaryColor),
              onPressed: onStart,
              child: const Text('Start Audit'),
            ),
          ],
        ),
      ),
    );
  }
}
