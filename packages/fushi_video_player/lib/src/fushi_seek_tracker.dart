import 'dart:async';

enum SeekKind { plain, cue, restore }

enum SeekOutcome { landed, failed, superseded }

class SeekRequest {
  SeekRequest._(this.id, this.kind, this.targetMs, this.fromMs);

  final int id;
  final SeekKind kind;
  final int targetMs;
  final int? fromMs;

  @override
  String toString() => 'SeekRequest(#$id ${kind.name} $fromMs -> $targetMs)';
}

class SeekSettlement {
  const SeekSettlement(this.request, this.outcome, {this.positionMs});

  final SeekRequest request;
  final SeekOutcome outcome;
  final int? positionMs;
}

class SeekBackendEvent {
  const SeekBackendEvent(this.outcome, {this.tag, this.positionMs});

  final SeekOutcome outcome;
  final Object? tag;
  final int? positionMs;
}

abstract interface class SeekEventSource {
  Stream<SeekBackendEvent> get seekEvents;
  void tagNextSeek(Object tag);
}

class SeekTracker {
  SeekTracker({required this.livePositionMs});

  final int? Function() livePositionMs;
  final StreamController<SeekSettlement> _settled =
      StreamController<SeekSettlement>.broadcast(sync: true);

  int _nextId = 0;
  SeekRequest? _inFlight;

  SeekRequest? get inFlight => _inFlight;
  Stream<SeekSettlement> get settled => _settled.stream;

  SeekRequest begin(SeekKind kind, int targetMs) {
    final prev = _inFlight;
    if (prev != null) {
      _inFlight = null;
      _settled.add(SeekSettlement(prev, SeekOutcome.superseded));
    }
    final req = SeekRequest._(++_nextId, kind, targetMs, livePositionMs());
    _inFlight = req;
    return req;
  }

  void onBackendEvent(SeekBackendEvent event) {
    final req = _inFlight;
    if (req == null) return;
    if (event.tag != null && !identical(event.tag, req)) return;
    _inFlight = null;
    _settled.add(
      SeekSettlement(
        req,
        event.outcome,
        positionMs: event.positionMs ?? livePositionMs(),
      ),
    );
  }

  void complete(SeekRequest request, SeekOutcome outcome, {int? positionMs}) {
    if (!identical(_inFlight, request)) return;
    _inFlight = null;
    _settled.add(
      SeekSettlement(
        request,
        outcome,
        positionMs: positionMs ?? livePositionMs(),
      ),
    );
  }

  int? bestKnownPositionMs() {
    final req = _inFlight;
    if (req != null && req.kind != SeekKind.cue) {
      return req.targetMs;
    }
    return livePositionMs();
  }

  void clear() {
    final prev = _inFlight;
    if (prev == null) return;
    _inFlight = null;
    _settled.add(SeekSettlement(prev, SeekOutcome.superseded));
  }

  Future<void> dispose() async {
    clear();
    await _settled.close();
  }
}
