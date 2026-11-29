import test from 'node:test';
import assert from 'node:assert/strict';
import { CARPLAY_SLOT } from '../../../../Sources/Baguette/Resources/Web/families/simulator/internal/carplay.js';
import { CompanionScreens } from '../../../../Sources/Baguette/Resources/Web/families/simulator/internal/companion-screens.js';

test('should call the CarPlay slot CarPlay while keeping the wire key external', () => {
  assert.equal(CARPLAY_SLOT.label, 'CarPlay');
  assert.equal(CARPLAY_SLOT.id, 'external');
});

test('should say no CarPlay car is attached when there is none', () => {
  assert.equal(CARPLAY_SLOT.absentTitle, 'No CarPlay car attached');
});

test('should explain attaching with the Attach a CarPlay display button', () => {
  assert.ok(CARPLAY_SLOT.instructions.some((step) => /Attach a CarPlay display/.test(step)));
});

test('should not send people to Simulator.app first when no CarPlay car is attached', () => {
  assert.ok(!/Simulator\.app/.test(CARPLAY_SLOT.instructions[0]));
});

test('should be the rail slot that streams the CarPlay plane', () => {
  const external = CompanionScreens.from({ external: { available: false } }).entries()
    .find((entry) => entry.id === 'external');
  assert.equal(external.label, CARPLAY_SLOT.label);
  assert.deepEqual(external.instructions, CARPLAY_SLOT.instructions);
});
