import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:packer/constants/app_colors.dart';
import 'package:packer/controllers/api/app_exception.dart';
import 'package:packer/controllers/api/error_handler.dart';
import 'package:packer/controllers/services/show_toast_message.dart';
import 'package:packer/features/views/audit_product/providers/store_audit_provider.dart';
import 'package:packer/features/views/scanner/provider/scan_message_provider.dart';
import 'package:packer/features/views/scanner/utils/safe_scanner_controller.dart';
import 'package:packer/features/views/scanner/views/base_scan_screen.dart';
import 'package:packer/features/views/widgets/custom_loading_indicator.dart';
import 'package:packer/features/views/widgets/show_alert_dialog.dart';
import 'package:provider/provider.dart';

/// Rack audit: scan rack → scan any product's units (any count) → submit →
/// next product on the same rack, or change rack.
class StoreAuditScanScreen extends BaseScanScreen {
  const StoreAuditScanScreen({super.key})
      : super(
          scanTitle: 'Rack Audit',
          showFlash: true,
          showBackButton: true,
          floatingActionButtonLocation:
              FloatingActionButtonLocation.centerFloat,
        );

  @override
  void onScreenCreated(BuildContext context) {
    final p = context.read<StoreAuditProvider>();
    _updateMessage(context);
    p.restore().catchError((e) {
      if (!context.mounted) return;
      ShowAlertDialog(
        disableBackground: true,
        body: Text('Failed to load rack products: ${_errorText(e)}'),
        okFunc: () => Navigator.pop(context),
      ).showAlertDialog(context);
    }).whenComplete(() {
      if (context.mounted) _updateMessage(context);
    });
  }

  void _updateMessage(BuildContext context) {
    final p = context.read<StoreAuditProvider>();
    final message = !p.hasRack
        ? p.pendingMove
            ? 'Scan new rack for ${p.lastProductName}'
            : 'Scan Rack'
        : !p.hasProduct
            ? 'Scan Product'
            : '${p.productName}: ${p.tags.length} scanned';
    Provider.of<ScanMessageProvider>(context, listen: false)
        .setMessage(context, message);
  }

  @override
  Future<void> onCodeDetected(BuildContext context, String code,
      MobileScannerController controller) async {
    await controller.safeStop();
    if (!context.mounted) return;
    final p = context.read<StoreAuditProvider>();
    try {
      if (StoreAuditProvider.isRackCode(code)) {
        if (p.hasProduct) {
          throw 'Submit or discard ${p.productName} before changing rack.';
        }
        showLoading(context);
        try {
          await p.setRack(code);
        } finally {
          if (context.mounted) removeLoading(context);
        }
        // After Change Rack: move the last product here, no product scan.
        if (p.pendingMove && context.mounted) {
          _updateMessage(context);
          await _confirm(
            context,
            controller,
            'Move Product',
            'Move ${p.lastProductName} to rack ${p.rackName}?',
            () => _run(context, controller, p.moveLastProduct, 'Product moved',
                'Failed to move'),
            onCancel: p.skipMove,
          );
          return;
        }
      } else {
        if (!p.hasRack) throw 'Scan the rack first.';
        switch (p.addTag(code)) {
          case StoreAuditTagResult.invalid:
            throw 'Invalid product QR.';
          case StoreAuditTagResult.otherProduct:
            throw 'This unit belongs to another product. '
                'Submit ${p.productName} first.';
          case StoreAuditTagResult.duplicate:
            HapticFeedback.mediumImpact();
          case StoreAuditTagResult.ok:
            HapticFeedback.lightImpact();
        }
      }
      if (!context.mounted) return;
      _updateMessage(context);
      await controller.safeStart();
    } catch (e) {
      if (!context.mounted) return;
      HapticFeedback.heavyImpact();
      _alert(context, controller, e.toString());
    }
  }

  void _alert(
      BuildContext context, MobileScannerController controller, String msg) {
    ShowAlertDialog(
      disableBackground: true,
      body: Text(msg),
      okFunc: () {
        Navigator.pop(context);
        controller.safeStart();
      },
    ).showAlertDialog(context);
  }

  /// Ask before an action; scanner paused while the dialog is open.
  /// [onOk] returns false when it left its own dialog up (an error), which
  /// restarts the scanner itself.
  Future<void> _confirm(
      BuildContext context,
      MobileScannerController controller,
      String title,
      String body,
      Future<bool> Function() onOk,
      {VoidCallback? onCancel}) async {
    await controller.safeStop();
    if (!context.mounted) return;
    ShowAlertDialog(
      title: title,
      okTitle: title,
      needCancel: true,
      disableBackground: true,
      body: Text(body),
      okFunc: () async {
        Navigator.pop(context);
        final restart = await onOk();
        if (context.mounted) _updateMessage(context);
        if (restart) controller.safeStart();
      },
      cancelFunc: () {
        Navigator.pop(context);
        onCancel?.call();
        controller.safeStart();
      },
    ).showAlertDialog(context);
  }

