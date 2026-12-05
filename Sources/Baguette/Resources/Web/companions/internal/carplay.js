// companions/internal/carplay.js — the CarPlay slot on the screens rail.
//
// What the slot says (its label, and how to get a car when there is none)
// and the button that attaches one. The rail (`screens-rail.js`) places it
// and opens the pane; the model of every slot is `companion-screens.js`.
// The Swift side is Sources/Devices/Simulator/CarPlay/; the research is
// docs/features/carplay/.
//
// Wire:
//   POST /devices/<udid>/carplay-display  → attach a car, answer the rail's probe

/**
 * The CarPlay slot, for the device's car: `tvout` (a simulator's TVOut
 * screen) or `carplay-simulator` (Apple's CarPlay Simulator, a phone on a
 * cable's car). `id` and the payload key stay `external` — the server's word
 * for the plane, and the wire contract — while what people read is CarPlay.
 */
export function carPlaySlot(car = 'tvout') {
  return {
    id: 'external',
    label: 'CarPlay',
    absentTitle: 'No CarPlay car attached',
    instructions: car === 'carplay-simulator' ? PHONE_CAR : SIMULATOR_CAR,
  };
}

// baguette describes a CarPlay car to the simulator, plugs it into the
// device's TVOut screen and starts a CarPlay session on it. Simulator.app's
// menu is only the older-Xcode fallback.
const SIMULATOR_CAR = [
  'Press Attach a CarPlay display. baguette plugs a CarPlay car into this simulator’s TVOut screen and starts CarPlay on it — this takes a few seconds.',
  'The simulator has to be a booted iPhone; other devices have no TVOut screen to attach a car to.',
  'If the pane stays black, press Try again: it plugs the car in afresh.',
  'On an Xcode older than 27, baguette uses Simulator.app’s I/O → External Displays → CarPlay instead, which needs Automation and Accessibility access for the terminal running baguette.',
];

// A phone's car is Apple's CarPlay Simulator: baguette opens it, connects its
// CarPlay session with the car's own connect button, and streams and taps its
// whole window.
const PHONE_CAR = [
  'Press Attach a CarPlay display. baguette opens Apple’s CarPlay Simulator and connects it to this iPhone on the cable — this takes a few seconds.',
  'Keep the iPhone unlocked while it connects — baguette starts CarPlay with the car’s own connect button, and a locked phone doesn’t answer it.',
  'CarPlay Simulator comes with Additional Tools for Xcode. Its window has to stay on screen (covered is fine, minimised is not).',
  'The terminal running baguette needs Screen Recording (to show the car) and Accessibility (to tap it) in System Settings → Privacy & Security.',
];

/**
 * Attaching a car: a button, then what to do if it fails.
 *
 * `onAttached(payload)` gets the route's fresh probe and answers whether
 * the pane could open; when it can't, this says so honestly instead of
 * claiming success.
 */
export function carPlayAttachControls({ udid, instructions, onAttached }) {
  const wrap = document.createElement('div');

  const button = document.createElement('button');
  button.className = 'screens-card-btn';
  button.textContent = 'Attach a CarPlay display';
  const note = document.createElement('p');
  note.className = 'screens-card-note';
  note.style.margin = '9px 0 0';

  button.addEventListener('click', async () => {
    button.disabled = true;
    button.textContent = 'Attaching…';
    note.textContent = 'Attaching a CarPlay car — this takes a few seconds.';
    let payload = null;
    let failure = null;
    try {
      const res = await fetch(
        '/devices/' + encodeURIComponent(udid) + '/carplay-display',
        { method: 'POST' }
      );
      payload = await res.json();
      if (!res.ok) failure = (payload && payload.error) || ('HTTP ' + res.status);
    } catch (error) {
      failure = String((error && error.message) || error);
    }
    button.disabled = false;
    button.textContent = 'Try again';

    if (failure) { note.textContent = failure; return; }

    if (onAttached(payload)) return;
    note.textContent =
      'CarPlay was attached, but there is nothing to stream yet. '
      + 'Give it a moment and try again.';
  });

  wrap.appendChild(button);
  wrap.appendChild(note);

  const or = document.createElement('p');
  or.className = 'screens-card-note';
  or.style.margin = '11px 0 6px';
  or.textContent = 'If it doesn’t attach:';
  wrap.appendChild(or);

  const list = document.createElement('ol');
  list.className = 'screens-steps';
  for (const step of instructions) {
    const item = document.createElement('li');
    item.textContent = step;
    list.appendChild(item);
  }
  wrap.appendChild(list);
  return wrap;
}

