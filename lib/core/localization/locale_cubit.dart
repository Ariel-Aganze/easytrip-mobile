import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Holds the app's current [Locale] and lets the user switch EN ↔ FR.
///
/// Starts in the phone's language (French if the phone is in French), and
/// remembers the user's choice across launches when [storage] is given.
class LocaleCubit extends Cubit<Locale> {
  LocaleCubit({FlutterSecureStorage? storage, Locale? initial})
      : _storage = storage,
        super(initial ?? _deviceDefault());

  static const supported = [Locale('en'), Locale('fr')];
  static const _key = 'easytrip.locale';

  final FlutterSecureStorage? _storage;

  static Locale _deviceDefault() =>
      PlatformDispatcher.instance.locale.languageCode == 'fr'
          ? const Locale('fr')
          : const Locale('en');

  /// Restores the saved choice (call once at startup).
  Future<void> load() async {
    try {
      final saved = await _storage?.read(key: _key);
      if (saved == 'en' || saved == 'fr') emit(Locale(saved!));
    } catch (_) {
      // Unreadable storage: keep the device default.
    }
  }

  void toggle() => setLocale(
        state.languageCode == 'en' ? const Locale('fr') : const Locale('en'),
      );

  void setLocale(Locale locale) {
    emit(locale);
    _storage?.write(key: _key, value: locale.languageCode).catchError((_) {});
  }
}
