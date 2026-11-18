import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:packer/controllers/services/route_observer.dart';
import 'package:packer/features/views/scanner/utils/safe_scanner_controller.dart';

/// Keeps the camera of a scan screen alive.
///
/// A screen that mixes this in owns the single platform camera session while
/// it is on screen: it starts the camera once the `MobileScanner` widget is
/// attached, stops it while the app is in the background, and restarts it when
/// the session is left in a broken state - for example when the previous scan
/// screen had not finished releasing the camera yet, which surfaces as
/// "The MobileScannerController is already running. Stop it before starting
/// again." and otherwise leaves the screen stuck on the error builder.
///
/// The controller must be created with `autoStart: false`, so that this mixin
/// is the only thing that starts the camera.
mixin ScannerRecoveryMixin<T extends StatefulWidget> on State<T>
    implements RouteAware {
  /// How often the camera is restarted on its own before the user is asked to
  /// retry, so a camera that is genuinely unavailable cannot loop forever.
  static const int _maxAutoRecoveries = 3;

  /// The controller of this screen's [MobileScanner].
  MobileScannerController get scannerController;

  AppLifecycleListener? _lifecycleListener;
  bool _subscribedToRoute = false;
  bool _isRecovering = false;
  bool _hasStarted = false;
  int _recoveries = 0;

  /// Starts the camera after the first frame and keeps it running.
  ///
  /// Call at the end of `initState`, once the controller exists. [onStarted]
  /// runs after the first start attempt, while the screen is still mounted.
  void initScanner({VoidCallback? onStarted}) {
    scannerController.addListener(_onScannerChanged);
    _lifecycleListener = AppLifecycleListener(onStateChange: _onLifecycleChange);

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (mounted) {
        // Only one screen may hold the camera. Following the route lets this
        // screen hand it over while another page is on top of it, instead of
        // both screens fighting over the same camera session.
        final ModalRoute<Object?>? route = ModalRoute.of(context);

        if (route is PageRoute) {
          appRouteObserver.subscribe(this, route);
          _subscribedToRoute = true;
        }
      }

      // Started here, and not through autoStart, so this start cannot race
      // with the one MobileScanner would do while building.
      await scannerController.safeStart();

      if (!mounted) return;

      onStarted?.call();
    });
  }

  /// Releases the camera session. Call at the start of `dispose`, so the next
  /// scan screen can start its own controller.
  void disposeScanner() {
    if (_subscribedToRoute) {
      appRouteObserver.unsubscribe(this);
      _subscribedToRoute = false;
    }
    _lifecycleListener?.dispose();
    _lifecycleListener = null;
    scannerController.removeListener(_onScannerChanged);
  }

  /// Starts the camera again after it gave up on its own.
  Future<void> retryScanner() async {
    _recoveries = 0;
    await _recoverScanner();
  }

  /// The error view to hand to `MobileScanner.errorBuilder`.
  Widget buildScannerError(MobileScannerException error) {
    return ScannerErrorWidget(error: error, onRetry: retryScanner);
  }

  @override
  void didPushNext() {
    // Another page covers this one: give the camera session up, so the page on
    // top can start its own scanner.
    scannerController.safeStop();
  }

  @override
  void didPopNext() {
    // Back on top, take the camera again.
    if (mounted) scannerController.safeStart();
  }

  @override
  void didPush() {}

  @override
  void didPop() {}

  void _onLifecycleChange(AppLifecycleState state) {
    // Nothing to suspend before the camera ran once. This also keeps the
    // camera permission dialog, which pauses the app, from stopping a start
    // that is still in flight.
    if (!_hasStarted) return;

    switch (state) {
      case AppLifecycleState.resumed:
        scannerController.safeStart();
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
      case AppLifecycleState.detached:
        scannerController.safeStop();
      case AppLifecycleState.inactive:
        break;
    }
  }

  void _onScannerChanged() {
    if (scannerController.value.isRunning) {
      _hasStarted = true;
      _recoveries = 0;
    }

    final MobileScannerException? error = scannerController.value.error;

    if (error != null && isRecoverableScannerError(error.errorCode)) {
      _recoverScanner();
    }
  }

  Future<void> _recoverScanner() async {
    if (_isRecovering) return;

    _isRecovering = true;

    try {
      while (mounted && _recoveries < _maxAutoRecoveries) {
        final MobileScannerException? error = scannerController.value.error;

        if (error == null || !isRecoverableScannerError(error.errorCode)) break;

        _recoveries++;
        await scannerController.safeRestart();

        if (scannerController.value.isRunning) break;

        await Future<void>.delayed(const Duration(milliseconds: 400));
      }
    } finally {
      _isRecovering = false;
    }
  }
}

/// Shown by `MobileScanner.errorBuilder` when the camera is not available.
class ScannerErrorWidget extends StatelessWidget {
  const ScannerErrorWidget({super.key, required this.error, this.onRetry});

  final MobileScannerException error;

  /// Starts the camera again. Shown as a button when it is set.
  final Future<void> Function()? onRetry;

  @override
  Widget build(BuildContext context) {
    final bool isRecoverable = isRecoverableScannerError(error.errorCode);

    final String errorMessage;
    switch (error.errorCode) {
      case MobileScannerErrorCode.permissionDenied:
        errorMessage = 'Camera permission denied.\n'
            'Allow camera access for this app and try again.';
      case MobileScannerErrorCode.unsupported:
        errorMessage = 'Scanning is unsupported on this device';
      case MobileScannerErrorCode.controllerUninitialized:
      case MobileScannerErrorCode.controllerNotAttached:
      case MobileScannerErrorCode.controllerInitializing:
      case MobileScannerErrorCode.controllerAlreadyInitialized:
      case MobileScannerErrorCode.controllerDisposed:
      case MobileScannerErrorCode.genericError:
        // The camera session is in a bad state, not unavailable. It is being
        // restarted, so there is no plugin message worth showing to a packer.
        errorMessage = 'Starting the camera...';
    }

    return ColoredBox(
      color: const Color(0xFF000000),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                isRecoverable ? Icons.camera_alt_outlined : Icons.error,
                color: const Color(0xFFFFFFFF),
              ),
              const SizedBox(height: 12),
              Text(
                errorMessage,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Color(0xFFFFFFFF)),
              ),
              if (onRetry != null) ...[
                const SizedBox(height: 16),
                GestureDetector(
                  onTap: onRetry,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 20, vertical: 10),
                    decoration: BoxDecoration(
                      border: Border.all(color: const Color(0xFFFFFFFF)),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Text(
                      'Retry',
                      style: TextStyle(color: Color(0xFFFFFFFF)),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
