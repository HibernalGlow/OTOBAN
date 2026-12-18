/// Minimal standalone playback read/control port for bridging Fushi's
/// `VideoPlayerController` / [FushiStandaloneVideoController] and
/// `VideoPlaybackSource` into downstream packages without pulling the full
/// `package:fushi` application workspace.
library;

import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart' show SubtitleTrack, AudioTrack;
import 'package:media_kit_video/media_kit_video.dart' show VideoController;

/// Read-only playback timeline surface aligned with Fushi `VideoPlaybackSource`.
abstract interface class FushiPlaybackReadView implements Listenable {
  bool get isPlaying;
  int? get positionMs;
  int? get durationMs;
  int get subtitleDelayMs;
  double get speed;
}

/// Container chapter descriptor compatible with Fushi `VideoChapter`.
@immutable
class FushiVideoChapterEntry {
  const FushiVideoChapterEntry({
    required this.index,
    required this.title,
    required this.start,
  });

  final int index;
  final String title;
  final Duration start;
}

/// Media track descriptor compatible with Fushi track lists.
@immutable
class FushiVideoTrackEntry {
  const FushiVideoTrackEntry({
    required this.id,
    required this.title,
    this.language,
    this.external = false,
    this.selected = false,
  });

  final String id;
  final String title;
  final String? language;
  final bool external;
  final bool selected;
}

/// Runtime port bridging a live Fushi controller into shared playback adapters.
class FushiVideoControllerPort implements FushiPlaybackReadView {
  const FushiVideoControllerPort({
    required this.listenable,
    required this.readIsPlaying,
    required this.readPositionMs,
    required this.readDurationMs,
    required this.readSpeed,
    required this.readSubtitleDelayMs,
    required this.onOpen,
    required this.onClose,
    required this.onPlay,
    required this.onPause,
    required this.onSeekMs,
    this.onSetSpeed,
    this.onSetVolume,
    this.onSetMuted,
    this.onSelectSubtitleTrack,
    this.onSelectAudioTrack,
    this.onSetSubtitleDelayMs,
    this.onSetSubtitleStyle,
    this.onSetFilter,
    this.onSetLoopFile,
    this.onSetAbLoop,
    this.onStepFrame,
    this.onJumpChapter,
    this.onSeekToChapter,
    this.onAddSubtitleFile,
    this.onSetVideoEnabled,
    this.onScreenshotBytes,
    this.onAvDriftMs,
    this.readCompleted,
    this.readWidth,
    this.readHeight,
    this.readFrameRate,
    this.readBitrateKbps,
    this.readVideoCodec,
    this.readAudioCodec,
    this.readRotate,
    this.readVideoController,
    this.readChapters,
    this.readSubtitleTracks,
    this.readAudioTracks,
    this.readFailureReason,
    this.readPrimarySubtitleText,
  });

  /// Optional host override when subtitle text is decoded outside media_kit.
  final String? Function()? readPrimarySubtitleText;

  String? get primarySubtitleText {
    final reader = readPrimarySubtitleText;
    final text = reader != null
        ? reader()
        : readVideoController?.call()?.player.state.subtitle.firstOrNull;
    final normalized = text?.trim();
    return normalized == null || normalized.isEmpty ? null : normalized;
  }

  final Listenable listenable;
  final bool Function() readIsPlaying;
  final int? Function() readPositionMs;
  final int? Function() readDurationMs;
  final double Function() readSpeed;
  final int Function() readSubtitleDelayMs;
  final Future<void> Function(
    String uri, {
    Duration? resumeAt,
    bool autoplay,
    bool hardwareDecode,
    bool deinterlace,
    Map<String, String> headers,
  })
  onOpen;
  final Future<void> Function() onClose;
  final Future<void> Function() onPlay;
  final Future<void> Function() onPause;
  final Future<void> Function(int positionMs) onSeekMs;
  final Future<void> Function(double speed)? onSetSpeed;
  final Future<void> Function(double volumePercent)? onSetVolume;
  final Future<void> Function(bool muted)? onSetMuted;
  final Future<void> Function(SubtitleTrack track)? onSelectSubtitleTrack;
  final Future<void> Function(AudioTrack track)? onSelectAudioTrack;
  final Future<void> Function(int delayMs)? onSetSubtitleDelayMs;
  final Future<void> Function({
    required double sizeEm,
    required String colorHex,
    required int backgroundOpacityPercent,
    required int bottomPercent,
  })?
  onSetSubtitleStyle;
  final Future<void> Function({
    required int brightness,
    required int contrast,
    required int saturation,
  })?
  onSetFilter;
  final Future<void> Function(bool enabled)? onSetLoopFile;
  final Future<void> Function(Duration? start, Duration? end)? onSetAbLoop;
  final Future<void> Function(int direction)? onStepFrame;
  final Future<void> Function(int direction)? onJumpChapter;
  final Future<void> Function(int chapterIndex)? onSeekToChapter;
  final Future<void> Function(String path)? onAddSubtitleFile;
  final Future<void> Function(bool enabled)? onSetVideoEnabled;
  final Future<Uint8List?> Function()? onScreenshotBytes;
  final Future<double> Function()? onAvDriftMs;
  final bool Function()? readCompleted;
  final int Function()? readWidth;
  final int Function()? readHeight;
  final double? Function()? readFrameRate;
  final int? Function()? readBitrateKbps;
  final String? Function()? readVideoCodec;
  final String? Function()? readAudioCodec;
  final int? Function()? readRotate;
  final VideoController? Function()? readVideoController;
  final List<FushiVideoChapterEntry> Function()? readChapters;
  final List<FushiVideoTrackEntry> Function()? readSubtitleTracks;
  final List<FushiVideoTrackEntry> Function()? readAudioTracks;
  final String? Function()? readFailureReason;

  @override
  bool get isPlaying => readIsPlaying();
  @override
  int? get positionMs => readPositionMs();
  @override
  int? get durationMs => readDurationMs();
  @override
  double get speed => readSpeed();
  @override
  int get subtitleDelayMs => readSubtitleDelayMs();

  @override
  void addListener(VoidCallback listener) => listenable.addListener(listener);
  @override
  void removeListener(VoidCallback listener) =>
      listenable.removeListener(listener);
}
