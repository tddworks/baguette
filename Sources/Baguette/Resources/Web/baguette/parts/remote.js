// Remote — a device's remote (an Apple TV's Siri Remote): the buttons the
// device lays out on it, drawn as the remote is — a clickpad of four edges
// and a centre, and the buttons below it — each press sent with the
// envelope the device gave it and the time it was held. A dumb sender:
// no HID codes, no knowledge of what a button does.

const CLICKPAD = ['up', 'down', 'left', 'right', 'select'];
/** The Siri Remote's buttons below its clickpad, top to bottom, left to right. */
const BELOW = ['back', 'home', 'play-pause'];
const LABELS = { home: 'TV', back: 'Back', select: 'Select', up: 'Up', down: 'Down',
                 left: 'Left', right: 'Right', 'play-pause': 'Play/Pause' };
/** Line icons, drawn as the Siri Remote prints them on its buttons. */
const ICONS = {
  back: '<path d="M14.5 6 8.5 12l6 6"/>',
  home: '<rect x="3.5" y="5.5" width="17" height="11.5" rx="2"/><path d="M9 20h6"/>',
  'play-pause': '<path d="M4.5 7v10l7-5z" fill="currentColor" stroke="none"/><path d="M15 7v10M19 7v10"/>',
};
const svg = (paths) => '<svg viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor"'
  + ' stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">' + paths + '</svg>';

class Remote {
  /**
   * @param {{buttons: {id: string, envelope: object}[]}} def  SimulatorDefinition.remote
   * @param {Transport} transport
   */
  constructor(def, transport) {
    this.def = def;
    this.transport = transport;
    this.element = null;
  }

  /** Where each button sits on the remote's face: the clickpad's edges
   *  and centre, then everything else below it, the Siri Remote's own
   *  buttons first in its order and any other after them. */
  static face(buttons) {
    const clickpad = {};
    for (const b of buttons) if (CLICKPAD.includes(b.id)) clickpad[b.id] = b;
    const rest = buttons.filter((b) => !CLICKPAD.includes(b.id));
    const known = BELOW.map((id) => rest.find((b) => b.id === id)).filter(Boolean);
    const other = rest.filter((b) => !BELOW.includes(b.id));
    return { clickpad, below: known.concat(other) };
  }

  /** The remote's own name for a button; an unknown one keeps its id. */
  static label(id) { return LABELS[id] || id; }

  /** Press `id` and hold it `hold` seconds. One the remote lacks is no press. */
  press(id, { hold = 0 } = {}) {
    const button = this.def.buttons.find((b) => b.id === id);
    if (button) this.transport.button(button.envelope, { hold });
  }

  /** Draw the remote beside the device in `container`, at its foot — a
   *  TV fills the width, so below it the remote would be cut off. */
  mount(container) {
    this._container = container;
    this._display = container.style.display;
    this._align = container.style.alignItems;
    this._gap = container.style.gap;
    container.style.display = 'flex';
    container.style.alignItems = 'flex-end';
    container.style.gap = '20px';

    const face = Remote.face(this.def.buttons);
    // The aluminium body: a tall rounded slab, lit from the top left.
    // A <section>, not a <div>: the page styles its device frame's child
    // divs as the bezel (a capped size, a transform transition), and a
    // remote laid on its own layer that way smears its straight edges.
    const body = document.createElement('section');
    body.className = 'bg-remote';
    body.setAttribute('role', 'group');
    body.setAttribute('aria-label', 'Siri Remote');
    body.style.cssText =
      'display:flex;flex-direction:column;align-items:center;gap:16px;flex:none;width:96px;'
      + 'padding:16px 12px 40px;border-radius:30px;box-sizing:border-box;'
      + 'background:linear-gradient(155deg,#f7f7f9 0%,#e3e4e8 40%,#c9cacf 100%);'
      // The rim is a 1px ring rather than a border: a border on a rounded
      // box draws its straight runs heavier than its curves.
      + 'box-shadow:0 0 0 1px rgba(0,0,0,.12),0 10px 24px rgba(0,0,0,.22),0 2px 4px rgba(0,0,0,.12);';

    // The clickpad: a dark ring whose edges click up / down / left /
    // right, around a centre that selects.
    const pad = document.createElement('div');
    pad.style.cssText =
      'position:relative;width:76px;height:76px;border-radius:50%;'
      + 'background:radial-gradient(circle at 50% 35%,#3a3a3c 0%,#1c1c1e 70%);'
      + 'box-shadow:inset 0 1px 1px rgba(255,255,255,.18),0 1px 2px rgba(0,0,0,.35);';
    const edge = 'position:absolute;background:transparent;display:flex;align-items:center;justify-content:center;';
    const spots = {
      up:     edge + 'top:0;left:22px;width:32px;height:22px;',
      down:   edge + 'bottom:0;left:22px;width:32px;height:22px;',
      left:   edge + 'left:0;top:22px;width:22px;height:32px;',
      right:  edge + 'right:0;top:22px;width:22px;height:32px;',
      select: 'position:absolute;top:22px;left:22px;width:32px;height:32px;border-radius:50%;'
        + 'background:radial-gradient(circle at 50% 30%,#4a4a4d 0%,#2a2a2c 80%);'
        + 'box-shadow:0 0 0 1px rgba(0,0,0,.5),inset 0 1px 1px rgba(255,255,255,.15);',
    };
    for (const [id, button] of Object.entries(face.clickpad)) {
      const key = this._key(button, spots[id]);
      // A dot marks where each edge clicks.
      if (id !== 'select') key.innerHTML = '<span style="width:4px;height:4px;border-radius:50%;'
        + 'background:rgba(255,255,255,.45);pointer-events:none;transition:background .09s,transform .09s"></span>';
      pad.appendChild(key);
    }
    body.appendChild(pad);

    // The buttons below it, two to a row: Back and TV, then Play/Pause.
    const below = document.createElement('div');
    below.style.cssText = 'display:grid;grid-template-columns:repeat(2,34px);gap:12px 14px;justify-content:center;';
    face.below.forEach((button, index) => {
      // A button left alone on the last row sits in its middle.
      const alone = index === face.below.length - 1 && face.below.length % 2 === 1;
      below.appendChild(this._key(button, (alone ? 'grid-column:1 / span 2;justify-self:center;' : '') +
        'width:34px;height:34px;border-radius:50%;display:flex;align-items:center;justify-content:center;'
        + 'background:radial-gradient(circle at 50% 30%,#3a3a3c 0%,#1c1c1e 75%);color:#f5f5f7;'
        + 'box-shadow:inset 0 1px 1px rgba(255,255,255,.15),0 1px 2px rgba(0,0,0,.35);'));
    });
    body.appendChild(below);

    container.appendChild(body);
    this.element = body;
    return body;
  }

