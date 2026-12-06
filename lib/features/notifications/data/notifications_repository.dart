import 'package:dio/dio.dart';

import 'package:easytrip/core/error/failure.dart';
import 'package:easytrip/core/network/dio_error_mapper.dart';
import 'package:easytrip/core/utils/result.dart';

class AppNotification {
  const AppNotification(
      {required this.id,
      required this.event,
      required this.title,
      required this.body,
      this.at});

  factory AppNotification.fromJson(Map<String, dynamic> j) => AppNotification(
        id: j['id'].toString(),
        event: j['event'] as String? ?? '',
        title: j['subject'] as String? ?? '',
        body: j['body'] as String? ?? '',
        at: DateTime.tryParse(j['created_at'] as String? ?? '')?.toLocal(),
      );

  final String id;
  final String event;
  final String title;
  final String body;
  final DateTime? at;
}

class NotificationsRepository {
  NotificationsRepository(this._dio);
  final Dio _dio;

  /// GET /notifications/?inbox=1 — one entry per event (newest first).
  Future<Result<List<AppNotification>>> inbox() async {
    try {
      final res = await _dio
          .get<dynamic>('/notifications/', queryParameters: {'inbox': 1});
      final data = res.data;
      final List rows =
          data is List ? data : (data['results'] as List? ?? const []);
      return Ok(rows
          .map((e) => AppNotification.fromJson(e as Map<String, dynamic>))
          .toList());
    } on DioException catch (e) {
      return Err(failureFromException(mapDioException(e)));
    }
  }

  /// POST /notifications/devices/ — call with the FCM token once Firebase
  /// Messaging is configured (needs google-services.json / GoogleService-Info.plist).
  Future<Result<void>> registerDevice(
      {required String token, required String platform}) async {
    try {
      await _dio.post<dynamic>('/notifications/devices/',
          data: {'token': token, 'platform': platform});
      return const Ok(null);
    } on DioException catch (e) {
      return Err(failureFromException(mapDioException(e)));
    }
  }
}

/// GET/PUT /notifications/preferences/ — message language and channels.
class NotificationPrefs {
  const NotificationPrefs({
    required this.language,
    required this.email,
    required this.sms,
    required this.whatsapp,
    required this.push,
  });

  factory NotificationPrefs.fromJson(Map<String, dynamic> j) =>
      NotificationPrefs(
        language: j['language'] as String? ?? 'en',
        email: j['email_enabled'] as bool? ?? true,
        sms: j['sms_enabled'] as bool? ?? true,
        whatsapp: j['whatsapp_enabled'] as bool? ?? true,
        push: j['push_enabled'] as bool? ?? true,
      );

  final String language; // en | fr
  final bool email;
  final bool sms;
  final bool whatsapp;
  final bool push;

  NotificationPrefs copyWith(
          {String? language,
          bool? email,
          bool? sms,
          bool? whatsapp,
          bool? push}) =>
      NotificationPrefs(
        language: language ?? this.language,
        email: email ?? this.email,
        sms: sms ?? this.sms,
        whatsapp: whatsapp ?? this.whatsapp,
        push: push ?? this.push,
      );

  Map<String, dynamic> toJson() => {
        'language': language,
        'email_enabled': email,
        'sms_enabled': sms,
        'whatsapp_enabled': whatsapp,
        'push_enabled': push,
      };
}

class NotificationPrefsRepository {
  NotificationPrefsRepository(this._dio);
  final Dio _dio;

  Future<Result<NotificationPrefs>> get() async {
    try {
      final res =
          await _dio.get<Map<String, dynamic>>('/notifications/preferences/');
      return Ok(NotificationPrefs.fromJson(res.data!));
    } on DioException catch (e) {
      return Err(failureFromException(mapDioException(e)));
    }
  }

  Future<Result<NotificationPrefs>> save(NotificationPrefs prefs) async {
    try {
      final res = await _dio.put<Map<String, dynamic>>(
          '/notifications/preferences/',
          data: prefs.toJson());
      return Ok(NotificationPrefs.fromJson(res.data!));
    } on DioException catch (e) {
      return Err(failureFromException(mapDioException(e)));
    }
  }
}
