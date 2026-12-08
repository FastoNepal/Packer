import 'package:flutter/material.dart';
import 'package:packer/constants/navigation_constants.dart';
import 'package:packer/controllers/services/navigate.dart';
import 'package:packer/features/views/stock_verification/provider/stock_verification_provider.dart';
import 'package:packer/features/views/widgets/general_appbar.dart';
import 'package:provider/provider.dart';

/// Rack Audit entry: pick a store (stores/), then its audits.
class RackAuditStoreScreen extends StatefulWidget {
  const RackAuditStoreScreen({super.key});

  @override
  State<RackAuditStoreScreen> createState() => _RackAuditStoreScreenState();
}

class _RackAuditStoreScreenState extends State<RackAuditStoreScreen> {
  // Same cached store list Stock Verification uses.
  late final Future<void> _loading =
      context.read<StockVerificationProvider>().fetchStores();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const GeneralAppBar(middleWidget: Text('Rack Audit: Store')),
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
          return ListView(
            children: [
              for (final s in stores)
                ListTile(
                  leading: const Icon(Icons.store),
                  title: Text(s.name),
                  subtitle: Text(s.type),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => navigate(context,
                      route: NavigationConstants.rackAuditListRoute, extra: s),
                ),
            ],
          );
        },
      ),
    );
  }
}
