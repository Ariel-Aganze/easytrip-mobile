// Full booking journey on a real device/emulator against a running backend:
//
//   (backend) python manage.py seed_demo --reset && python manage.py runserver 0.0.0.0:8000
//             (PAYMENT_PROVIDER=mock)
//   (here)    flutter test integration_test -d emulator-5554 \
//               --dart-define=API_BASE_URL=http://10.0.2.2:8000/api/v1
//
// Log in → search → pick a seat → pay with Mobile Money → (mock provider's
// signed webhook) → payment confirmed → QR ticket → an agent scans it → the
// ticket shows as used.
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'package:easytrip/core/config/app_config.dart';
import 'package:easytrip/core/di/injector.dart';
import 'package:easytrip/core/network/api_client.dart';
import 'package:easytrip/features/booking/presentation/pages/payment_status_page.dart';
import 'package:easytrip/features/search/presentation/widgets/trip_card.dart';
import 'package:easytrip/main.dart' as app;

const _password = 'Demo-Passw0rd!';
const _webhookSecret = String.fromEnvironment('PAYMENTS_WEBHOOK_SECRET',
    defaultValue: 'dev-webhook-secret');

/// Pumps frames until [finder] matches (spinners and countdowns mean the
/// app never "settles").
Future<void> pumpUntil(WidgetTester tester, Finder finder,
    {Duration timeout = const Duration(seconds: 30)}) async {
  final end = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(end)) {
    await tester.pump(const Duration(milliseconds: 200));
    if (finder.evaluate().isNotEmpty) return;
  }
  throw TestFailure('Timed out waiting for $finder');
}

Future<void> tapWhenShown(WidgetTester tester, Finder finder) async {
  await pumpUntil(tester, finder);
  await tester.ensureVisible(finder.first);
  await tester.pump(const Duration(milliseconds: 300));
  await tester.tap(finder.first);
  await tester.pump(const Duration(milliseconds: 300));
}

Future<Dio> _apiAs(String phone) async {
  final dio = Dio(BaseOptions(baseUrl: AppConfig.apiBaseUrl));
  final res = await dio.post<Map<String, dynamic>>('/auth/login/',
      data: {'phone_number': phone, 'password': _password});
  dio.options.headers['Authorization'] = 'Bearer ${res.data!['access']}';
  return dio;
}