/** A physical phone's receiver choice, available even while its pane is open. */
export function carPlayReceiverControls({ udid, onBeforeSwitch = () => {}, onAttached }) {
  const wrap = document.createElement('div');
  const label = document.createElement('label');
  label.textContent = 'CarPlay receiver';
  const select = document.createElement('select');
  select.setAttribute('aria-label', 'CarPlay receiver');
  select.style.cssText = 'display:block;width:100%;margin:8px 0;padding:8px;border-radius:8px';
  const identity = document.createElement('label');
  identity.textContent = 'Custom identity folder (optional)';
  const directory = document.createElement('input');
  directory.type = 'text';
  directory.placeholder = 'Built-in identity';
  directory.setAttribute('aria-label', 'Accessory identity folder');
  directory.style.cssText = 'display:block;box-sizing:border-box;width:100%;margin:8px 0;padding:8px;border-radius:8px';
  identity.appendChild(directory);
  const button = document.createElement('button');
  button.className = 'screens-card-btn'; button.textContent = 'Connect'; button.disabled = true;
  const note = document.createElement('p'); note.className = 'screens-card-note';
  const path = '/devices/' + encodeURIComponent(udid);
  let choices = [];
  function update() {
    identity.hidden = select.value !== 'native';
    button.disabled = !choices.length;
    note.textContent = select.value === 'native'
      ? 'USB video and touch. Uses the built-in accessory identity unless you choose a custom folder.'
      : 'Connect through Apple’s CarPlay Simulator.';
  }
  async function request(url, options) {
    const response = await fetch(url, options);
    const payload = await response.json();
    if (!response.ok) throw new Error(payload.error || ('HTTP ' + response.status));
    return payload;
  }
  select.addEventListener('change', update);
  directory.addEventListener('input', update);
  button.addEventListener('click', async () => {
    button.disabled = true; select.disabled = true; directory.disabled = true;
    note.textContent = 'Connecting CarPlay…';
    try {
      await onBeforeSwitch();
      await request(path + '/carplay-receiver', {
        method: 'POST', headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ receiver: select.value, identityDirectory: directory.value.trim() }),
      });
      const payload = await request(path + '/carplay-display', { method: 'POST' });
      if (!onAttached(payload)) note.textContent = 'CarPlay connected but has no picture yet. Try again.';
    } catch (error) { note.textContent = error.message || String(error); }
    finally { select.disabled = false; directory.disabled = false; button.disabled = false; }
  });
  wrap.appendChild(label); wrap.appendChild(select); wrap.appendChild(identity);
  wrap.appendChild(button); wrap.appendChild(note);
  wrap.ready = (async () => {
    try {
      const state = await request(path + '/carplay-receiver', { cache: 'no-store' });
      choices = state.receivers || [];
      for (const receiver of choices) {
        const option = document.createElement('option'); option.value = receiver;
        option.textContent = receiver === 'native' ? 'Baguette · USB' : 'Apple CarPlay Simulator';
        select.appendChild(option);
      }
      select.value = state.receiver || choices[0] || '';
      directory.value = state.identityDirectory || '';
      wrap.hidden = choices.length === 0;
      update();
    } catch (error) { note.textContent = error.message || String(error); }
  })();
  return wrap;
}

/**
 * The car's screen, on the CarPlay pane's own label in the toolbar's
 * segmented look: "CarPlay [Standard | HomeView]". The server says which
 * screen the car has and which models' screens it takes; a click tells the car
 * (`POST …/carplay-receiver {"screen"}`) and the pane reopens on what it has.
 * `current` is the model whose screen the car has, or null for the standard
 * one. Hidden when the car takes no other screen.
 */
export function carPlayScreenChoice({ udid, onScreen }) {
  const path = '/devices/' + encodeURIComponent(udid) + '/carplay-receiver';
  const choice = document.createElement('div');
  choice.className = 'fmt-picker carplay-screen';
  choice.setAttribute('role', 'group');
  choice.setAttribute('aria-label', 'CarPlay screen');
  choice.hidden = true;
  choice.current = null;
  const reflect = () => {
    for (const button of choice.children) {
      const on = (button.dataset.screen || null) === choice.current;
      button.classList.toggle('active', on);
      button.setAttribute('aria-pressed', on ? 'true' : 'false');
    }
  };
  choice.ready = (async () => {
    try {
      const response = await fetch(path, { cache: 'no-store' });
      const state = await response.json();
      const screens = (response.ok && state.screens) || [];
      choice.current = (response.ok && state.screen) || null;
      for (const screen of [{ id: '', displayName: 'Standard' }, ...screens]) {
        const button = document.createElement('button');
        button.type = 'button';
        button.classList.add('fmt-btn');
        button.dataset.screen = screen.id;
        button.textContent = screen.displayName;
        button.addEventListener('click', async () => {
          const wanted = screen.id || null;
          if (button.disabled || wanted === choice.current) return;
          // One pick at a time: until the car has taken this one, no other
          // can be made, so an earlier answer never overrides a later click.
          for (const each of choice.children) each.disabled = true;
          try {
            const answer = await fetch(path, {
              method: 'POST', headers: { 'Content-Type': 'application/json' },
              body: JSON.stringify({ screen: wanted }),
            });
            if (!answer.ok) return;
            choice.current = ((await answer.json()).screen) || null;
            reflect();
            onScreen(choice.current);
          } finally {
            for (const each of choice.children) each.disabled = false;
          }
        });
        choice.appendChild(button);
      }
      reflect();
      choice.hidden = screens.length === 0;
    } catch (_) { choice.hidden = true; }
  })();
  return choice;
}
