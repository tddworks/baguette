import test from 'node:test';
import assert from 'node:assert/strict';
import { CameraWheelSource } from '../../../../Sources/Baguette/Resources/Web/baguette/gestures/camera-wheel-source.js';
import { FakeElement, fakeEvent } from '../../helpers/fake-dom.js';

// A headset's trackpad, as Device Hub reads it: two fingers scrolling slide
// the space, a pinch moves into it — whatever the pointer's mode. A Vision
// Pro's screen, 2732 points wide, shown 683 pixels wide: a pixel is four
// points.
function rig() {
  const moves = [];
  const screen = {
    size: { width: 2732, height: 2048 },
    viewpoint(move, delta) { moves.push({ move, ...delta }); },
  };
  const el = new FakeElement({ left: 0, top: 0, width: 683, height: 512 });
  const source = new CameraWheelSource(screen);
  source.attach(el);
  return { el, moves, source };
}

test('should slide the space with the fingers when two fingers scroll', () => {
  const { el, moves } = rig();

  // Natural scrolling: fingers moving right and up report deltaX < 0, deltaY > 0.
  el.fire('wheel', fakeEvent({ deltaX: -10, deltaY: 25 }));

  assert.deepEqual(moves, [{ move: 'pan', dx: 40, dy: -100 }]);
});

test('should move into the space when the trackpad pinches open', () => {
  const { el, moves } = rig();

  el.fire('wheel', fakeEvent({ deltaX: 0, deltaY: -5, ctrlKey: true }));

  assert.equal(moves.length, 1);
  assert.equal(moves[0].move, 'dolly');
  assert.ok(moves[0].dy < 0, 'a pinch open steps forward');
});

test('should move out of the space when the trackpad pinches closed', () => {
  const { el, moves } = rig();

  el.fire('wheel', fakeEvent({ deltaX: 0, deltaY: 5, ctrlKey: true }));

  assert.ok(moves[0].dy > 0);
});

test('should move nothing once detached', () => {
  const { el, moves, source } = rig();

  source.detach();
  el.fire('wheel', fakeEvent({ deltaX: 0, deltaY: 25 }));

  assert.deepEqual(moves, []);
});
