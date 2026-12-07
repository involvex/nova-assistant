import 'package:flutter/services.dart';

/// True for APKs built with `flutter build --flavor foss` (no proprietary
/// Android inference dependencies in the native classpath).
bool get isFossDistribution => appFlavor == 'foss';

/// Blocks MediaPipe `.task` imports on the foss distribution.
String? fossTaskModelBlockedMessage(String fileExtensionLowerCase) {
  if (!isFossDistribution || fileExtensionLowerCase != '.task') {
    return null;
  }

  return 'MediaPipe .task models are not available in the F-Droid (foss) build. '
      'Use a .litertlm model instead.';
}
