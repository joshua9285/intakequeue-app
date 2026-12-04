import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/station_queue.dart';

/// Runs one database call for a staff screen. Every failure comes back as a
/// [QueueActionException] in plain words, so screens never show technical text.
Future<T> runAction<T>(Future<T> Function() action) async {
  try {
    return await action();
  } on PostgrestException catch (e) {
    throw describeError(e);
  } on Object catch (e) {
    throw QueueActionException.unexpected(e);
  }
}

/// The queue functions refuse in plain words ("This station is paused"); those are kept.
/// Row level security, status races and duplicates come back as technical text; those are replaced.
QueueActionException describeError(PostgrestException e) {
  final message = e.message;
  if (message.startsWith('Invalid queue status change')) {
    return const QueueActionException(QueueActionException.changed);
  }
  return switch (e.code) {
    // A table's own check, named instead of explained.
    '23514' when message.contains('violates check constraint') => const QueueActionException(
      'One of the values is not allowed. Check the details and try again.',
    ),
    // check_violation, no_data_found and raise exception: the functions' own sentences.
    '23514' || 'P0001' || 'P0002' => QueueActionException(message),
    '42501' when message.startsWith('new row violates') || message.startsWith('permission denied') =>
      const QueueActionException(QueueActionException.notAllowed),
    '42501' => QueueActionException(message),
    // One visit per patient per day (a second paper line for the same person, for example).
    '23505' when message.contains('visits_one_per_day') => const QueueActionException(
      'This patient already has a visit on that day. Check the paper log for a repeated line.',
    ),
    '23505' => const QueueActionException(QueueActionException.duplicate),
    _ => const QueueActionException(QueueActionException.unknown),
  };
}
