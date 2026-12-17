import 'package:flutter/services.dart' show DeviceOrientation;

/// Fullscreen orientation and layout rules adapted from Fushi's web browser.
enum OtobanFullscreenFit {
  unknown,
  landscape,
  portrait;

  static OtobanFullscreenFit fromWire(Object? raw) =>
      OtobanFullscreenFit.values.firstWhere(
        (OtobanFullscreenFit f) => f.name == raw,
        orElse: () => OtobanFullscreenFit.unknown,
      );
}

const List<DeviceOrientation> kOtobanIdleOrientations = <DeviceOrientation>[
  DeviceOrientation.portraitUp,
  DeviceOrientation.landscapeLeft,
  DeviceOrientation.landscapeRight,
];

List<DeviceOrientation> otobanFullscreenOrientations({
  required bool fullscreen,
  required OtobanFullscreenFit fit,
  required bool autoRotate,
}) {
  if (!fullscreen) return kOtobanIdleOrientations;
  switch (fit) {
    case OtobanFullscreenFit.landscape:
      return autoRotate
          ? const <DeviceOrientation>[
              DeviceOrientation.landscapeLeft,
              DeviceOrientation.landscapeRight,
            ]
          : kOtobanIdleOrientations;
    case OtobanFullscreenFit.portrait:
      return const <DeviceOrientation>[DeviceOrientation.portraitUp];
    case OtobanFullscreenFit.unknown:
      return kOtobanIdleOrientations;
  }
}

bool otobanFullscreenSplit({
  required bool fullscreen,
  required OtobanFullscreenFit fit,
  required double width,
  required double height,
}) => fullscreen && fit == OtobanFullscreenFit.landscape && height > width;

double otobanFullscreenSplitVideoHeight({
  required double width,
  required double height,
}) {
  final double video = width * 9 / 16;
  return video.clamp(height * 0.2, height * 0.6);
}

class OtobanPageFullscreenReport {
  const OtobanPageFullscreenReport({
    required this.fullscreen,
    this.fit = OtobanFullscreenFit.unknown,
    this.document,
    this.documentStart = false,
  });

  final bool fullscreen;
  final OtobanFullscreenFit fit;
  final String? document;
  final bool documentStart;

  static OtobanPageFullscreenReport? fromArgs(List<dynamic> args) {
    if (args.isEmpty || args.first is! bool) return null;
    final Object? document = args.length > 2 ? args[2] : null;
    return OtobanPageFullscreenReport(
      fullscreen: args.first as bool,
      fit: OtobanFullscreenFit.fromWire(args.length > 1 ? args[1] : null),
      document: document is String && document.isNotEmpty ? document : null,
      documentStart: args.length > 3 && args[3] == true,
    );
  }
}

enum OtobanFullscreenDocumentVerdict { apply, newDocument, ignore }

class OtobanFullscreenDocumentGate {
  String? _current;

  String? get currentDocument => _current;

  OtobanFullscreenDocumentVerdict admit(OtobanPageFullscreenReport report) {
    final String? document = report.document;
    if (document == null) {
      return report.documentStart
          ? OtobanFullscreenDocumentVerdict.ignore
          : OtobanFullscreenDocumentVerdict.apply;
    }
    if (document == _current) {
      return report.documentStart
          ? OtobanFullscreenDocumentVerdict.ignore
          : OtobanFullscreenDocumentVerdict.apply;
    }
    if (report.documentStart) {
      _current = document;
      return OtobanFullscreenDocumentVerdict.newDocument;
    }
    if (_current == null) {
      _current = document;
      return OtobanFullscreenDocumentVerdict.apply;
    }
    return OtobanFullscreenDocumentVerdict.ignore;
  }
}
