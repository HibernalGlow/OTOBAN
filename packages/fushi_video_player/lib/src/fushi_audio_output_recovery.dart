import 'dart:async';

enum VideoAudioRecoveryAttempt {
  recovered,
  stillBroken,
  notApplicable,
}

const List<Duration> kVideoAudioOutputRecoveryBackoff = <Duration>[
  Duration(milliseconds: 500),
  Duration(seconds: 1),
  Duration(seconds: 2),
  Duration(seconds: 5),
  Duration(seconds: 10),
];

bool isVideoAudioOutputLostMessage(String message) {
  final lower = message.toLowerCase();
  return lower.contains('could not open/initialize audio device') ||
      lower.contains('audclnt_e_device_invalidated') ||
      (lower.contains('audio device') && lower.contains('no sound'));
}

String? videoAudioRecoveryTargetAid(String? currentAid, String? fallbackAid) {
  String? valid(String? id) {
    final trimmed = id?.trim();
    if (trimmed == null ||
        trimmed.isEmpty ||
        trimmed == 'no' ||
        trimmed == 'auto') {
      return null;
    }
    return trimmed;
  }

  return valid(currentAid) ?? valid(fallbackAid);
}

class VideoAudioOutputRecovery {
  VideoAudioOutputRecovery({
    required this.reselectAudio,
    List<Duration> backoff = kVideoAudioOutputRecoveryBackoff,
    this.log,
  }) : assert(backoff.isNotEmpty),
       _backoff = backoff;

  final Future<VideoAudioRecoveryAttempt> Function() reselectAudio;
  final List<Duration> _backoff;
  final void Function(String message)? log;

  bool _lost = false;
  bool _inFlight = false;
  int _attempts = 0;
  Timer? _timer;
  int _generation = 0;

  bool get lost => _lost;
  int get attempts => _attempts;

  void onPlayerError(String message) {
    if (!isVideoAudioOutputLostMessage(message)) return;
    if (_lost) {
      if (!_inFlight && _timer == null) _schedule();
      return;
    }
    _lost = true;
    _attempts = 0;
    log?.call('audio output lost; scheduling audio track reselect');
    _schedule();
  }

  void onAudioDevicesChanged() {
    if (!_lost || _inFlight) return;
    _timer?.cancel();
    _timer = null;
    _attempts = 0;
    unawaited(_attempt());
  }

  void reset() {
    _generation++;
    _timer?.cancel();
    _timer = null;
    _lost = false;
    _inFlight = false;
    _attempts = 0;
  }

  void dispose() => reset();

  void _schedule() {
    final index =
        _attempts < _backoff.length ? _attempts : _backoff.length - 1;
    _timer?.cancel();
    _timer = Timer(_backoff[index], () {
      _timer = null;
      unawaited(_attempt());
    });
  }

  Future<void> _attempt() async {
    if (!_lost || _inFlight) return;
    final generation = _generation;
    _inFlight = true;
    try {
      final result = await reselectAudio();
      if (generation != _generation) return;
      switch (result) {
        case VideoAudioRecoveryAttempt.recovered:
        case VideoAudioRecoveryAttempt.notApplicable:
          _lost = false;
          _attempts = 0;
        case VideoAudioRecoveryAttempt.stillBroken:
          _attempts++;
          _schedule();
      }
    } catch (_) {
      if (generation != _generation) return;
      _attempts++;
      _schedule();
    } finally {
      if (generation == _generation) {
        _inFlight = false;
      }
    }
  }
}
