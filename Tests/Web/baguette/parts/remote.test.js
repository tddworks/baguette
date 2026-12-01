import test from 'node:test';
import assert from 'node:assert/strict';
import { Remote } from '../../../../Sources/Baguette/Resources/Web/baguette/parts/remote.js';

// An Apple TV's Siri Remote, as definition.json describes it: the buttons
// the device lays out on its remote, in the order of the remote.
const key = (id) => ({ id, envelope: { type: 'button', button: id } });
const siriRemote = {
  buttons: ['home', 'back', 'select', 'up', 'down', 'left', 'right', 'play-pause'].map(key),
};

/** A transport that records every button envelope it is handed. */
function recording() {
  const sent = [];
  return { sent, button(envelope, opts) { sent.push({ envelope, opts }); } };
}

test('should lay the clickpad out as its centre and four edges', () => {
  const face = Remote.face(siriRemote.buttons);

  assert.deepEqual(
    Object.fromEntries(Object.entries(face.clickpad).map(([edge, b]) => [edge, b.id])),
    { up: 'up', down: 'down', left: 'left', right: 'right', select: 'select' });
});

test('should lay the remote\'s other buttons out below the clickpad, in its order', () => {
  const face = Remote.face(siriRemote.buttons);

  assert.deepEqual(face.below.map((b) => b.id), ['back', 'home', 'play-pause']);
});

test('should keep a button the face has no place for below the clickpad', () => {
  const face = Remote.face([key('select'), key('mute')]);

  assert.deepEqual(face.below.map((b) => b.id), ['mute']);
});

test('should press a remote button with the envelope the device gave it', () => {
  const transport = recording();
  const remote = new Remote(siriRemote, transport);

  remote.press('back', { hold: 0.4 });

  assert.deepEqual(transport.sent, [{ envelope: { type: 'button', button: 'back' }, opts: { hold: 0.4 } }]);
});

test('should press nothing for a button the remote doesn\'t have', () => {
  const transport = recording();

  new Remote(siriRemote, transport).press('siri');

  assert.deepEqual(transport.sent, []);
});

test('should name each Siri Remote button the way the remote shows it', () => {
  assert.equal(Remote.label('home'), 'TV');
  assert.equal(Remote.label('back'), 'Back');
  assert.equal(Remote.label('play-pause'), 'Play/Pause');
  assert.equal(Remote.label('mute'), 'mute');
});
