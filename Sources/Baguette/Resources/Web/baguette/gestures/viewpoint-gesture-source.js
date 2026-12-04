// ViewpointGestureSource — a headset's camera, driven like Device Hub's:
// in a camera mode (`look`, `pan`, `orbit`, `dolly`) a drag across the
// screen moves the camera by the points dragged since the last move, and
// the wheel dollies whatever the mode. It replaces the pointer gestures
// while a mode is on (Screen.lookWith). How far a drag goes is the
// server's (`ViewpointDrag`); this only measures points.
import { AttachableEventSource } from './attachable-event-source.js';

class ViewpointGestureSource extends AttachableEventSource {
  /**
   * @param {Screen} screen
   * @param {{ mode: 'look'|'pan'|'orbit'|'dolly' }} opts
   */
  constructor(screen, { mode }) {
    super(screen);
    this.mode = mode;
  }

  /** Pixels on the page → the device's screen points. */
  _points(dxPx, dyPx) {
    const r = this._el.getBoundingClientRect();
    const { width, height } = this.screen.size;
    return {
      dx: r.width ? (dxPx / r.width) * width : 0,
      dy: r.height ? (dyPx / r.height) * height : 0,
    };
  }

  _bind() {
    let last = null;
    const end = () => { last = null; };

    this._on(this._el, 'mousedown', (e) => {
      if (e.button !== 0) return;
      e.preventDefault();
      last = { x: e.clientX, y: e.clientY };
    });
    this._on(this._el, 'mousemove', (e) => {
      if (!last) return;
      const delta = this._points(e.clientX - last.x, e.clientY - last.y);
      last = { x: e.clientX, y: e.clientY };
      if (delta.dx || delta.dy) this.screen.viewpoint(this.mode, delta);
    });
    this._on(this._el, 'mouseup', end);
    this._on(this._el, 'mouseleave', end);
    this._on(this._el, 'wheel', (e) => {
      e.preventDefault();
      const delta = this._points(0, e.deltaY);
      if (delta.dy) this.screen.viewpoint('dolly', delta);
    }, { passive: false });
  }
}

export { ViewpointGestureSource };
