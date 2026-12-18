import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fushi_video_player/fushi_video_player.dart';

void main() {
  test('FushiVideoControllerPort exposes FushiPlaybackReadView & SeekTracker cleanly', () async {
    final notifier = ChangeNotifier();
    var playing = false;
    var pos = 0;
    final tracker = SeekTracker(livePositionMs: () => pos);
    final port = FushiVideoControllerPort(
      listenable: notifier,
      readIsPlaying: () => playing,
      readPositionMs: () => pos,
      readDurationMs: () => 60000,
      readSpeed: () => 1.0,
      readSubtitleDelayMs: () => 0,
      onOpen: (uri, {resumeAt, autoplay = true, hardwareDecode = true, deinterlace = false, headers = const {}}) async {},
      onClose: () async {},
      onPlay: () async => playing = true,
      onPause: () async => playing = false,
      onSeekMs: (ms) async => pos = ms,
    );

    expect(port.isPlaying, isFalse);
    await port.onPlay();
    expect(port.isPlaying, isTrue);
    final req = tracker.begin(SeekKind.plain, 5000);
    expect(tracker.bestKnownPositionMs(), 5000);
    await port.onSeekMs(5000);
    tracker.complete(req, SeekOutcome.landed, positionMs: 5000);
    expect(tracker.inFlight, isNull);
    await tracker.dispose();
    notifier.dispose();
  });

  test('VideoAudioOutputRecovery, playableEnd, and EpisodeStartPolicy work standalone', () async {
    var attempts = 0;
    final recovery = VideoAudioOutputRecovery(
      backoff: const <Duration>[Duration(milliseconds: 5)],
      reselectAudio: () async =>
          ++attempts >= 2 ? VideoAudioRecoveryAttempt.recovered : VideoAudioRecoveryAttempt.stillBroken,
    );
    recovery.onPlayerError('[cplayer] Could not open/initialize audio device -> no sound.');
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(recovery.lost, isFalse);
    expect(attempts, 2);
    recovery.dispose();

    const json = '[{"type":"video","external":false,"metadata":{"DURATION":"00:10:00.000000000"}}]';
    final endMicros = playableEndMicrosFromTrackList(json);
    expect(
      effectivePlayableDuration(
        reported: const Duration(minutes: 12),
        playableEnd: Duration(microseconds: endMicros!),
      ),
      const Duration(minutes: 10),
    );
    expect(resolveEpisodeStart(EpisodeStartIntent.initialOpen, 95000, 100000), 0);
    expect(resolveEpisodeStart(EpisodeStartIntent.explicitCue, 95000, 100000), 95000);
  });
}
