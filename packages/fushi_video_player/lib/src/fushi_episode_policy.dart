const double kEpisodeStartNearEndProgress = 0.9;
const int kEpisodeStartNearEndRemainingMs = 3000;
const double kAudioStartNearEndProgress = 0.98;

enum EpisodeStartIntent {
  initialOpen,
  manualPrevious,
  manualNext,
  listSelect,
  autoAdvance,
  explicitCue,
}

bool isEpisodePositionNearEnd({
  required int savedMs,
  required int? durationMs,
  double nearEndProgress = kEpisodeStartNearEndProgress,
}) {
  if (savedMs <= 0 || durationMs == null || durationMs <= 0) {
    return false;
  }
  final progress = savedMs / durationMs;
  final remainingMs = durationMs - savedMs;
  return progress >= nearEndProgress ||
      remainingMs <= kEpisodeStartNearEndRemainingMs;
}

int resolveEpisodeStart(
  EpisodeStartIntent intent,
  int savedPositionMs,
  int? durationMs, {
  double nearEndProgress = kEpisodeStartNearEndProgress,
}) {
  final savedMs = savedPositionMs < 0 ? 0 : savedPositionMs;
  switch (intent) {
    case EpisodeStartIntent.manualPrevious:
    case EpisodeStartIntent.autoAdvance:
      return 0;
    case EpisodeStartIntent.explicitCue:
      return savedMs;
    case EpisodeStartIntent.initialOpen:
    case EpisodeStartIntent.manualNext:
    case EpisodeStartIntent.listSelect:
      if (isEpisodePositionNearEnd(
        savedMs: savedMs,
        durationMs: durationMs,
        nearEndProgress: nearEndProgress,
      )) {
        return 0;
      }
      return savedMs;
  }
}

bool shouldAutoPlayNextOnCompletion({
  required bool autoPlayNextEnabled,
  required bool hasNextEpisode,
  required bool alreadyAdvancing,
}) {
  if (alreadyAdvancing || !autoPlayNextEnabled) return false;
  return hasNextEpisode;
}
