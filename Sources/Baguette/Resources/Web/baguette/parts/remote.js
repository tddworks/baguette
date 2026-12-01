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
const GLYPHS = { home: '▭', back: '‹', select: '', up: '▴', down: '▾', left: '◂', right: '▸',
                 'play-pause': '⏯' };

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
    container.style.gap = '16px';
    const face = Remote.face(this.def.buttons);
    const panel = document.createElement('div');
    panel.className = 'bg-remote';
    panel.setAttribute('role', 'group');
    panel.setAttribute('aria-label', 'Remote');
    panel.style.cssText =
      'display:flex;flex-direction:column;align-items:center;gap:12px;width:112px;flex:none;'
      + 'padding:16px 12px;border-radius:30px;background:#2c2c2e;box-shadow:0 2px 10px rgba(0,0,0,.35);';

    const pad = document.createElement('div');
    pad.style.cssText =
      'position:relative;width:96px;height:96px;border-radius:50%;background:#3a3a3c;';
    const edge = 'background:transparent;border-radius:6px;';
    const spots = {
      up:     edge + 'top:4px;left:34px;width:28px;height:24px;',
      down:   edge + 'bottom:4px;left:34px;width:28px;height:24px;',
      left:   edge + 'left:4px;top:34px;width:24px;height:28px;',
      right:  edge + 'right:4px;top:34px;width:24px;height:28px;',
      select: 'top:30px;left:30px;width:36px;height:36px;border-radius:50%;background:#48484a;',
    };
    for (const [id, button] of Object.entries(face.clickpad)) {
      pad.appendChild(this._key(button, 'position:absolute;' + spots[id]));
    }
    panel.appendChild(pad);

    const below = document.createElement('div');
    below.style.cssText = 'display:grid;grid-template-columns:repeat(2,40px);gap:10px;justify-content:center;';
    for (const button of face.below) {
      below.appendChild(this._key(button, 'width:40px;height:40px;border-radius:50%;background:#3a3a3c;'));
    }
    panel.appendChild(below);

    container.appendChild(panel);
    this.element = panel;
    return panel;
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
    key.textContent = GLYPHS[button.id] ?? Remote.label(button.id);
    key.style.cssText = 'border:none;color:#f2f2f7;font:14px -apple-system,system-ui,sans-serif;'
      + 'cursor:pointer;padding:0;' + style;
    let pressedAt = 0;
    key.addEventListener('pointerdown', (ev) => {
      ev.preventDefault();
      pressedAt = performance.now();
      key.style.filter = 'brightness(1.4)';
    });
    const release = (send) => {
      key.style.filter = '';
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
