/// Standalone Fushi libmpv playback controller integrating Fushi's core
/// playback policies ([VideoAudioOutputRecovery], [SeekTracker],
/// [playableEndMicrosFromTrackList] / [effectivePlayableDuration], and chapter/track control)
/// inside the `fushi_video_player` leaf package.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import 'package:fushi_video_player/src/fushi_audio_output_recovery.dart';
import 'package:fushi_video_player/src/fushi_playable_end.dart';
import 'package:fushi_video_player/src/fushi_seek_tracker.dart';
import 'package:fushi_video_player/src/fushi_video_controller_port.dart';

/// Fushi-owned standalone libmpv tuning options.
@immutable
class FushiStandaloneMpvOptions {
  const FushiStandaloneMpvOptions({
    this.hardwareDecode = true,
    this.deinterlace = false,
    this.audioPitchCorrection = true,
    this.deband = false,
    this.dither = false,
    this.enableAudioRecovery = true,
    this.enablePlayableEndFix = true,
  });

  final bool hardwareDecode;
  final bool deinterlace;
  final bool audioPitchCorrection;
  final bool deband;
  final bool dither;
  final bool enableAudioRecovery;
  final bool enablePlayableEndFix;
}

const Set<String> _pseudoIds = <String>{'auto', 'no'};

