import 'package:dio/dio.dart';

import 'package:easytrip/core/error/failure.dart';
import 'package:easytrip/core/network/dio_error_mapper.dart';
import 'package:easytrip/core/utils/city_time.dart';
import 'package:easytrip/core/utils/result.dart';

/// A departure the agent boards (GET /agent/trips/).
class AgentTrip {
  const AgentTrip({
    required this.id,
    required this.operatorName,
    required this.routeLabel,
    required this.vehicle,
    required this.departure,
    required this.offset,
    required this.boarded,
    required this.expected,
    required this.completed,
    this.driverName,
  });

  factory AgentTrip.fromJson(Map<String, dynamic> j) {
    final local = j['departure_local'] as String?;
    final off = local == null
        ? null
        : RegExp(r'([+-])(\d{2}):(\d{2})$').firstMatch(local);
    return AgentTrip(
      id: j['id'].toString(),
      operatorName: j['operator_name'] as String? ?? '',
      routeLabel: j['route_label'] as String? ?? '',
      vehicle: j['vehicle_registration'] as String? ?? '',
      driverName: j['driver_name'] as String?,
      departure: cityTimeFromJson(j, 'departure_local', 'departure_datetime') ??
          DateTime.fromMillisecondsSinceEpoch(0),
      offset: off == null
          ? ''
          : 'UTC${off.group(1)}${int.parse(off.group(2)!)}'
              '${off.group(3) == '00' ? '' : ':${off.group(3)}'}',
      boarded: (j['tickets_boarded'] as num?)?.toInt() ?? 0,
      expected: (j['tickets_total'] as num?)?.toInt() ?? 0,
      completed: j['status'] == 'COMPLETED',
    );
  }

  final String id;
  final String operatorName;
  final String routeLabel;
  final String vehicle;
  final String? driverName;

  /// Departure city's wall-clock time (display only).
  final DateTime departure;
  final String offset; // "UTC+2"
  final int boarded;
  final int expected;
  final bool completed;
}

/// One line of GET /operator/trips/{id}/manifest/.
class ManifestPassenger {
  const ManifestPassenger({
    required this.name,
    required this.seat,
    required this.ticketNumber,
    required this.status,
    required this.boarded,
  });

  factory ManifestPassenger.fromJson(Map<String, dynamic> j) =>
      ManifestPassenger(
        name: j['passenger_name'] as String? ?? '',
        seat: j['seat_number']?.toString() ?? '',
        ticketNumber: j['ticket_number'] as String? ?? '',
        status: j['status'] as String? ?? '',
        boarded: j['checked_in'] as bool? ?? false,
      );

  final String name;
  final String seat;
  final String ticketNumber;
  final String status; // VALID | USED | CANCELLED | NO_SHOW
  final bool boarded;
}

class AgentTripsRepository {
  AgentTripsRepository(this._dio);
  final Dio _dio;

  /// Departures on [day] (the departure city's date).
  Future<Result<List<AgentTrip>>> forDay(DateTime day) async {
    final d = '${day.year.toString().padLeft(4, '0')}-'
        '${day.month.toString().padLeft(2, '0')}-'
        '${day.day.toString().padLeft(2, '0')}';
    try {
      final res = await _dio
          .get<dynamic>('/agent/trips/', queryParameters: {'date': d});
      final data = res.data;
      final List rows =
          data is List ? data : (data['results'] as List? ?? const []);
      return Ok(rows
          .map((e) => AgentTrip.fromJson(e as Map<String, dynamic>))
          .toList());
    } on DioException catch (e) {
      return Err(failureFromException(mapDioException(e)));
    }
  }

  Future<Result<List<ManifestPassenger>>> manifest(String tripId) async {
    try {
      final res = await _dio
          .get<Map<String, dynamic>>('/operator/trips/$tripId/manifest/');
      final rows = res.data?['passengers'] as List? ?? const [];
      return Ok(rows
          .map((e) => ManifestPassenger.fromJson(e as Map<String, dynamic>))
          .toList());
    } on DioException catch (e) {
      return Err(failureFromException(mapDioException(e)));
    }
  }
}
