import test from 'node:test';
import assert from 'node:assert/strict';
import { PointerInterpreter } from '../../../../Sources/Baguette/Resources/Web/baguette/gestures/pointer-interpreter.js';
import { FakeElement, fakeScreen, installFakeDocument } from '../../helpers/fake-dom.js';

test('should turn the wheel into two fingers on a screen', (t) => {
  const doc = installFakeDocument();
  const previous = global.window;
  global.window = new FakeElement();
  t.after(() => { doc.uninstall(); global.window = previous; });
  const el = new FakeElement();

  new PointerInterpreter(fakeScreen()).attach(el);

  assert.equal(el.listenerCount('wheel'), 1);
});

test('should leave the wheel alone when the camera has it', (t) => {
  const doc = installFakeDocument();
  const previous = global.window;
  global.window = new FakeElement();
  t.after(() => { doc.uninstall(); global.window = previous; });
  const el = new FakeElement();

  new PointerInterpreter(fakeScreen(), { wheel: false }).attach(el);

  assert.equal(el.listenerCount('wheel'), 0);
});