List _rows(dynamic data) => data is List ? data : data['results'] as List;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('customer books, pays, gets a QR ticket that an agent scans',
      (tester) async {
    // Start logged out, with no cached tickets.
    await const FlutterSecureStorage(
            aOptions: AndroidOptions(encryptedSharedPreferences: true))
        .deleteAll();

    // A day with a Goma → Kigali departure (seed_demo creates several).
    final customerApi = await _apiAs('+243900000004');
    final cities = _rows((await customerApi.get<dynamic>('/geo/cities/')).data)
        .cast<Map<String, dynamic>>();
    String cityId(String name) =>
        cities.firstWhere((c) => c['name'] == name)['id'] as String;
    DateTime? day;
    for (var i = 0; i < 10 && day == null; i++) {
      final d = DateTime.now().add(Duration(days: i));
      final iso = d.toIso8601String().substring(0, 10);
      final res = await customerApi.get<dynamic>('/search/trips/',
          queryParameters: {
            'origin': cityId('Goma'),
            'destination': cityId('Kigali'),
            'date': iso
          });
      if (_rows(res.data).isNotEmpty) day = DateTime(d.year, d.month, d.day);
    }
    expect(day, isNotNull, reason: 'run seed_demo --reset first');

    app.main();

    // ---- Log in
    await pumpUntil(tester, find.text('Log in'));
    await tester.enterText(
        find.widgetWithText(TextField, 'Phone number'), '900000004');
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Password'), _password);
    await tester.tap(find.widgetWithText(FilledButton, 'Log in'));

    // ---- Search Goma → Kigali on that day
    await tapWhenShown(tester, find.text('Select a city'));
    await tapWhenShown(tester, find.widgetWithText(ListTile, 'Goma'));
    await tapWhenShown(tester, find.text('Select a city'));
    await tapWhenShown(tester, find.widgetWithText(ListTile, 'Kigali'));
    await tapWhenShown(tester, find.byIcon(Icons.calendar_today_outlined));
    await tapWhenShown(tester, find.byIcon(Icons.edit_outlined));
    final mm = day!.month.toString().padLeft(2, '0');
    final dd = day.day.toString().padLeft(2, '0');
    await tester.enterText(
        find.descendant(
            of: find.byType(Dialog), matching: find.byType(TextField)),
        '$mm/$dd/${day.year}');
    await tester.tap(find.text('OK'));
    await tapWhenShown(tester, find.text('Search trips'));

    // ---- First result → choose any free seat → continue
    await tapWhenShown(tester, find.byType(TripCard));
    await pumpUntil(tester, find.text('Continue'));
    final seats = find.byWidgetPredicate((w) =>
        w is Material &&
        w.key is ValueKey<String> &&
        (w.key! as ValueKey<String>).value.startsWith('seat-'));
    if (seats.evaluate().isNotEmpty) {
      final free = seats.evaluate().firstWhere((e) {
        final ink = find
            .descendant(
                of: find.byWidget(e.widget), matching: find.byType(InkWell))
            .evaluate()
            .first
            .widget as InkWell;
        return ink.onTap != null;
      });
      await tester.ensureVisible(find.byWidget(free.widget));
      await tester.tap(find.byWidget(free.widget));
      await tester.pump(const Duration(milliseconds: 300));
    }
    await tapWhenShown(tester, find.widgetWithText(FilledButton, 'Continue'));

    // ---- Checkout is pre-filled from the profile: pay
    await tapWhenShown(tester, find.textContaining('Pay '));

    // ---- The operator network confirms (signed mock webhook)
    await pumpUntil(tester, find.byType(PaymentStatusPage));
    final page =
        tester.widget<PaymentStatusPage>(find.byType(PaymentStatusPage));
    final paymentId = page.paymentId;
    final bookingRef = page.bookingReference;
    final payment = (await sl<ApiClient>()
            .dio
            .get<Map<String, dynamic>>('/payments/$paymentId/'))
        .data!;
    final body = jsonEncode({
      'event_id': 'it-$paymentId-${DateTime.now().millisecondsSinceEpoch}',
      'kind': 'payment',
      'reference': payment['reference'],
      'status': 'SUCCESS',
    });
    final signature =
        Hmac(sha256, utf8.encode(_webhookSecret)).convert(utf8.encode(body));
    await Dio(BaseOptions(baseUrl: AppConfig.apiBaseUrl)).post<dynamic>(
      '/payments/webhooks/mock/',
      data: body,
      options: Options(
          contentType: 'application/json',
          headers: {'X-Signature': signature.toString()}),
    );

    await pumpUntil(tester, find.text('Payment confirmed!'),
        timeout: const Duration(seconds: 60));
    await tester.tap(find.text('Done'));

    // ---- The ticket, with its QR code, valid
    final tickets = _rows((await customerApi.get<dynamic>('/tickets/')).data)
        .cast<Map<String, dynamic>>();
    final ticket =
        tickets.firstWhere((t) => t['booking_reference'] == bookingRef);
    expect(ticket['status'], 'VALID');
    final ticketPath = '/tickets/${ticket['id']}';
    final router = GoRouter.of(tester.element(find.byType(Scaffold).first));
    router.push(ticketPath);
    await pumpUntil(tester, find.byType(QrImageView));

    // ---- Boarding: the agent scans it; the app shows it as used
    final agentApi = await _apiAs('+243900000003');
    final scanned = await agentApi.post<Map<String, dynamic>>(
        '/tickets/validate/',
        data: {'qr_token': ticket['qr_token']});
    expect(scanned.statusCode, 200);

    // Reopening the ticket (no manual refresh) shows the new status.
    router.pop();
    await tester.pump(const Duration(seconds: 1));
    router.push(ticketPath);
    await pumpUntil(tester, find.text('This ticket has already been used.'));
  });
}
