import 'dart:math';
import 'dart:ui';

/// What a two-finger touch on a phone or tablet does, decided once per gesture:
/// fingers spreading or closing zoom the view, fingers moving together scroll
/// the remote like a touchpad.
enum TwoFingerGesture { undecided, zoom, scroll }

/// Typical distance between two fingertips on a phone, used to turn the scale
/// ratio into pixels of spread change when finger positions are unknown.
const double kTwoFingerAssumedSpan = 200;

/// Decide once a finger (or the spread/midpoint) has moved this far, in logical
/// pixels; twice as far unless both fingers clearly move with or against each other.
const double kTwoFingerDecideDistance = 16;

/// Logical pixels of finger movement per remote wheel step.
const double kTwoFingerScrollPixelsPerStep = 12;

/// Fallback when the individual finger positions are not known: the larger of
/// spread change and midpoint travel decides.
TwoFingerGesture classifyTwoFingerGesture(double scale, Offset travel) {
  final spreadChange = (scale - 1).abs() * kTwoFingerAssumedSpan;
  final moved = travel.distance;
  if (max(spreadChange, moved) < kTwoFingerDecideDistance) {
    return TwoFingerGesture.undecided;
  }
  return spreadChange > moved ? TwoFingerGesture.zoom : TwoFingerGesture.scroll;
}

/// Each finger must move at least this far for their directions to count.
const double kTwoFingerMinMoveForDirection = 6;

/// Directions within ~60° of each other count as "moving together".
const double kTwoFingerSameDirectionCos = 0.5;

/// A finger that has moved less than this share of the other's movement has
/// not really started moving yet.
const double kTwoFingerLeadRatio = 0.4;

/// Classify from where each finger started and where it is now, the way
/// touchpads do: both fingers moving the same way is a scroll; the distance
/// between them changing (even with one finger still) is a zoom. Unclear
/// movement waits, then scrolls.
TwoFingerGesture classifyTwoFingerMovement(
    Offset startA, Offset startB, Offset nowA, Offset nowB) {
  final dA = nowA - startA;
  final dB = nowB - startB;
  final moved = max(dA.distance, dB.distance);
  if (moved < kTwoFingerDecideDistance) {
    return TwoFingerGesture.undecided;
  }
  final slower = min(dA.distance, dB.distance);
  final cos = slower > 0
      ? (dA.dx * dB.dx + dA.dy * dB.dy) / (dA.distance * dB.distance)
      : 0.0;
  if (slower >= kTwoFingerMinMoveForDirection &&
      cos > kTwoFingerSameDirectionCos) {
    return TwoFingerGesture.scroll;
  }
  // Early on, only fingers that both move, against each other, are surely a
  // pinch. One finger moving alone is as likely a drag whose other finger has
  // not started yet (which changes their distance too), so that waits.
  final opposed = slower >= moved * kTwoFingerLeadRatio && cos < 0;
  if (!opposed && moved < kTwoFingerDecideDistance * 2) {
    return TwoFingerGesture.undecided;
  }
  final spreadChange =
      ((nowA - nowB).distance - (startA - startB).distance).abs();
  if (spreadChange >= moved / 2) {
    return TwoFingerGesture.zoom;
  }
  return moved >= kTwoFingerDecideDistance * 2
      ? TwoFingerGesture.scroll
      : TwoFingerGesture.undecided;
}

/// While the fingers travel, their distance may change by up to this share of
/// the travel and it still counts as moving the picture, not zooming it.
const double kTwoFingerPanSpreadRatio = 0.4;

/// Once only moving the picture, the fingers' distance must change by this
/// share of itself (and by [kTwoFingerDecideDistance]) to zoom again.
const double kTwoFingerRezoomRatio = 0.1;

/// Within a zoom gesture, tells moving the picture from zooming it. Fingers
/// that travel while keeping their distance only move the picture, so it does
/// not zoom in and out with every small change of that distance; a clear pinch
/// zooms again.
class TwoFingerPanLock {
  // Where the fingers were when the current stretch of movement began.
  Offset? _refA;
  Offset? _refB;
  // The fingers' distance the picture is locked to; null while zooming.
  double? _lockedSpan;

  void reset() {
    _refA = null;
    _refB = null;
    _lockedSpan = null;
  }

  /// Takes both fingers' positions on every update of the gesture. Returns
  /// true when this update should only move the picture, not zoom it.
  bool update(Offset a, Offset b) {
    final refA = _refA, refB = _refB;
    final span = (a - b).distance;
    if (refA == null || refB == null) {
      _refA = a;
      _refB = b;
      return false;
    }
    final locked = _lockedSpan;
    if (locked != null &&
        (span - locked).abs() >=
            max(kTwoFingerDecideDistance, locked * kTwoFingerRezoomRatio)) {
      _lockedSpan = null;
      _refA = a;
      _refB = b;
      return false;
    }
    final travel = ((a - refA) + (b - refB)).distance / 2;
    final spreadChange = (span - (refA - refB).distance).abs();
    if (max(travel, spreadChange) >= kTwoFingerDecideDistance) {
      // A stretch that was mostly travel locks the zoom, or, when already
      // locked, takes the slow drift of the fingers' distance as the new lock.
      if (spreadChange <= travel * kTwoFingerPanSpreadRatio) {
        _lockedSpan = span;
      }
      _refA = a;
      _refB = b;
    }
    return _lockedSpan != null;
  }
}
