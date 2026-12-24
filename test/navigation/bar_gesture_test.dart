import 'package:flutter_test/flutter_test.dart';
import 'package:phone_intake_flutter/navigation/bar_gesture.dart';

/// Unit-tests the pure drag state machine of the mobile bottom bar.
///
/// Convention («за пальцем», finger-tracking): the finger moving LEFT moves
/// the indicator towards the PREVIOUS item (lower index), the finger moving
/// RIGHT towards the NEXT one — the same mapping as the content swipe.
void main() {
  late List<double> positions;
  late List<int> nearests;
  late List<(double, double)> settles;
  late BarDragController controller;

  BarDragController build() => BarDragController(
    upperBound: 3,
    onPosition: positions.add,
    onNearestChanged: nearests.add,
    onSettle: (target, velocity) => settles.add((target, velocity)),
  );

  setUp(() {
    positions = [];
    nearests = [];
    settles = [];
    controller = build();
  });

  group('update tracks the finger', () {
    test('finger left moves the position towards the previous item', () {
      controller.start(startPosition: 1, nearest: 1);
      controller.update(-30, 60);
      expect(positions.last, 0.5);
    });

    test('finger right moves the position towards the next item', () {
      controller.start(startPosition: 1, nearest: 1);
      controller.update(30, 60);
      expect(positions.last, 1.5);
    });

    test('position is clamped to [0, upperBound]', () {
      controller.start(startPosition: 0, nearest: 0);
      controller.update(-120, 60); // would go to −2
      expect(positions.last, 0.0);
      controller = build();
      controller.start(startPosition: 3, nearest: 3);
      controller.update(120, 60); // would go to 5
      expect(positions.last, 3.0);
    });
  });

  group('nearest crossings', () {
    test('exactly one onNearestChanged per crossing', () {
      controller.start(startPosition: 1, nearest: 1);
      controller.update(25, 60); // 1.42 → still nearest 1
      expect(nearests, isEmpty);
      controller.update(15, 60); // 1.67 → rounds to 2
      expect(nearests, [2]);
      controller.update(-10, 60); // back to 1.5 → still rounds to 2
      expect(nearests, [2]);
      controller.update(-14, 60); // 1.27 → back to 1
      expect(nearests, [2, 1]);
    });

    test('no event while hovering around .5 of the same slot', () {
      controller.start(startPosition: 1, nearest: 1);
      controller.update(-30, 60); // 0.5 → rounds to 1 (half away from zero)
      expect(nearests, isEmpty);
    });
  });

  group('end (settle)', () {
    test('fast flick left → previous item', () {
      controller.start(startPosition: 1, nearest: 1);
      controller.update(-10, 60);
      controller.end(-120, 60); // −2 slots/s
      expect(settles.single.$1, 0);
      expect(settles.single.$2, closeTo(-2, 1e-9));
    });

    test('fast flick right → next item', () {
      controller.start(startPosition: 1, nearest: 1);
      controller.update(10, 60);
      controller.end(120, 60); // +2 slots/s
      expect(settles.single.$1, 2);
    });

    test('slow drag left past half a slot → previous item', () {
      controller.start(startPosition: 1, nearest: 1);
      controller.update(-50, 60);
      controller.end(0, 60);
      expect(settles.single.$1, 0);
    });

    test('slow drag right past half a slot → next item', () {
      controller.start(startPosition: 1, nearest: 1);
      controller.update(50, 60);
      controller.end(0, 60);
      expect(settles.single.$1, 2);
    });

    test('small slow drag stays on the start item', () {
      controller.start(startPosition: 1, nearest: 1);
      controller.update(-29, 60);
      controller.end(0, 60);
      expect(settles.last.$1, 1);
      controller = build();
      controller.start(startPosition: 1, nearest: 1);
      controller.update(29, 60);
      controller.end(0, 60);
      expect(settles.last.$1, 1);
    });

    test('base is the committed start position, not the live nearest '
        '(no double-count)', () {
      // Drag two full slots right: the nearest advanced to 3, but the
      // original strip contract moves at most one tab per gesture.
      controller.start(startPosition: 1, nearest: 1);
      controller.update(120, 60); // position 3, nearest 3
      controller.end(0, 60);
      expect(settles.single.$1, 2);
    });

    test('target is clamped to the bounds', () {
      controller.start(startPosition: 3, nearest: 3);
      controller.update(40, 60);
      controller.end(120, 60); // would go to 4 → clamped to 3
      expect(settles.single.$1, 3);
    });
  });

  group('cancel', () {
    test('returns to the last nearest item', () {
      controller.start(startPosition: 1, nearest: 1);
      controller.update(70, 60); // nearest 2
      controller.cancel();
      expect(settles.single, (2.0, 0.0));
      expect(controller.dragging.value, isFalse);
    });

    test('without a crossing returns to the start item', () {
      controller.start(startPosition: 1, nearest: 1);
      controller.update(10, 60);
      controller.cancel();
      expect(settles.single, (1.0, 0.0));
    });
  });
}
