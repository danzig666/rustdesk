import 'package:flutter_hbb/common/widgets/two_finger_gesture.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const a = Offset(100, 300);
  const b = Offset(200, 300);

  group('with finger positions', () {
    test('both fingers moving the same way scroll', () {
      expect(
          classifyTwoFingerMovement(
              a, b, a + const Offset(0, 30), b + const Offset(0, 30)),
          TwoFingerGesture.scroll);
    });

    test('a scroll whose spacing changes a lot still scrolls', () {
      // One finger lags and drifts sideways: spacing changes 15 px of 30 moved.
      expect(
          classifyTwoFingerMovement(
              a, b, a + const Offset(-5, 30), b + const Offset(10, 20)),
          TwoFingerGesture.scroll);
    });

    test('fingers moving apart or together zoom', () {
      expect(
          classifyTwoFingerMovement(
              a, b, a - const Offset(20, 0), b + const Offset(20, 0)),
          TwoFingerGesture.zoom);
      expect(
          classifyTwoFingerMovement(
              a, b, a + const Offset(20, 5), b - const Offset(20, 5)),
          TwoFingerGesture.zoom);
    });

    test('a pinch moving only one finger zooms', () {
      expect(classifyTwoFingerMovement(a, b, a, b + const Offset(40, 0)),
          TwoFingerGesture.zoom);
    });

    test('a drag whose second finger starts late is not taken for a pinch', () {
      // Fingers on a diagonal: one moving alone changes their distance.
      const c = Offset(170, 230);
      expect(
          classifyTwoFingerMovement(
              a, c, a + const Offset(0, 18), c + const Offset(0, 2)),
          TwoFingerGesture.undecided);
      expect(
          classifyTwoFingerMovement(
              a, c, a + const Offset(0, 30), c + const Offset(0, 12)),
          TwoFingerGesture.scroll);
    });

    test('a small wobble is not decided yet', () {
      expect(
          classifyTwoFingerMovement(
              a, b, a + const Offset(3, 4), b + const Offset(-2, 5)),
          TwoFingerGesture.undecided);
    });
  });

  group('after the zoom, without lifting', () {
    // Feeds the lock a straight movement of both fingers in small steps and
    // returns whether its last update only moved the picture.
    bool move(TwoFingerPanLock lock, Offset fromA, Offset fromB, Offset byA,
        Offset byB) {
      var panOnly = false;
      for (var i = 1; i <= 10; i++) {
        panOnly = lock.update(fromA + byA * (i / 10), fromB + byB * (i / 10));
      }
      return panOnly;
    }

    test('dragging both fingers moves the picture without zooming', () {
      final lock = TwoFingerPanLock();
      expect(move(lock, a, b, const Offset(-30, 0), const Offset(30, 0)),
          isFalse);
      // The fingers' distance wobbles by a few pixels during the drag.
      expect(
          move(lock, a - const Offset(30, 0), b + const Offset(30, 0),
              const Offset(0, 60), const Offset(4, 56)),
          isTrue);
    });

    test('pinching again zooms again', () {
      final lock = TwoFingerPanLock();
      expect(move(lock, a, b, const Offset(0, 60), const Offset(0, 60)),
          isTrue);
      expect(
          move(lock, a + const Offset(0, 60), b + const Offset(0, 60),
              const Offset(-20, 0), const Offset(20, 0)),
          isFalse);
    });
  });

  group('fallback without finger positions', () {
    test('drag with spacing wobble scrolls, pinch zooms', () {
      expect(classifyTwoFingerGesture(1.1, const Offset(0, 40)),
          TwoFingerGesture.scroll);
      expect(classifyTwoFingerGesture(1.25, const Offset(0, 25)),
          TwoFingerGesture.zoom);
    });
  });
}
