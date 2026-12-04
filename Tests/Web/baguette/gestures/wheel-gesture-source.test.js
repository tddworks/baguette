import test from 'node:test';
import assert from 'node:assert/strict';
import { WheelGestureSource } from '../../../../Sources/Baguette/Resources/Web/baguette/gestures/wheel-gesture-source.js';
import { FakeElement, fakeEvent, fakeScreen, fakeOverlay } from '../../helpers/fake-dom.js';

function wheelEvent(overrides) {
  return fakeEvent({ deltaX: 0, deltaY: 0, ctrlKey: false, clientX: 200, clientY: 400, ...overrides });
}

test('should pan with two fingers centred on the cursor when the wheel turns', () => {
  const WGS = WheelGestureSource;
  const screen = fakeScreen({ width: 390, height: 844 });
  const el = new FakeElement({ left: 0, top: 0, width: 390, height: 844 });
  const source = new WGS(screen);
  source.attach(el);

  el.fire('wheel', wheelEvent({ deltaX: 0, deltaY: 0 }));

  assert.equal(screen.calls.touchDown.length, 1);
  const [f1, f2] = screen.calls.touchDown[0].fingers;
  assert.equal(f1.y, f2.y, 'pan fingers start on a horizontal line through the cursor');
  assert.ok(f1.x > f2.x);
});

test('should pinch with two fingers when the wheel turns with Control held', () => {
  const WGS = WheelGestureSource;
  const screen = fakeScreen({ width: 390, height: 844 });
  const el = new FakeElement({ left: 0, top: 0, width: 390, height: 844 });
  const source = new WGS(screen);
  source.attach(el);

  el.fire('wheel', wheelEvent({ ctrlKey: true }));
  assert.equal(screen.calls.touchDown.length, 1);

  // Scrolling up (negative deltaY) grows the pinch spread.
  el.fire('wheel', wheelEvent({ ctrlKey: true, deltaY: -100 }));
  const lastMove = screen.calls.touchMove.at(-1);
  const spread = Math.abs(lastMove.fingers[0].x - lastMove.fingers[1].x);
  assert.ok(spread > 160, `expected spread to grow past the base 160pt, got ${spread}`);
});

test('should close a pan before opening a pinch when Control is pressed mid-stream', () => {
  const WGS = WheelGestureSource;
  const screen = fakeScreen({ width: 390, height: 844 });
  const el = new FakeElement({ left: 0, top: 0, width: 390, height: 844 });
  const source = new WGS(screen);
  source.attach(el);

  el.fire('wheel', wheelEvent({ ctrlKey: false }));
  assert.equal(screen.calls.touchDown.length, 1);
  assert.equal(screen.calls.touchUp.length, 0);

  el.fire('wheel', wheelEvent({ ctrlKey: true }));
  assert.equal(screen.calls.touchUp.length, 1, 'the pan stream was closed');
  assert.equal(screen.calls.touchDown.length, 2, 'a fresh pinch stream opened');
});

test('should close the stream and clear the overlay once the wheel goes idle', (t) => {
  t.mock.timers.enable({ apis: ['setTimeout'] });
  const WGS = WheelGestureSource;
  const screen = fakeScreen({ width: 390, height: 844 });
  const overlay = fakeOverlay();
  const el = new FakeElement({ left: 0, top: 0, width: 390, height: 844 });
  const source = new WGS(screen, { overlay });
  source.attach(el);

  el.fire('wheel', wheelEvent({}));
  assert.equal(screen.calls.touchUp.length, 0);

  t.mock.timers.tick(120);
  assert.equal(screen.calls.touchUp.length, 1);
  assert.equal(overlay.calls.clear, 1);
});

test('should open no new stream once detached', () => {
  const WGS = WheelGestureSource;
  const screen = fakeScreen({ width: 390, height: 844 });
  const el = new FakeElement({ left: 0, top: 0, width: 390, height: 844 });
  const source = new WGS(screen);
  source.attach(el);
  source.detach();

  el.fire('wheel', wheelEvent({}));
  assert.equal(screen.calls.touchDown.length, 0);
});

test('should draw both fingertips moving the same way when two fingers pan', () => {
  const WGS = WheelGestureSource;
  const screen = fakeScreen({ width: 390, height: 844 });
  const overlay = fakeOverlay();
  const el = new FakeElement({ left: 0, top: 0, width: 390, height: 844 });
  new WGS(screen, { overlay }).attach(el);

  el.fire('wheel', wheelEvent({ clientX: 200, clientY: 400 }));
  const [a0, b0] = overlay.calls.setFingers.at(-1);
  el.fire('wheel', wheelEvent({ clientX: 200, clientY: 400, deltaX: -30, deltaY: 0 }));
  const [a1, b1] = overlay.calls.setFingers.at(-1);

  assert.ok(Math.abs(a1.x - a0.x - 30) < 1e-9, 'the first fingertip moves with the fingers');
  assert.ok(Math.abs(b1.x - b0.x - 30) < 1e-9, 'the second fingertip moves the same way');
  assert.ok(Math.abs(a1.y - b1.y) < 1e-9);
});
