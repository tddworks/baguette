import test from 'node:test';
import assert from 'node:assert/strict';
import { viewpointModes } from '../../../Sources/Baguette/Resources/Web/page/internal/viewpoint-modes.js';

// A headset's camera modes on the toolbar, as Device Hub lays them out: one
// segmented group — Interact, Free look, Pan, Orbit, Dolly — exactly one
// selected, Interact first.
function rig() {
  const looked = [];
  const screen = { lookWith(mode) { looked.push(mode); } };
  const buttons = ['interact', 'look', 'pan', 'orbit', 'dolly'].map((arg) => ({
    dataset: { arg },
    attributes: {},
    setAttribute(name, value) { this.attributes[name] = value; },
  }));
  const modes = viewpointModes({ screen: () => screen, buttons: () => buttons });
  const selected = () => buttons.filter((b) => b.attributes['aria-pressed'] === 'true').map((b) => b.dataset.arg);
  return { modes, looked, selected };
}

test('should select the mode clicked and only that one', () => {
  const { modes, selected } = rig();

  modes.pick('orbit');

  assert.deepEqual(selected(), ['orbit']);
});

test('should drag the camera in the mode clicked', () => {
  const { modes, looked } = rig();

  modes.pick('pan');

  assert.deepEqual(looked, ['pan']);
});

test('should keep a mode selected when it is clicked again', () => {
  const { modes, looked, selected } = rig();

  modes.pick('look');
  modes.pick('look');

  assert.deepEqual(selected(), ['look']);
  assert.deepEqual(looked, ['look', 'look']);
});

test('should hand the pointer back when Interact is clicked', () => {
  const { modes, looked, selected } = rig();

  modes.pick('dolly');
  modes.pick('interact');

  assert.deepEqual(selected(), ['interact']);
  assert.deepEqual(looked, ['dolly', null]);
});

test('should still select the mode when the screen has not mounted yet', () => {
  const buttons = [{ dataset: { arg: 'look' }, attributes: {}, setAttribute(n, v) { this.attributes[n] = v; } }];
  const modes = viewpointModes({ screen: () => null, buttons: () => buttons });

  modes.pick('look');

  assert.equal(buttons[0].attributes['aria-pressed'], 'true');
});
