// CameraWheelSource — a headset's trackpad, read as Device Hub reads it:
// two fingers scrolling slide the space with the fingers (its truck and
// pedestal), a pinch — which a browser reports as a wheel with Control —
// moves into or out of it (dolly). Whatever the pointer's mode: Interact
// clicks and drags, the trackpad moves the camera. How far a move goes is
// the server's (`ViewpointDrag`); this only measures points.
import { AttachableEventSource } from './attachable-event-source.js';

// A pinch reports a few pixels a step; this many make a step of dolly.
const PINCH_GAIN = 4;

class CameraWheelSource extends AttachableEventSource {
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
    this._on(this._el, 'wheel', (e) => {
      e.preventDefault();
      if (e.ctrlKey) {
        const delta = this._points(0, e.deltaY * PINCH_GAIN);
        if (delta.dy) this.screen.viewpoint('dolly', delta);
        return;
      }
      // The world follows the fingers, as a drag in Pan does: the scroll
      // delta is the content's way, the opposite of the fingers'.
      const delta = this._points(-e.deltaX, -e.deltaY);
      if (delta.dx || delta.dy) this.screen.viewpoint('pan', delta);
    }, { passive: false });
  }
}

export { CameraWheelSource };
