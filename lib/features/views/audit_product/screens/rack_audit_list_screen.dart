import 'package:flutter/material.dart';
import 'package:packer/constants/navigation_constants.dart';
import 'package:packer/controllers/services/navigate.dart';
import 'package:packer/features/views/audit_product/providers/store_audit_provider.dart';
import 'package:packer/features/views/audit_product/repos/stock_audit_repo.dart';
import 'package:packer/features/views/auth/provider/home_provider.dart';
import 'package:packer/features/views/stock_verification/model/store_model.dart';
import 'package:packer/features/views/widgets/general_appbar.dart';
import 'package:provider/provider.dart';

/// Lists the audits of [store] (audit-view/), or of the user's own store
/// when null; picking one opens the rack scanner for it.
class RackAuditListScreen extends StatefulWidget {
  const RackAuditListScreen({super.key, this.store});

  final Store? store;

  @override
  State<RackAuditListScreen> createState() => _RackAuditListScreenState();
}

class _RackAuditListScreenState extends State<RackAuditListScreen> {
  late Future<List<({int id, String label})>> _audits = _load();

  Future<List<({int id, String label})>> _load() => StockAuditRepo.getAuditView(
      widget.store?.id ?? context.read<HomeProvider>().user.storeId);

  Future<void> _refresh() async {
    setState(() => _audits = _load());
    await _audits;
  }

  void _open(int id) {
    context.read<StoreAuditProvider>().auditId = id;
    navigate(context, route: NavigationConstants.storeAuditScanRoute);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar:
          GeneralAppBar(middleWidget: Text(widget.store?.name ?? 'Rack Audit')),
      body: FutureBuilder(
        future: _audits,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final audits = snap.data ?? [];
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                if (snap.hasError)
                  _message('${snap.error}')
                else if (audits.isEmpty)
                  _message('No audits for your store.'),
                for (final a in audits)
                  ListTile(
                    leading: const Icon(Icons.fact_check),
                    title: Text(a.label),
                    subtitle: Text('Audit #${a.id}'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _open(a.id),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _message(String text) => Padding(
        padding: const EdgeInsets.all(32),
        child: Text(text, textAlign: TextAlign.center),
      );
}
