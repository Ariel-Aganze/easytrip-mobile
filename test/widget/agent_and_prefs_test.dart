import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:easytrip/core/di/injector.dart';
import 'package:easytrip/core/error/failure.dart';
import 'package:easytrip/core/utils/result.dart';
import 'package:easytrip/features/account/presentation/pages/account_page.dart';
import 'package:easytrip/features/notifications/data/notifications_repository.dart';
import 'package:easytrip/features/scanner/data/agent_trips_repository.dart';
import 'package:easytrip/features/scanner/presentation/pages/agent_trips_page.dart';

import 'helpers.dart';

class _FakeTrips extends AgentTripsRepository {
  _FakeTrips() : super(Dio());
  @override
  Future<Result<List<AgentTrip>>> forDay(DateTime day) async => Ok([
        AgentTrip.fromJson(const {
          'id': 't1',
          'operator_name': 'Volcano Express',
          'route_label': 'Goma → Kigali',
          'vehicle_registration': 'CD-123',
          'driver_name': 'Jean',
          'departure_datetime': '2026-12-08T07:00:00Z',
          'departure_local': '2026-12-08T09:00:00+02:00',
          'status': 'PUBLISHED',
          'tickets_total': 3,
          'tickets_boarded': 1,
        }),
      ]);
  @override
  Future<Result<List<ManifestPassenger>>> manifest(String tripId) async =>
      const Ok([
        ManifestPassenger(
            name: 'Ariel Aganze',
            seat: '1',
            ticketNumber: 'TKT-1',
            status: 'USED',
            boarded: true),
        ManifestPassenger(
            name: 'Joel Mapendo',
            seat: '14',
            ticketNumber: 'TKT-2',
            status: 'VALID',
            boarded: false),
      ]);
}

class _FakePrefs extends NotificationPrefsRepository {
  _FakePrefs({this.fail = false}) : super(Dio());
  final bool fail;
  final saved = <NotificationPrefs>[];
  @override
  Future<Result<NotificationPrefs>> get() async => const Ok(NotificationPrefs(
      language: 'en', email: true, sms: true, whatsapp: true, push: true));
  @override
  Future<Result<NotificationPrefs>> save(NotificationPrefs prefs) async {
    saved.add(prefs);
    return fail
        ? const Err(ValidationFailure(message: 'Server said no.'))
        : Ok(prefs);
  }
}

Finder _icon(String label) =>
    find.byWidgetPredicate((w) => w is Icon && w.semanticLabel == label);

void main() {
  setUp(() => sl.allowReassignment = true);
  tearDown(() => sl.reset());

  testWidgets('agent sees departure city time, counts and manifest',
      (tester) async {
    sl.registerSingleton<AgentTripsRepository>(_FakeTrips());
    await tester.pumpWidget(localized(const AgentTripsPage()));
    await tester.pumpAndSettle();
    expect(find.text('09:00'), findsOneWidget); // Goma time, not the phone's
    expect(find.text('UTC+2'), findsOneWidget);
    expect(find.text('1/3 boarded'), findsOneWidget);

    await tester.tap(find.text('Goma → Kigali'));
    await tester.pumpAndSettle();
    expect(find.text('Ariel Aganze'), findsOneWidget);
    expect(_icon('Boarded'), findsOneWidget);
    expect(_icon('Not yet boarded'), findsOneWidget);
  });

  testWidgets('notification preferences save, and roll back on failure',
      (tester) async {
    final ok = _FakePrefs();
    sl.registerSingleton<NotificationPrefsRepository>(ok);
    await tester.pumpWidget(localized(const Scaffold(
        body: SingleChildScrollView(child: NotificationPrefsCard()))));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(SwitchListTile, 'SMS'));
    await tester.pumpAndSettle();
    expect(ok.saved.single.sms, isFalse);
    expect(find.text('Preferences saved'), findsOneWidget);

    final bad = _FakePrefs(fail: true);
    sl.registerSingleton<NotificationPrefsRepository>(bad);
    await tester.tap(find.widgetWithText(SwitchListTile, 'Email'));
    await tester.pumpAndSettle();
    expect(find.text('Server said no.'), findsOneWidget);
    final email = tester
        .widget<SwitchListTile>(find.widgetWithText(SwitchListTile, 'Email'));
    expect(email.value, isTrue); // restored
  });
}
