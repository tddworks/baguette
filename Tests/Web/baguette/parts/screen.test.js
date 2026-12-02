import test from 'node:test';
import assert from 'node:assert/strict';
import { Screen } from '../../../../Sources/Baguette/Resources/Web/baguette/parts/screen.js';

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
