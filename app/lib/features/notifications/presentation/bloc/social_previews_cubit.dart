import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/storage/app_database.dart';

/// Persistence key in `AppSettingEntries` for the device-level social
/// notification previews toggle.
const kSocialPreviewsSettingKey = 'social_notification_previews';

/// Persistence seam for [SocialPreviewsCubit].
abstract interface class SocialPreviewsStore {
  Future<bool?> read();
  Future<void> write(bool enabled);
}

class DatabaseSocialPreviewsStore implements SocialPreviewsStore {
  DatabaseSocialPreviewsStore(this._database);

  final AppDatabase _database;

  @override
  Future<bool?> read() async {
    final raw = await _database.readSetting(kSocialPreviewsSettingKey);
    if (raw == null) return null;
    return raw == 'true';
  }

  @override
  Future<void> write(bool enabled) => _database.writeSetting(
    kSocialPreviewsSettingKey,
    enabled ? 'true' : 'false',
  );
}

/// Device-level preference controlling whether social activity banners show
/// actor names and action details (`true`, default) or generic privacy copy
/// (`false`). Encrypted direct messages always remain strictly private.
class SocialPreviewsCubit extends Cubit<bool> {
  SocialPreviewsCubit(this._store) : super(true);

  final SocialPreviewsStore _store;

  Future<void> load() async {
    try {
      final saved = await _store.read();
      if (!isClosed && saved != null && saved != state) {
        emit(saved);
      }
    } on Object {
      // Keep default on storage read failure.
    }
  }

  Future<void> setEnabled(bool enabled) async {
    if (isClosed || state == enabled) return;
    emit(enabled);
    try {
      await _store.write(enabled);
    } on Object {
      // Best-effort persistence; keep in-memory state.
    }
  }
}

/// Safely reads [SocialPreviewsCubit] from [context], returning `null` in
/// standalone widget tests that do not provide it.
SocialPreviewsCubit? maybeReadSocialPreviewsCubit(BuildContext context) {
  try {
    return BlocProvider.of<SocialPreviewsCubit>(context, listen: false);
  } on Object {
    return null;
  }
}