/// Standalone Fushi controller built directly on `media_kit` plus Fushi's
/// audio-recovery, playable-end, and seek-tracker algorithms.
class FushiStandaloneVideoController extends ChangeNotifier
    implements FushiPlaybackReadView {
  FushiStandaloneVideoController({
    Player? player,
    this.options = const FushiStandaloneMpvOptions(),
  }) : _ownsPlayer = player == null,
       _player = player ?? Player() {
    _native = _player.platform is NativePlayer
        ? _player.platform as NativePlayer
        : null;
    _hwdec = options.hardwareDecode ? _defaultHwdec : 'no';
  }

  final Player _player;
  final bool _ownsPlayer;
  final FushiStandaloneMpvOptions options;

  NativePlayer? _native;
  VideoController? _videoController;
  final List<StreamSubscription<dynamic>> _subs =
      <StreamSubscription<dynamic>>[];

  bool _disposed = false;
  int _loadToken = 0;
  int _metadataLoadedToken = -1;
  int _playableEndLoadedToken = -1;
  int _lastNotifiedPositionMs = -1;
  String? _hwdec;
  String? _lastSelectedAid;
  Duration? _playableEnd;
  int _delayMs = 0;
  double _lastSpeed = 1.0;
  bool _completed = false;
  int _width = 0;
  int _height = 0;
  int? _rotate;
  double? _fps;
  int? _bitrateKbps;
  String? _videoCodec;
  String? _audioCodec;
  String? _failureReason;
  List<FushiVideoChapterEntry> _chapters = const <FushiVideoChapterEntry>[];
  List<FushiVideoTrackEntry> _subtitleTracks = const <FushiVideoTrackEntry>[];
  List<FushiVideoTrackEntry> _audioTracks = const <FushiVideoTrackEntry>[];

  late final SeekTracker seekTracker = SeekTracker(
    livePositionMs: () => positionMs,
  );
  late final VideoAudioOutputRecovery _audioRecovery = VideoAudioOutputRecovery(
    reselectAudio: _reselectAudioAfterOutputLoss,
  );

  static String get _defaultHwdec =>
      Platform.isWindows ? 'd3d11va-copy' : 'auto-safe';

  static bool _isNetworkUri(String uri) {
    final lower = uri.trim().toLowerCase();
    return lower.startsWith('http://') ||
        lower.startsWith('https://') ||
        lower.startsWith('rtsp://') ||
        lower.startsWith('rtmp://') ||
        lower.startsWith('rtmps://') ||
        lower.startsWith('mms://') ||
        lower.startsWith('udp://') ||
        lower.startsWith('rtp://');
  }

  VideoController get videoController => _videoController ??= VideoController(
    _player,
    configuration: VideoControllerConfiguration(
      hwdec: _hwdec ?? _defaultHwdec,
    ),
  );

  @override
  bool get isPlaying => _player.state.playing;
  @override
  int? get positionMs => _player.state.position.inMilliseconds;
  @override
  int? get durationMs {
    final reported = _player.state.duration;
    final effective = options.enablePlayableEndFix
        ? effectivePlayableDuration(
            reported: reported,
            playableEnd: _playableEnd,
          )
        : reported;
    return effective.inMilliseconds;
  }

  @override
  int get subtitleDelayMs => _delayMs;
  @override
  double get speed => _player.state.rate > 0 ? _player.state.rate : _lastSpeed;

  Future<void> open(
    String uri, {
    Duration? resumeAt,
    bool autoplay = true,
    bool hardwareDecode = true,
    bool deinterlace = false,
    Map<String, String> headers = const <String, String>{},
  }) async {
    if (_disposed) return;
    final token = ++_loadToken;
    _metadataLoadedToken = -1;
    _playableEndLoadedToken = -1;
    _lastNotifiedPositionMs = -1;
    _failureReason = null;
    _completed = false;
    _playableEnd = null;
    _lastSelectedAid = null;
    _audioRecovery.reset();
    seekTracker.clear();
    _subscribe();

    _hwdec = hardwareDecode ? _defaultHwdec : 'no';
    await videoController.platform.future;
    if (_disposed || token != _loadToken) return;
    await _set('hwdec', _hwdec!);
    await _set('deinterlace', deinterlace ? 'yes' : 'no');
    if (options.audioPitchCorrection) {
      await _set('audio-pitch-correction', 'yes');
    }
    if (options.deband) await _set('deband', 'yes');
    if (options.dither) await _set('dither-depth', 'auto');
    if (_isNetworkUri(uri)) {
      await _set('cache', 'yes');
      await _set('cache-secs', '30');
      await _set('demuxer-max-bytes', '64MiB');
      await _set('demuxer-max-back-bytes', '16MiB');
      await _set('network-timeout', '20');
    }

    await _player.open(Media(uri, httpHeaders: headers), play: autoplay);
    if (_disposed || token != _loadToken) return;
    if (resumeAt != null && resumeAt > Duration.zero) {
      final req = seekTracker.begin(
        SeekKind.restore,
        resumeAt.inMilliseconds,
      );
      await _player.seek(resumeAt);
      seekTracker.complete(
        req,
        SeekOutcome.landed,
        positionMs: resumeAt.inMilliseconds,
      );
    }
    notifyListeners();
  }

  void _subscribe() {
    if (_subs.isNotEmpty) return;
    _subs.add(
      _player.stream.error.listen((e) {
        if (e.isEmpty) return;
        if (e.startsWith('Error writing screenshot') ||
            e.startsWith('Taking screenshot failed')) {
          return;
        }
        if (options.enableAudioRecovery && isVideoAudioOutputLostMessage(e)) {
          _audioRecovery.onPlayerError(e);
          return;
        }
        _failureReason = e;
        notifyListeners();
      }),
    );
    _subs.add(
      _player.stream.audioDevices.listen((_) {
        if (options.enableAudioRecovery) _audioRecovery.onAudioDevicesChanged();
      }),
    );
    _subs.add(_player.stream.playing.listen((_) => notifyListeners()));
    _subs.add(
      _player.stream.position.listen((pos) {
        final end = _playableEnd;
        if (end != null &&
            playableEndContradictedByPosition(
              position: pos,
              playableEnd: end,
            )) {
          _playableEnd = null;
        }
        final ms = pos.inMilliseconds;
        if (_lastNotifiedPositionMs < 0 ||
            !_player.state.playing ||
            (ms - _lastNotifiedPositionMs).abs() >= 250) {
          _lastNotifiedPositionMs = ms;
          notifyListeners();
        }
      }),
    );
    _subs.add(
      _player.stream.duration.listen((dur) {
        if (dur > Duration.zero && _metadataLoadedToken != _loadToken) {
          unawaited(_refreshMetadata(_loadToken));
        }
        notifyListeners();
      }),
    );
    _subs.add(
      _player.stream.completed.listen((done) {
        _completed = done;
        notifyListeners();
      }),
    );
    _subs.add(_player.stream.tracks.listen((_) => _refreshTracks()));
    _subs.add(_player.stream.track.listen((_) => _refreshTracks()));
    _subs.add(
      _player.stream.videoParams.listen((p) {
        final nextW = p.w ?? _width;
        final nextH = p.h ?? _height;
        final nextRotate = p.rotate?.round() ?? _rotate;
        if (nextW == _width && nextH == _height && nextRotate == _rotate) {
          return;
        }
        _width = nextW;
        _height = nextH;
        _rotate = nextRotate;
        notifyListeners();
      }),
    );
    _subs.add(
      _player.stream.audioBitrate.listen((b) {
        if (b == null) return;
        final next = b.round();
        if (next == _bitrateKbps) return;
        _bitrateKbps = next;
        notifyListeners();
      }),
    );
  }

  void _refreshTracks() {
    if (_disposed) return;
    final tracks = _player.state.tracks;
    _subtitleTracks = tracks.subtitle
        .where((t) => !_pseudoIds.contains(t.id))
        .map(
          (t) => FushiVideoTrackEntry(
            id: t.id,
            title: t.title ?? t.language ?? t.id,
            language: t.language,
            external: t.uri || t.data,
            selected: _player.state.track.subtitle.id == t.id,
          ),
        )
        .toList(growable: false);
    _audioTracks = tracks.audio
        .where((t) => !_pseudoIds.contains(t.id))
        .map(
          (t) => FushiVideoTrackEntry(
            id: t.id,
            title: t.title ?? t.language ?? t.id,
            language: t.language,
            selected: _player.state.track.audio.id == t.id,
          ),
        )
        .toList(growable: false);
    final selectedAid = _player.state.track.audio.id;
    if (!_pseudoIds.contains(selectedAid) && selectedAid.isNotEmpty) {
      _lastSelectedAid = selectedAid;
    }
    if (options.enablePlayableEndFix &&
        _native != null &&
        _playableEndLoadedToken != _loadToken &&
        (tracks.video.isNotEmpty || tracks.audio.isNotEmpty)) {
      _playableEndLoadedToken = _loadToken;
      unawaited(_refreshPlayableEnd(_loadToken));
    }
    notifyListeners();
  }

  Future<void> _refreshPlayableEnd(int token) async {
    final raw = await _get('track-list');
    if (_disposed || token != _loadToken || raw == null) return;
    final micros = playableEndMicrosFromTrackList(raw);
    if (micros == null) return;
    _playableEnd = Duration(microseconds: micros);
    notifyListeners();
  }

  Future<void> _refreshMetadata(int token) async {
    if (_native == null ||
        _disposed ||
        token != _loadToken ||
        _metadataLoadedToken == token) {
      return;
    }
    _metadataLoadedToken = token;
    _fps = double.tryParse(await _get('container-fps') ?? '') ?? _fps;
    _videoCodec = _clean(await _get('video-codec')) ?? _videoCodec;
    _audioCodec = _clean(await _get('audio-codec-name')) ?? _audioCodec;
    final rawChapters = await _get('chapter-list');
    if (_disposed || token != _loadToken) return;
    if (rawChapters != null && rawChapters.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawChapters);
        if (decoded is List) {
          final out = <FushiVideoChapterEntry>[];
          for (final item in decoded.whereType<Map>()) {
            final title = (item['title'] as String?)?.trim() ?? '';
            final time = item['time'];
            if (title.isEmpty || time is! num) continue;
            out.add(
              FushiVideoChapterEntry(
                index: (item['num'] as num?)?.toInt() ?? out.length,
                title: title,
                start: Duration(microseconds: (time.toDouble() * 1e6).round()),
              ),
            );
          }
          _chapters = out;
        }
      } on FormatException catch (_) {}
    }
    notifyListeners();
  }

  String? _clean(String? v) =>
      v == null || v.isEmpty || v == '(null)' ? null : v;

  Future<VideoAudioRecoveryAttempt> _reselectAudioAfterOutputLoss() async {
    if (_disposed || _native == null) {
      return VideoAudioRecoveryAttempt.notApplicable;
    }
    final token = _loadToken;
    final fallback = _audioTracks.isNotEmpty ? _audioTracks.first.id : null;
    final target = videoAudioRecoveryTargetAid(
      _player.state.track.audio.id,
      _lastSelectedAid ?? fallback,
    );
    if (target == null) return VideoAudioRecoveryAttempt.notApplicable;
    final aid = (await _get('aid'))?.trim();
    if (_disposed || token != _loadToken) {
      return VideoAudioRecoveryAttempt.notApplicable;
    }
    if (aid == 'no') {
      await _set('aid', target);
      await Future<void>.delayed(const Duration(milliseconds: 500));
      if (_disposed || token != _loadToken) {
        return VideoAudioRecoveryAttempt.notApplicable;
      }
    }
    final ao = (await _get('current-ao'))?.trim() ?? '';
    return ao.isNotEmpty
        ? VideoAudioRecoveryAttempt.recovered
        : VideoAudioRecoveryAttempt.stillBroken;
  }

  Future<void> _set(String key, String value) async =>
      _cmd(<String>['set', key, value]);

  Future<String?> _get(String key) async {
    final native = _native;
    if (native == null) return null;
    try {
      final value = await native.getProperty(key);
      return value == 'nil' ? null : value;
    } catch (_) {
      return null;
    }
  }

  Future<void> _cmd(List<String> args) async {
    final native = _native;
    if (native == null) return;
    try {
      await native.command(args);
    } catch (_) {}
  }

  static String _mpvColor(String hex, int opacityPercent) {
    final clean = hex.trim().replaceFirst(RegExp(r'^#'), '');
    final rgb = RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(clean) ? clean : 'ffffff';
    final alpha = (opacityPercent.clamp(0, 100) * 255 / 100).round();
    return '#${alpha.toRadixString(16).padLeft(2, '0')}$rgb';
  }

  Future<void> play() => _player.play();
  Future<void> pause() => _player.pause();

  Future<void> seekMs(int ms) async {
    _lastNotifiedPositionMs = -1;
    final req = seekTracker.begin(SeekKind.plain, ms);
    await _player.seek(Duration(milliseconds: ms.clamp(0, 1 << 30)));
    seekTracker.complete(req, SeekOutcome.landed, positionMs: ms);
  }

  Future<void> setSpeed(double rate) async {
    _lastSpeed = rate;
    await _player.setRate(rate);
  }

  Future<void> setVolume(double percent) =>
      _player.setVolume(percent.clamp(0, 130).toDouble());

  Future<void> setMuted(bool muted) => _set('mute', muted ? 'yes' : 'no');

  Future<void> selectSubtitleTrack(SubtitleTrack track) =>
      _player.setSubtitleTrack(track);

  Future<void> selectAudioTrack(AudioTrack track) async {
    if (!_pseudoIds.contains(track.id)) _lastSelectedAid = track.id;
    await _player.setAudioTrack(track);
  }

  Future<void> setDelayMs(int delayMs) {
    _delayMs = delayMs;
    return _set('sub-delay', (delayMs / 1000).toStringAsFixed(3));
  }

  Future<void> closeController() async {
    if (_disposed) return;
    _disposed = true;
    ++_loadToken;
    _audioRecovery.dispose();
    await seekTracker.dispose();
    for (final sub in _subs) {
      await sub.cancel();
    }
    _subs.clear();
    try {
      await _player.stop();
    } catch (_) {}
    if (_ownsPlayer) {
      await _player.dispose();
    }
    dispose();
  }

  /// Exposes this live Fushi standalone controller via [FushiVideoControllerPort].
  FushiVideoControllerPort asPort() => FushiVideoControllerPort(
    listenable: this,
    readIsPlaying: () => isPlaying,
    readPositionMs: () => positionMs,
    readDurationMs: () => durationMs,
    readSpeed: () => speed,
    readSubtitleDelayMs: () => subtitleDelayMs,
    onOpen: open,
    onClose: closeController,
    onPlay: play,
    onPause: pause,
    onSeekMs: seekMs,
    onSetSpeed: setSpeed,
    onSetVolume: setVolume,
    onSetMuted: setMuted,
    onSelectSubtitleTrack: selectSubtitleTrack,
    onSelectAudioTrack: selectAudioTrack,
    onSetSubtitleDelayMs: setDelayMs,
    onSetSubtitleStyle: ({
      required double sizeEm,
      required String colorHex,
      required int backgroundOpacityPercent,
      required int bottomPercent,
    }) async {
      await _set('sub-scale', sizeEm.toStringAsFixed(2));
      await _set('sub-pos', (100 - bottomPercent.clamp(0, 100)).toString());
      await _set('sub-color', _mpvColor(colorHex, 100));
      await _set('sub-back-color', _mpvColor('000000', backgroundOpacityPercent));
      await _set('sub-visibility', 'yes');
    },
    onSetFilter: ({
      required int brightness,
      required int contrast,
      required int saturation,
    }) async {
      await _set('brightness', (brightness - 100).clamp(-100, 100).toString());
      await _set('contrast', (contrast - 100).clamp(-100, 100).toString());
      await _set('saturation', (saturation - 100).clamp(-100, 100).toString());
    },
    onSetLoopFile: (enabled) => _set('loop-file', enabled ? 'inf' : 'no'),
    onSetAbLoop: (start, end) async {
      await _set(
        'ab-loop-a',
        start == null ? 'no' : (start.inMilliseconds / 1000).toStringAsFixed(3),
      );
      await _set(
        'ab-loop-b',
        end == null ? 'no' : (end.inMilliseconds / 1000).toStringAsFixed(3),
      );
    },
    onStepFrame: (direction) =>
        _cmd(<String>[direction < 0 ? 'frame-back-step' : 'frame-step']),
    onJumpChapter: (direction) =>
        _cmd(<String>['add', 'chapter', direction < 0 ? '-1' : '1']),
    onSeekToChapter: (index) => _set('chapter', '$index'),
    onAddSubtitleFile: (path) async {
      if (await File(path).exists()) await _cmd(<String>['sub-add', path]);
    },
    onSetVideoEnabled: (enabled) async {
      await _set('vid', enabled ? 'auto' : 'no');
      await _set('video', enabled ? 'yes' : 'no');
    },
    onScreenshotBytes: () => _player.screenshot(format: 'image/jpeg'),
    onAvDriftMs: () async =>
        (double.tryParse(await _get('avsync') ?? '') ?? 0) * 1000,
    readCompleted: () => _completed,
    readWidth: () => _width,
    readHeight: () => _height,
    readFrameRate: () => _fps,
    readBitrateKbps: () => _bitrateKbps,
    readVideoCodec: () => _videoCodec,
    readAudioCodec: () => _audioCodec,
    readRotate: () => _rotate,
    readVideoController: () => videoController,
    readChapters: () => _chapters,
    readSubtitleTracks: () => _subtitleTracks,
    readAudioTracks: () => _audioTracks,
    readFailureReason: () => _failureReason,
  );
}
