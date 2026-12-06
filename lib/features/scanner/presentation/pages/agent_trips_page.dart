import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import 'package:easytrip/core/di/injector.dart';
import 'package:easytrip/core/router/app_routes.dart';
import 'package:easytrip/core/utils/result.dart';
import 'package:easytrip/features/scanner/data/agent_trips_repository.dart';
import 'package:easytrip/l10n/app_localizations.dart';

/// Boarding agent: a day's departures with boarding progress; tap one for
/// its passenger list. Times are the departure city's local time.
class AgentTripsPage extends StatefulWidget {
  const AgentTripsPage({super.key});

  @override
  State<AgentTripsPage> createState() => _AgentTripsPageState();
}

class _AgentTripsPageState extends State<AgentTripsPage> {
  DateTime _day = DateUtils.dateOnly(DateTime.now());
  late Future<Result<List<AgentTrip>>> _future = _load();

  Future<Result<List<AgentTrip>>> _load() =>
      sl<AgentTripsRepository>().forDay(_day);

  void _select(DateTime day) => setState(() {
        _day = DateUtils.dateOnly(day);
        _future = _load();
      });

  Future<void> _refresh() async {
    final next = _load();
    setState(() => _future = next);
    await next;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final today = DateUtils.dateOnly(DateTime.now());
    final tomorrow = today.add(const Duration(days: 1));
    final lang = Localizations.localeOf(context).toString();
    final isOther = _day != today && _day != tomorrow;

    return Scaffold(
      appBar: AppBar(title: Text(l10n.agentTripsTitle)),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          await context.push(AppRoutes.scanner);
          if (mounted) _refresh(); // counts changed after scanning
        },
        icon: const Icon(Icons.qr_code_scanner),
        label: Text(l10n.scanAction),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Wrap(spacing: 8, children: [
            ChoiceChip(
                label: Text(l10n.agentToday),
                selected: _day == today,
                onSelected: (_) => _select(today)),
            ChoiceChip(
                label: Text(l10n.agentTomorrow),
                selected: _day == tomorrow,
                onSelected: (_) => _select(tomorrow)),
            ActionChip(
              avatar: const Icon(Icons.calendar_today, size: 16),
              label: Text(isOther
                  ? DateFormat.yMMMd(lang).format(_day)
                  : l10n.agentPickDate),
              onPressed: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: _day,
                  firstDate: today.subtract(const Duration(days: 30)),
                  lastDate: today.add(const Duration(days: 90)),
                );
                if (picked != null) _select(picked);
              },
            ),
          ]),
        ),
        Expanded(
          child: FutureBuilder<Result<List<AgentTrip>>>(
            future: _future,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              return RefreshIndicator(
                onRefresh: _refresh,
                child: switch (snap.data!) {
                  Err(failure: final f) => ListView(children: [
                      Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(f.message, textAlign: TextAlign.center)),
                    ]),
                  Ok(value: final trips) when trips.isEmpty =>
                    ListView(children: [
                      Padding(
                        padding: const EdgeInsets.all(48),
                        child: Text(l10n.agentTripsEmpty,
                            textAlign: TextAlign.center),
                      ),
                    ]),
                  Ok(value: final trips) => ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                      itemCount: trips.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (_, i) => _TripCard(trip: trips[i]),
                    ),
                },
              );
            },
          ),
        ),
      ]),
    );
  }
}

class _TripCard extends StatelessWidget {
  const _TripCard({required this.trip});
  final AgentTrip trip;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final time = DateFormat.Hm().format(trip.departure);
    final done = trip.expected > 0 && trip.boarded >= trip.expected;
    return Card(
      margin: EdgeInsets.zero,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          showDragHandle: true,
          builder: (_) => _ManifestSheet(trip: trip),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Text(time,
                  style: theme.textTheme.titleLarge
                      ?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(width: 6),
              Text(trip.offset, style: theme.textTheme.labelSmall),
              const SizedBox(width: 12),
              Expanded(
                child: Text(trip.routeLabel,
                    style: theme.textTheme.titleMedium,
                    overflow: TextOverflow.ellipsis),
              ),
              if (trip.completed)
                Chip(
                    label: Text(l10n.agentCompleted),
                    visualDensity: VisualDensity.compact),
            ]),
            const SizedBox(height: 4),
            Text(
              [
                trip.operatorName,
                trip.vehicle,
                if (trip.driverName != null) l10n.agentDriver(trip.driverName!),
              ].join(' · '),
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(
                child: LinearProgressIndicator(
                  value: trip.expected == 0 ? 0 : trip.boarded / trip.expected,
                  minHeight: 6,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              const SizedBox(width: 12),
              Text(l10n.agentBoardedCount(trip.boarded, trip.expected),
                  style: theme.textTheme.labelLarge?.copyWith(
                      color: done ? theme.colorScheme.primary : null,
                      fontWeight: FontWeight.w600)),
            ]),
          ]),
        ),
      ),
    );
  }
}

class _ManifestSheet extends StatelessWidget {
  const _ManifestSheet({required this.trip});
  final AgentTrip trip;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      maxChildSize: 0.95,
      builder: (context, scroll) => Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: Row(children: [
            Expanded(
              child: Text('${l10n.manifestTitle} · ${trip.routeLabel}',
                  style: theme.textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w700)),
            ),
            Text(l10n.agentBoardedCount(trip.boarded, trip.expected)),
          ]),
        ),
        Expanded(
          child: FutureBuilder<Result<List<ManifestPassenger>>>(
            future: sl<AgentTripsRepository>().manifest(trip.id),
            builder: (context, snap) {
              if (!snap.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              return switch (snap.data!) {
                Err(failure: final f) => Center(child: Text(f.message)),
                Ok(value: final rows) when rows.isEmpty =>
                  Center(child: Text(l10n.manifestEmpty)),
                Ok(value: final rows) => ListView.separated(
                    controller: scroll,
                    itemCount: rows.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      final p = rows[i];
                      final cancelled = p.status == 'CANCELLED';
                      return ListTile(
                        leading: CircleAvatar(child: Text(p.seat)),
                        title: Text(p.name,
                            style: cancelled
                                ? const TextStyle(
                                    decoration: TextDecoration.lineThrough)
                                : null),
                        subtitle: Text(p.ticketNumber),
                        trailing: cancelled
                            ? Text(l10n.manifestCancelled,
                                style:
                                    TextStyle(color: theme.colorScheme.error))
                            : p.boarded
                                ? Icon(Icons.check_circle,
                                    color: theme.colorScheme.primary,
                                    semanticLabel: l10n.manifestBoarded)
                                : Icon(Icons.radio_button_unchecked,
                                    semanticLabel: l10n.manifestWaiting),
                      );
                    },
                  ),
              };
            },
          ),
        ),
      ]),
    );
  }
}
