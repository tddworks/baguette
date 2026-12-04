import test from 'node:test';
import assert from 'node:assert/strict';
import { ViewpointGestureSource } from '../../../../Sources/Baguette/Resources/Web/baguette/gestures/viewpoint-gesture-source.js';
import { FakeElement, fakeEvent } from '../../helpers/fake-dom.js';

// A Vision Pro's screen, 2732 points wide, shown 683 pixels wide: one
// pixel dragged is four points.
function rig(mode = 'look') {
  const moves = [];
  const screen = {
    size: { width: 2732, height: 2048 },
    viewpoint(move, delta) { moves.push({ move, ...delta }); },
  };
  const el = new FakeElement({ left: 0, top: 0, width: 683, height: 512 });
  const source = new ViewpointGestureSource(screen, { mode });
  source.attach(el);
  return { el, moves, source };
}

const at = (clientX, clientY, extra = {}) => fakeEvent({ clientX, clientY, button: 0, ...extra });

test('should move the camera by the points dragged since the last move', () => {
  const { el, moves } = rig('orbit');

  el.fire('mousedown', at(100, 100));
  el.fire('mousemove', at(110, 95));
  el.fire('mousemove', at(130, 95));

  assert.deepEqual(moves, [
    { move: 'orbit', dx: 40, dy: -20 },
    { move: 'orbit', dx: 80, dy: 0 },
  ]);
});

test('should move nothing when the pointer moves with no button down', () => {
  const { el, moves } = rig();

  el.fire('mousemove', at(110, 95));
  el.fire('mousedown', at(100, 100));
  el.fire('mouseup', at(100, 100));
  el.fire('mousemove', at(150, 95));

  assert.deepEqual(moves, []);
});

test('should dolly by the wheel whatever the mode', () => {
  const { el, moves } = rig('pan');

  el.fire('wheel', fakeEvent({ deltaX: 0, deltaY: 25 }));

  assert.deepEqual(moves, [{ move: 'dolly', dx: 0, dy: 100 }]);
});

test('should move nothing once detached', () => {
  const { el, moves, source } = rig();

  source.detach();
  el.fire('mousedown', at(100, 100));
  el.fire('mousemove', at(110, 100));
  el.fire('wheel', fakeEvent({ deltaX: 0, deltaY: 25 }));

  assert.deepEqual(moves, []);
});