  detach() {
    if (this.element && this.element.parentNode) this.element.parentNode.removeChild(this.element);
    this.element = null;
    if (this._container) {
      Object.assign(this._container.style, { display: this._display, alignItems: this._align, gap: this._gap });
      this._container = null;
    }
  }

  /** One button on the face, pressed for as long as the pointer holds it. */
  _key(button, style) {
    const key = document.createElement('button');
    key.type = 'button';
    key.dataset.button = button.id;
    key.title = Remote.label(button.id);
    key.setAttribute('aria-label', Remote.label(button.id));
    if (ICONS[button.id]) key.innerHTML = svg(ICONS[button.id]);
    else if (!CLICKPAD.includes(button.id)) key.textContent = Remote.label(button.id);
    key.style.cssText = 'border:none;padding:0;margin:0;cursor:pointer;color:#f5f5f7;outline:none;'
      + 'font:600 9px -apple-system,system-ui,sans-serif;transition:filter .09s,transform .09s,background .09s;' + style;
    let pressedAt = 0;
    const isEdge = CLICKPAD.includes(button.id) && button.id !== 'select';
    const dot = () => key.firstElementChild;
    /** How the key looks: at rest, under the pointer, or held down. */
    const look = (state) => {
      if (isEdge) {
        // An edge has no face of its own: it glows on the ring, and its dot lights.
        key.style.background = state === 'down'
          ? 'radial-gradient(ellipse at center,rgba(255,255,255,.30) 0%,rgba(255,255,255,0) 70%)'
          : state === 'hover'
            ? 'radial-gradient(ellipse at center,rgba(255,255,255,.12) 0%,rgba(255,255,255,0) 70%)'
            : 'transparent';
        if (dot()) {
          dot().style.background = state === 'rest' ? 'rgba(255,255,255,.45)' : 'rgba(255,255,255,.95)';
          dot().style.transform = state === 'down' ? 'scale(1.4)' : '';
        }
      } else {
        key.style.filter = state === 'down' ? 'brightness(.8)' : state === 'hover' ? 'brightness(1.25)' : '';
        key.style.transform = state === 'down' ? 'scale(.93)' : '';
      }
    };
    key.addEventListener('pointerenter', () => { if (!pressedAt) look('hover'); });
    key.addEventListener('pointerdown', (ev) => {
      ev.preventDefault();
      pressedAt = performance.now();
      look('down');
    });
    // Let go over the key, it is still under the pointer; off it, at rest.
    const release = (send) => {
      look(send ? 'hover' : 'rest');
      if (!pressedAt) return;
      const seconds = (performance.now() - pressedAt) / 1000;
      pressedAt = 0;
      if (send) this.press(button.id, { hold: seconds });
    };
    key.addEventListener('pointerup', (ev) => { ev.preventDefault(); release(true); });
    key.addEventListener('pointerleave', () => release(false));
    return key;
  }
}

export { Remote };
