import 'dart:async';

import '../models/my_queue.dart';
import 'my_queue_repository.dart';

/// The situations a patient can be in, for the sample source (demos, screenshots, tests).
enum SampleQueueScenario { booked, waiting, called, inService, skipped, delayed, paused, completed, none, family }

/// Made-up "My queue" for building and showing the page before the RHU has visits.
/// Everyone is a made-up first name; no real patients. Shown with "Sample numbers".
class SampleMyQueueSource implements MyQueueSource {
  const SampleMyQueueSource({this.scenario = SampleQueueScenario.waiting});

  final SampleQueueScenario scenario;

  @override
  bool get isSample => true;

  static const _route = ['Vital Signs', 'PhilHealth and Assessment', 'Consultation', 'Pharmacy'];

  static List<RouteStop> _stops(int done) => [
    for (final (i, name) in _route.indexed) RouteStop(name: name, done: i < done),
  ];

  /// 9:24 AM Philippine time today, as the page shows it.
  static DateTime _at(int hour, int minute) {
    final now = DateTime.now().toUtc().add(const Duration(hours: 8));
    return DateTime.utc(now.year, now.month, now.day, hour, minute);
  }

  static MyQueueCard _card(SampleQueueScenario s, {String person = 'Ana', String label = 'A-016'}) {
    const service = 'General Medicine / Consultation';
    return switch (s) {
      SampleQueueScenario.booked => MyQueueCard(
        personName: person,
        queueLabel: label,
        serviceName: service,
        stage: QueueStage.booked,
        stationName: _route[0],
        stops: _stops(0),
        stepNumber: 1,
        peopleAhead: 2,
        bookedFor: _at(9, 24),
        estimatedTurn: _at(9, 24),
        referenceNo: 'IQ-000123',
      ),
      SampleQueueScenario.called => MyQueueCard(
        personName: person,
        queueLabel: label,
        serviceName: service,
        stage: QueueStage.called,
        stationName: _route[0],
        stops: _stops(0),
        stepNumber: 1,
      ),
      SampleQueueScenario.inService => MyQueueCard(
        personName: person,
        queueLabel: label,
        serviceName: service,
        stage: QueueStage.inService,
        stationName: _route[1],
        stops: _stops(1),
        stepNumber: 2,
      ),
      SampleQueueScenario.skipped => MyQueueCard(
        personName: person,
        queueLabel: label,
        serviceName: service,
        stage: QueueStage.skipped,
        stationName: _route[0],
        stops: _stops(0),
        stepNumber: 1,
      ),
      SampleQueueScenario.delayed => MyQueueCard(
        personName: person,
        queueLabel: label,
        serviceName: service,
        stage: QueueStage.waiting,
        stationName: _route[0],
        stops: _stops(0),
        stepNumber: 1,
        peopleAhead: 2,
        bookedFor: _at(9, 24),
        estimatedTurn: _at(9, 55),
        message: 'Power outage: the queue is delayed. Your estimated turn has moved.',
      ),
      SampleQueueScenario.paused => MyQueueCard(
        personName: person,
        queueLabel: label,
        serviceName: service,
        stage: QueueStage.waiting,
        stationName: _route[0],
        stops: _stops(0),
        stepNumber: 1,
        isPaused: true,
        peopleAhead: 2,
        bookedFor: _at(9, 24),
      ),
      SampleQueueScenario.completed => MyQueueCard(
        personName: person,
        queueLabel: label,
        serviceName: service,
        stage: QueueStage.completed,
        stops: _stops(4),
        stepNumber: 4,
      ),
      _ => MyQueueCard(
        personName: person,
        queueLabel: label,
        serviceName: service,
        stage: QueueStage.waiting,
        stationName: _route[0],
        stops: _stops(0),
        stepNumber: 1,
        peopleAhead: 2,
        bookedFor: _at(9, 24),
        estimatedTurn: _at(9, 24),
      ),
    };
  }

  MyQueueSnapshot get snapshot => switch (scenario) {
    SampleQueueScenario.none => const MyQueueSnapshot(),
    SampleQueueScenario.family => MyQueueSnapshot(
      cards: [
        _card(SampleQueueScenario.waiting),
        MyQueueCard(
          personName: 'Mika',
          queueLabel: 'C-004',
          serviceName: 'Immunization of Babies',
          stage: QueueStage.called,
          stationName: _route[0],
          stops: _stops(0),
          stepNumber: 1,
        ),
      ],
    ),
    _ => MyQueueSnapshot(cards: [_card(scenario)]),
  };

  @override
  Stream<MyQueueSnapshot> watch() => Stream.value(snapshot);
}
