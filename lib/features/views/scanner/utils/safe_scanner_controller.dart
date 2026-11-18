import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
// The platform interface only exposes `stop()`, which does nothing once the
// Dart side believes the camera is already stopped. Releasing a camera session
// that only the native side still holds needs `stop(force: true)`, which lives
// on the method channel implementation. mobile_scanner itself reaches for it
// the same way (see `_MobileScannerState._initializeController`).
// ignore: implementation_imports
import 'package:mobile_scanner/src/method_channel/mobile_scanner_method_channel.dart';

/// Pending camera work per controller, so overlapping calls run in order.
final Expando<Future<void>> _pendingCameraWork = Expando<Future<void>>();

const Duration _startTimeout = Duration(seconds: 10);
const Duration _pollInterval = Duration(milliseconds: 50);

/// Errors that mean "the camera session is in a bad state", not "the camera
/// cannot be used". They are fixed by releasing the session and starting over.
bool isRecoverableScannerError(MobileScannerErrorCode code) {
  return code == MobileScannerErrorCode.controllerAlreadyInitialized ||
      code == MobileScannerErrorCode.controllerInitializing ||
      code == MobileScannerErrorCode.controllerNotAttached ||
      code == MobileScannerErrorCode.genericError;
}

/// Safe wrappers around [MobileScannerController.start] and `stop`.
///
/// mobile_scanner keeps a single platform camera session for the whole app
/// (`MethodChannelMobileScanner._textureId`). Starting while that session is
/// still alive fails with [MobileScannerErrorCode.controllerAlreadyInitialized]
/// - "The MobileScannerController is already running. Stop it before starting
/// again." That happens whenever:
///
///  * a `stop()` is not awaited before the next `start()` (the Dart state flips
///    to "stopped" immediately, the native teardown is still in flight),
///  * a scan screen is left while its controller is still tearing down and the
///    next scan screen starts its own controller,
///  * two `start()` calls race, e.g. `MobileScanner`'s `autoStart` plus a
///    manual start.
///
/// `start()` does not throw that error, it stores it in `value.error`, which
/// makes the `MobileScanner` widget render its error builder and keep rendering
/// it until a start succeeds - which is why the screen stays stuck on the
/// error instead of recovering by itself.
///
/// These helpers serialize all start/stop work on a controller, wait out an
/// in-flight start, and release an orphaned platform session before retrying.
extension SafeScannerController on MobileScannerController {
  /// Whether the camera is currently delivering frames.
  bool get isCameraRunning => value.isRunning;

  /// Starts the camera, unless it is already running. Never throws.
  Future<void> safeStart() => _serialize(_startCamera);

  /// Stops the camera, unless it is already stopped. Never throws.
  Future<void> safeStop() => _serialize(_stopCamera);

  /// Stops and starts the camera again. Use this to recover from an error.
  Future<void> safeRestart() => _serialize(() async {
        await _stopCamera();
        await _releasePlatformSession();
        await _startCamera();
      });

  /// Stops the camera and releases the controller. Safe to call more than once.
  Future<void> safeDispose() => _serialize(() async {
        await _stopCamera();
        await dispose();
      });

  Future<void> _serialize(Future<void> Function() action) {
    final Future<void> next =
        (_pendingCameraWork[this] ?? Future<void>.value()).then((_) => action())
            .catchError((Object error) {
      // A camera that refuses to start already reports itself through
      // `value.error`, which the error builder renders. Nothing to add here.
      debugPrint('MobileScanner: $error');
    });

    _pendingCameraWork[this] = next;

    return next;
  }

  Future<void> _startCamera() async {
    await _awaitPendingStart();

    if (value.isRunning) {
      return;
    }

    await start();

    if (value.error?.errorCode !=
        MobileScannerErrorCode.controllerAlreadyInitialized) {
      return;
    }

    // A previous camera session still owns the platform texture. Release it,
    // otherwise every following start keeps failing with the same error.
    await _releasePlatformSession();
    await start();
  }

  Future<void> _stopCamera() async {
    await _awaitPendingStart();

    if (!value.isRunning) {
      return;
    }

    await stop();
  }

  /// Waits for a start that is already in flight, so the next call does not
  /// run into [MobileScannerErrorCode.controllerInitializing].
  Future<void> _awaitPendingStart() async {
    if (!value.isStarting) {
      return;
    }

    final Stopwatch elapsed = Stopwatch()..start();

    while (value.isStarting && elapsed.elapsed < _startTimeout) {
      await Future<void>.delayed(_pollInterval);
    }
  }

  /// Hands the platform camera session back, whoever started it.
  ///
  /// This is forced on purpose: the session is released exactly when the Dart
  /// side has lost track of it, so the unforced stop would return without
  /// doing anything and the next start would fail again.
  Future<void> _releasePlatformSession() async {
    try {
      if (MobileScannerPlatform.instance
          case final MethodChannelMobileScanner implementation) {
        await implementation.stop(force: true);
      } else {
        await MobileScannerPlatform.instance.stop();
      }
    } on Exception catch (error) {
      debugPrint('MobileScanner: releasing the camera session failed: $error');
    }

    // Give the native camera a moment to unbind before binding it again.
    await Future<void>.delayed(const Duration(milliseconds: 200));
  }
}
