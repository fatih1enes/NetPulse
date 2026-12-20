import 'dart:convert';

import 'package:netpulse_app/generated/default_client/models/error_response.dart';
import 'package:netpulse_app/generated/default_client/models/error_response_code.dart';
import 'package:netpulse_app/generated/default_client/models/event_envelope.dart';
import 'package:netpulse_app/generated/default_client/models/event_type.dart';

/// Represents a client action derived from an event-stream HTTP status or event.
enum StreamSyncAction {
  continueStream,
  resyncRequired,
}

/// Thin handwritten codec for SSE framing and EventEnvelope parity handling.
class EventStreamCodec {
  const EventStreamCodec();

  /// Decodes and validates a single EventEnvelope JSON string.
  EventEnvelope decodeEnvelope(String rawJson) {
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map<String, Object?>) {
      throw const FormatException('EventEnvelope JSON must be an object');
    }
    final env = EventEnvelope.fromJson(decoded);
    if (env.seq < 1) {
      throw FormatException('EventEnvelope.seq must be >= 1, got ${env.seq}');
    }
    if (env.dedupKey.trim().isEmpty) {
      throw const FormatException('EventEnvelope.dedup_key must not be empty');
    }
    if (env.networkId.trim().isEmpty) {
      throw const FormatException('EventEnvelope.network_id must not be empty');
    }
    return env;
  }

  /// Encodes an EventEnvelope back to canonical JSON.
  String encodeEnvelope(EventEnvelope env) => jsonEncode(env.toJson());

  /// Formats an EventEnvelope as a single SSE frame.
  String formatSseFrame(EventEnvelope env) {
    final data = encodeEnvelope(env);
    return 'id: ${env.seq}\nevent: ${env.eventType.toJson()}\ndata: $data\n\n';
  }

  /// Parses one or more SSE frames into validated EventEnvelope instances.
  List<EventEnvelope> parseSseStream(String rawStream) {
    final normalized = rawStream.replaceAll('\r\n', '\n');
    final blocks = normalized.split('\n\n');
    final events = <EventEnvelope>[];
    for (final block in blocks) {
      final trimmed = block.trim();
      if (trimmed.isEmpty) {
        continue;
      }
      final dataLines = <String>[];
      String? frameId;
      for (final line in block.split('\n')) {
        if (line.isEmpty || line.startsWith(':')) {
          continue;
        }
        final colon = line.indexOf(':');
        if (colon <= 0) {
          continue;
        }
        final field = line.substring(0, colon);
        var value = line.substring(colon + 1);
        if (value.startsWith(' ')) {
          value = value.substring(1);
        }
        if (field == 'data') {
          dataLines.add(value);
        } else if (field == 'id') {
          frameId = value;
        }
      }
      if (dataLines.isEmpty) {
        continue;
      }
      final env = decodeEnvelope(dataLines.join('\n'));
      if (frameId != null && int.tryParse(frameId) != env.seq) {
        throw FormatException(
          'SSE id ($frameId) does not match payload seq (${env.seq})',
        );
      }
      events.add(env);
    }
    return events;
  }

  /// Keeps only events strictly newer than snapshotSeq.
  List<EventEnvelope> filterAfterSnapshot(
    Iterable<EventEnvelope> events,
    int snapshotSeq,
  ) {
    return events.where((e) => e.seq > snapshotSeq).toList();
  }

  /// Checks whether an event requires the client to re-fetch a full snapshot.
  bool requiresResync(EventEnvelope env) =>
      env.eventType == EventType.resyncRequired;

  /// Interprets HTTP status for GET /events (410 Gone => resyncRequired).
  StreamSyncAction handleHistoryStatus(int statusCode, {String? body}) {
    if (statusCode == 410) {
      if (body != null && body.trim().isNotEmpty) {
        final decoded = jsonDecode(body);
        if (decoded is Map<String, Object?>) {
          final err = ErrorResponse.fromJson(decoded);
          if (err.code != ErrorResponseCode.cursorGap) {
            throw FormatException(
              'Expected cursor_gap on HTTP 410, got ${err.code.toJson()}',
            );
          }
        }
      }
      return StreamSyncAction.resyncRequired;
    }
    if (statusCode >= 200 && statusCode < 300) {
      return StreamSyncAction.continueStream;
    }
    throw FormatException('Unexpected /events HTTP status: $statusCode');
  }
}
