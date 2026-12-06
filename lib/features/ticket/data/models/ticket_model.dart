import 'package:easytrip/core/utils/city_time.dart';
import 'package:easytrip/core/utils/money_formatter.dart';
import 'package:easytrip/features/ticket/domain/entities/ticket.dart';
import 'package:easytrip/features/ticket/domain/entities/ticket_status.dart';

/// Wire model for ticketing TicketSerializer.
class TicketModel {
  const TicketModel({
    required this.id,
    required this.ticketNumber,
    required this.bookingReference,
    required this.origin,
    required this.destination,
    required this.departureDatetime,
    required this.operatorName,
    required this.vehicle,
    required this.passengerName,
    required this.seatNumber,
    required this.amount,
    required this.currency,
    required this.paymentStatus,
    required this.status,
    required this.qrToken,
    this.issuedAt,
    this.usedAt,
  });

  final String id;
  final String ticketNumber;
  final String bookingReference;
  final String origin;
  final String destination;
  final String departureDatetime;
  final String operatorName;
  final String vehicle;
  final String passengerName;
  final String seatNumber;
  final String amount;
  final String currency;
  final String paymentStatus;
  final String status;
  final String qrToken;
  final String? issuedAt;
  final String? usedAt;

  factory TicketModel.fromJson(Map<String, dynamic> json) {
    return TicketModel(
      id: json['id'].toString(),
      ticketNumber: json['ticket_number'] as String? ?? '',
      bookingReference: json['booking_reference'] as String? ?? '',
      origin: json['origin'] as String? ?? '',
      destination: json['destination'] as String? ?? '',
      // Departure city's wall-clock time (older cached copies hold UTC).
      departureDatetime:
          (json['departure_local'] ?? json['departure_datetime']) as String? ??
              '',
      operatorName: json['operator_name'] as String? ?? '',
      vehicle: json['vehicle'] as String? ?? '',
      passengerName: json['passenger_name'] as String? ?? '',
      seatNumber: json['seat_number'] as String? ?? '',
      amount: json['amount']?.toString() ?? '0',
      currency: json['currency'] as String? ?? '',
      paymentStatus: json['payment_status'] as String? ?? '',
      status: json['status'] as String? ?? 'VALID',
      qrToken: json['qr_token'] as String? ?? '',
      issuedAt: json['issued_at'] as String?,
      usedAt: json['used_at'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'ticket_number': ticketNumber,
        'booking_reference': bookingReference,
        'origin': origin,
        'destination': destination,
        'departure_local': departureDatetime,
        'operator_name': operatorName,
        'vehicle': vehicle,
        'passenger_name': passengerName,
        'seat_number': seatNumber,
        'amount': amount,
        'currency': currency,
        'payment_status': paymentStatus,
        'status': status,
        'qr_token': qrToken,
        'issued_at': issuedAt,
        'used_at': usedAt,
      };

  Ticket toEntity() {
    return Ticket(
      id: id,
      ticketNumber: ticketNumber,
      bookingReference: bookingReference,
      origin: origin,
      destination: destination,
      departure: parseCityTime(departureDatetime) ??
          DateTime.fromMillisecondsSinceEpoch(0),
      operatorName: operatorName,
      vehicle: vehicle,
      passengerName: passengerName,
      seatNumber: seatNumber,
      amount: Money.parse(amount),
      currency: currency,
      paymentStatus: paymentStatus,
      status: TicketStatus.fromApi(status),
      qrToken: qrToken,
      issuedAt:
          issuedAt != null ? DateTime.tryParse(issuedAt!)?.toLocal() : null,
      usedAt: usedAt != null ? DateTime.tryParse(usedAt!)?.toLocal() : null,
    );
  }
}
