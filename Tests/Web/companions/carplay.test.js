import test from 'node:test';
import assert from 'node:assert/strict';
import { carPlaySlot } from '../../../Sources/Baguette/Resources/Web/companions/internal/carplay.js';
import { CompanionScreens } from '../../../Sources/Baguette/Resources/Web/companions/internal/companion-screens.js';

const simulatorCar = carPlaySlot('tvout');
const phoneCar = carPlaySlot('carplay-simulator');

test('should call the CarPlay slot CarPlay while keeping the wire key external', () => {
  for (const slot of [simulatorCar, phoneCar]) {
    assert.equal(slot.label, 'CarPlay');
    assert.equal(slot.id, 'external');
  }
});

test('should say no CarPlay car is attached when there is none', () => {
  assert.equal(simulatorCar.absentTitle, 'No CarPlay car attached');
  assert.equal(phoneCar.absentTitle, 'No CarPlay car attached');
});

test('should explain attaching with the Attach a CarPlay display button', () => {
  for (const slot of [simulatorCar, phoneCar]) {
    assert.ok(slot.instructions.some((step) => /Attach a CarPlay display/.test(step)));
  }
});

test('should not send people to Simulator.app first when no CarPlay car is attached', () => {
  assert.ok(!/Simulator\.app/.test(simulatorCar.instructions[0]));
});

test("should explain a simulator's car is its TVOut screen", () => {
  assert.ok(simulatorCar.instructions.some((step) => /TVOut/.test(step)));
});

test("should explain a phone's car is Apple's CarPlay Simulator, on a cable and unlocked", () => {
  assert.ok(phoneCar.instructions.some((step) => /CarPlay Simulator/.test(step)));
  assert.ok(phoneCar.instructions.some((step) => /unlock/i.test(step)));
  assert.ok(phoneCar.instructions.some((step) => /Screen Recording/.test(step) && /Accessibility/.test(step)));
  assert.ok(!phoneCar.instructions.some((step) => /TVOut/.test(step)));
});

test("should be the rail slot that shows the device's own car", () => {
  const external = (car) => CompanionScreens.from({ external: { available: false } }, { car }).entries()
    .find((entry) => entry.id === 'external');
  assert.deepEqual(external('tvout').instructions, simulatorCar.instructions);
  assert.deepEqual(external('carplay-simulator').instructions, phoneCar.instructions);
});

test('should describe a simulator car when the device names none', () => {
  const external = CompanionScreens.from({ external: { available: false } }).entries()
    .find((entry) => entry.id === 'external');
  assert.deepEqual(external.instructions, simulatorCar.instructions);
});