  /// DRF field errors ({"scanned_tags": ["..."]}) miss DioClient's generic
  /// message keys; surface the first one so staff see which tag failed.
  String _errorText(Object e) {
    if (e is AppException &&
        e.message == ErrorHandler.errorMessage &&
        e.json is Map) {
      for (final MapEntry(:key, :value) in (e.json as Map).entries) {
        final msg = value is List && value.isNotEmpty ? value.first : value;
        if (msg is String) return '$key: $msg';
      }
    }
    return e.toString();
  }

  /// Errors (e.g. units already verified) stay on screen until dismissed.
  Future<bool> _run(BuildContext context, MobileScannerController controller,
      Future<void> Function() action, String done, String failed) async {
    showLoading(context);
    Object? error;
    try {
      await action();
    } catch (e) {
      error = e;
    }
    if (!context.mounted) return true;
    removeLoading(context);
    if (error == null) {
      showToast(done);
      return true;
    }
    HapticFeedback.heavyImpact();
    _alert(context, controller, '$failed: ${_errorText(error)}');
    return false;
  }

  /// On back: keep progress for next time, or reset so the next visit starts
  /// with a new rack scan.
  @override
  void confirmExit(BuildContext context, MobileScannerController controller,
      VoidCallback exit) {
    final p = context.read<StoreAuditProvider>();
    if (!p.hasRack) return super.confirmExit(context, controller, exit);
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialog) => AlertDialog(
        title: const Text('Leave Rack Audit?'),
        content: Text(p.hasProduct
            ? 'Reset clears rack ${p.rackName} and the ${p.tags.length} '
                'unsubmitted units of ${p.productName}. Keep saves them '
                'for when you come back.'
            : 'Reset clears rack ${p.rackName} so you start with a new rack '
                'scan. Keep continues on this rack next time.'),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(dialog);
              controller.safeStart();
            },
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(dialog);
              exit();
            },
            child: const Text('Keep'),
          ),
          FilledButton(
            style:
                FilledButton.styleFrom(backgroundColor: AppColors.primaryColor),
            onPressed: () {
              Navigator.pop(dialog);
              p.changeRack();
              exit();
            },
            child: const Text('Reset'),
          ),
        ],
      ),
    );
  }

  @override
  Widget? buildFloatingButton(
      BuildContext context, MobileScannerController controller) {
    return Consumer<StoreAuditProvider>(
      builder: (context, p, _) {
        if (!p.hasRack) return const SizedBox.shrink();
        final n = p.tags.length;
        return Padding(
          padding: EdgeInsets.symmetric(horizontal: 16.w),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 8.h),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(20.r),
                ),
                child: Text(
                  [
                    'Rack: ${p.rackName}',
                    if (p.hasProduct) '${p.productName}: $n scanned',
                    if (p.hasProduct && !p.productOnRack) '(not on this rack)',
                  ].join('\n'),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white, fontSize: 13.sp),
                ),
              ),
              SizedBox(height: 10.h),
              Row(
                children: [
                  // Discard while a product is in progress; Change Rack only
                  // once a product has been submitted on this rack.
                  if (p.hasProduct || p.rackDone) ...[
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          backgroundColor: Colors.white,
                          padding: EdgeInsets.symmetric(vertical: 14.h),
                        ),
                        onPressed: p.hasProduct
                            ? () => _confirm(
                                  context,
                                  controller,
                                  'Discard',
                                  'Discard $n scanned units of ${p.productName}?',
                                  () async {
                                    p.clearProduct();
                                    return true;
                                  },
                                )
                            : () => _confirm(
                                  context,
                                  controller,
                                  'Change Rack',
                                  'Scan a new rack to move '
                                      '${p.lastProductName} there?',
                                  () async {
                                    p.changeRack(move: true);
                                    return true;
                                  },
                                ),
                        child: Text(p.hasProduct ? 'Discard' : 'Change Rack'),
                      ),
                    ),
                    SizedBox(width: 10.w),
                  ],
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primaryColor,
                        padding: EdgeInsets.symmetric(vertical: 14.h),
                      ),
                      onPressed: n > 0
                          ? () => _confirm(
                                context,
                                controller,
                                'Submit',
                                'Submit $n units of ${p.productName} '
                                    'on rack ${p.rackName}?',
                                () => _run(context, controller, p.submit,
                                    'Submitted', 'Failed to submit'),
                              )
                          : null,
                      child: Text('Submit ($n)'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  void onDispose(MobileScannerController controller) async {
    await controller.safeStop();
    await controller.safeDispose();
  }
}
