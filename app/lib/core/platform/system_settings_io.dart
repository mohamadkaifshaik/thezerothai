import 'package:flutter/foundation.dart';
import 'package:photo_manager/photo_manager.dart';

/// Whether [openSystemSettings] opens anything here: Android and iOS.
bool get canOpenSystemSettings =>
    defaultTargetPlatform == TargetPlatform.android ||
    defaultTargetPlatform == TargetPlatform.iOS;

/// Opens the app's page in the system settings (its permissions).
Future<void> openSystemSettings() => PhotoManager.openSetting();
