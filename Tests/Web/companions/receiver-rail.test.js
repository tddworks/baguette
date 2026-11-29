import test from 'node:test';
import assert from 'node:assert/strict';
import { ScreensRail } from '../../../Sources/Baguette/Resources/Web/companions/internal/screens-rail.js';

test('should open receiver settings when the active phone CarPlay button is clicked', () => {
  const rail=new ScreensRail({udid:'phone',mount:{},screens:{car:'carplay-simulator'}});
  const entry={id:'external',canOpen:true};
  rail.open.add('external');
  let card;
  rail.showCard=entry=>{card=entry};
  rail.clicked(entry);
  assert.equal(card,entry);
  assert.equal(rail.open.has('external'),true);
});

test('should keep toggling the simulator CarPlay pane without a receiver selector', () => {
  const rail=new ScreensRail({udid:'sim',mount:{},screens:{car:'tvout'}});
  rail.open.add('external');rail.closeCard=()=>{};
  rail.closeScreen=id=>rail.open.delete(id);
  rail.clicked({id:'external',canOpen:true});
  assert.equal(rail.open.has('external'),false);
});
