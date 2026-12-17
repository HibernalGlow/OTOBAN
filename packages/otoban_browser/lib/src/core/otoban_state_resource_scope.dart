import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show FrameCallback, SchedulerBinding;

/// Lifecycle-safe subscription/listener scope adapted from Fushi's
/// StateResourceScope.
mixin OtobanStateResourceScope<T extends StatefulWidget> on State<T> {
  final List<OtobanScopedRelease> _teardowns = <OtobanScopedRelease>[];
  final Map<Object, OtobanScopedRelease> _slots =
      <Object, OtobanScopedRelease>{};
  bool _sawFirstDependencies = false;
  bool _deactivated = false;
  bool _closed = false;

  @protected
  StreamSubscription<E> ownSubscription<E>(
    StreamSubscription<E> subscription, {
    Object? slot,
  }) {
    _register(() => unawaited(subscription.cancel()), slot: slot);
    return subscription;
  }

  @protected
  void listenTo(Listenable? listenable, VoidCallback listener, {Object? slot}) {
    if (listenable == null) {
      if (slot != null) releaseSlot(slot);
      return;
    }
    listenable.addListener(listener);
    _register(() => listenable.removeListener(listener), slot: slot);
  }

  @protected
  Timer ownTimer(Timer timer, {Object? slot}) {
    _register(timer.cancel, slot: slot);
    return timer;
  }

  @protected
  OtobanScopedRelease onTeardown(VoidCallback teardown, {Object? slot}) =>
      _register(teardown, slot: slot);

  OtobanScopedRelease _register(VoidCallback teardown, {Object? slot}) {
    if (slot != null) {
      final OtobanScopedRelease? previous = _slots.remove(slot);
      if (previous != null) _runOne(previous, phase: 'slot replaced');
    }
    final OtobanScopedRelease release = OtobanScopedRelease._(
      teardown,
      _teardowns,
    );
    if (_closed) {
      _runOne(release, phase: 'registered after release');
    } else {
      _teardowns.add(release);
      if (slot != null) _slots[slot] = release;
    }
    return release;
  }

  @protected
  void releaseSlot(Object slot) {
    final OtobanScopedRelease? previous = _slots.remove(slot);
    if (previous != null) _runOne(previous, phase: 'slot released');
  }

  @override
  void initState() {
    super.initState();
    scheduleMicrotask(_checkFailedMount);
  }

  void _checkFailedMount() {
    if (!_sawFirstDependencies) _releaseOrphan(phase: 'failed mount');
  }

  @protected
  bool get resourcesReleased => _closed;

  @protected
  void schedulePostFrame(FrameCallback callback) {
    WidgetsBinding.instance.addPostFrameCallback((Duration timeStamp) {
      if (_closed) return;
      if (_deactivated) {
        _releaseOrphan(phase: 'deactivated, never disposed');
        return;
      }
      callback(timeStamp);
    });
  }

  @protected
  void releaseResources() => _runTeardowns(phase: 'dispose');

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sawFirstDependencies = true;
  }

  @override
  void activate() {
    super.activate();
    _deactivated = false;
  }

  @override
  void deactivate() {
    super.deactivate();
    _deactivated = true;
    if (!_sawFirstDependencies) {
      _releaseOrphan(phase: 'failed mount');
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback(_checkOrphaned);
    SchedulerBinding.instance.ensureVisualUpdate();
  }

  void _checkOrphaned(Duration _) {
    if (_closed || !_deactivated) return;
    _releaseOrphan(phase: 'deactivated, never disposed');
  }

  void _releaseOrphan({required String phase}) {
    if (_closed) return;
    _runTeardowns(phase: phase);
    void visit(Element element) {
      if (element is StatefulElement) {
        final State<StatefulWidget> state = element.state;
        if (state is OtobanStateResourceScope<StatefulWidget> && !state._closed) {
          state._runTeardowns(phase: 'orphaned ancestor ($phase)');
        }
      }
      element.visitChildren(visit);
    }

    (context as Element).visitChildren(visit);
  }

  @override
  void dispose() {
    _runTeardowns(phase: 'dispose');
    super.dispose();
  }

  void _runTeardowns({required String phase}) {
    _closed = true;
    _slots.clear();
    final List<OtobanScopedRelease> pending = List<OtobanScopedRelease>.of(
      _teardowns,
    );
    _teardowns.clear();
    for (final OtobanScopedRelease release in pending.reversed) {
      _runOne(release, phase: phase);
    }
  }

  void _runOne(OtobanScopedRelease release, {required String phase}) {
    try {
      release.release();
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'otoban_browser',
          context: ErrorDescription(
            'while releasing a resource of $runtimeType ($phase)',
          ),
        ),
      );
    }
  }
}

final class OtobanScopedRelease {
  OtobanScopedRelease._(this._teardown, this._owner);

  VoidCallback? _teardown;
  List<OtobanScopedRelease>? _owner;

  bool get isReleased => _teardown == null;

  void release() {
    final VoidCallback? teardown = _teardown;
    _teardown = null;
    _owner?.remove(this);
    _owner = null;
    teardown?.call();
  }
}
