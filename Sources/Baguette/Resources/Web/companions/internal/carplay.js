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

// A phone's car is Apple's CarPlay Simulator, which connects to the phone on
// the cable as it launches; baguette streams the car's screen and clicks into
// it, and never enters CarPlay for you.
const PHONE_CAR = [
  'Press Attach a CarPlay display. baguette opens Apple’s CarPlay Simulator, which connects to this iPhone on the cable — this takes a few seconds.',
  'Keep the iPhone unlocked while it connects: a locked phone leaves the car on its own home screen. Tap the CarPlay icon there to enter CarPlay.',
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
