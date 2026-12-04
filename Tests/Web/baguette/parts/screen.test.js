import test from 'node:test';
import assert from 'node:assert/strict';
import { Screen } from '../../../../Sources/Baguette/Resources/Web/baguette/parts/screen.js';
import { FakeElement, fakeEvent } from '../../helpers/fake-dom.js';

// Apple Watch Series 10 (46mm) as definition.json describes it: DeviceKit
// draws its bezel (`watch5b`) at about 2.2×, so the hole in the art is
// 458×538 while the watch's screen is 208×248 points.
const series10 = {
  points: { width: 208, height: 248 },
  viewport: { width: 502, height: 582 },
  rect: { x: 22, y: 22, width: 458, height: 538 },
};

test('should size gestures in the device\'s screen points, not the bezel art\'s pixels', () => {
  const screen = new Screen(series10, {});

  assert.deepEqual(screen.size, { width: 208, height: 248 });
});

test('should size gestures by the hole in the bezel when the device names no screen size', () => {
  const screen = new Screen({ ...series10, points: null }, {});

  assert.deepEqual(screen.size, { width: 458, height: 538 });
});

// A Vision Pro's camera modes: while one is on, a drag moves the camera
// instead of reaching the pointer gestures.
function headsetScreen() {
  const sent = [];
  const screen = new Screen({ points: { width: 2732, height: 2048 }, rect: { width: 1, height: 1 } }, {
    viewpoint(move, delta) { sent.push({ move, ...delta }); },
  });
  const pointer = { attached: 0, detached: 0, attach() { this.attached += 1; }, detach() { this.detached += 1; } };
  screen.element = new FakeElement({ left: 0, top: 0, width: 683, height: 512 });
  screen._interpreter = pointer;
  return { screen, sent, pointer };
}

test('should move the camera by a drag while a camera mode is on', () => {
  const { screen, sent, pointer } = headsetScreen();

  screen.lookWith('pan');
  screen.element.fire('mousedown', fakeEvent({ button: 0, clientX: 10, clientY: 10 }));
  screen.element.fire('mousemove', fakeEvent({ clientX: 11, clientY: 10 }));

  assert.equal(pointer.detached, 1);
  assert.deepEqual(sent, [{ move: 'pan', dx: 4, dy: 0 }]);
});

test('should hand drags back to the pointer gestures when the camera mode is turned off', () => {
  const { screen, sent, pointer } = headsetScreen();

  screen.lookWith('look');
  screen.lookWith(null);
  screen.element.fire('mousedown', fakeEvent({ button: 0, clientX: 10, clientY: 10 }));
  screen.element.fire('mousemove', fakeEvent({ clientX: 11, clientY: 10 }));

  assert.equal(pointer.attached, 1);
  assert.deepEqual(sent, []);
});

test('should drag in the newest camera mode when another is picked', () => {
  const { screen, sent } = headsetScreen();

  screen.lookWith('look');
  screen.lookWith('orbit');
  screen.element.fire('mousedown', fakeEvent({ button: 0, clientX: 10, clientY: 10 }));
  screen.element.fire('mousemove', fakeEvent({ clientX: 11, clientY: 10 }));

  assert.deepEqual(sent, [{ move: 'orbit', dx: 4, dy: 0 }]);
});
