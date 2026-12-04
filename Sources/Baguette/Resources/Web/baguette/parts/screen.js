// Screen — the device screen as a domain object. Owns the verbs
// (`tap`, `swipe`, …) the user invokes; emits them through the
// Transport. Knows nothing about wire formats, only about screen-
// space points: the device's screen points.
//
// PointerInterpreter (gestures/pointer-interpreter.js) hooks DOM
// events on the screen element and routes them back into THIS
// object's methods. Both directions cross the same domain
// boundary — the renderer / interpreter never serialises an
// envelope.
import { PinchOverlay } from '../gestures/pinch-overlay.js';
import { PointerInterpreter } from '../gestures/pointer-interpreter.js';
import { ScreenQuad } from '../gestures/screen-quad.js';
import { ViewpointGestureSource } from '../gestures/viewpoint-gesture-source.js';
import { CameraWheelSource } from '../gestures/camera-wheel-source.js';

class Screen {
  /**
   * @param {object} def       SimulatorDefinition.screen
   * @param {Transport} transport
   * @param {object} [opts]
   * @param {() => string} [opts.getOrientation]
   * @param {(msg:string, isErr?:boolean)=>void} [opts.log]
   */
  constructor(def, transport, { getOrientation, log } = {}) {
    this.def = def;
    this.transport = transport;
    this.getOrientation = getOrientation || (() => 'portrait');
    this.log = log || (() => {});
    this.element = null;       // bound at mount time
    this.canvas = null;
    this._interpreter = null;
    this._overlay = null;
    this._camera = null;       // ViewpointGestureSource while a camera mode is on
  }

  /** Called by Simulator once Bezel has built the DOM. */
  bindDOM({ screenArea, canvas }) {
    this.element = screenArea;
    this.canvas = canvas;
    let mapClientPoint;
    if (canvas && getComputedStyle(canvas).objectFit === 'contain') {
      mapClientPoint = (clientX, clientY) =>
        ScreenQuad.mapClientPointFromContain(
            canvas, clientX, clientY, this.size);
    }
    this.bindInteraction({ element: screenArea, overlayHost: screenArea, mapClientPoint });
  }

  /**
   * Bind the standard simulator interaction surface to any live view.
   * `mapClientPoint`, when supplied, overrides the default element-
   * rect-relative coordinate mapping — used by the 3D Interact mode,
   * where `element` is the whole canvas and the screen sits inside it
   * as a rotated, perspective-foreshortened quad.
   */
  bindInteraction({ element, overlayHost, mapClientPoint }) {
    this.unbindInteraction();
    this._bound = { element, overlayHost, mapClientPoint };
    this.element = element;
    this.transport.setScreenSize(this.def.rect.width, this.def.rect.height);
    this._overlay = new PinchOverlay(overlayHost || element);
    this._interpreter = new PointerInterpreter(this, {
      overlay: this._overlay,
      getOrientation: this.getOrientation,
      log: this.log,
      mapClientPoint,
      wheel: !this._cameraWheel,
    });
    this._interpreter.attach(element);
    if (this._cameraWheel) {
      this._wheel = new CameraWheelSource(this);
      this._wheel.attach(element);
    }
  }

  /**
   * A headset's trackpad moves its camera, as Device Hub's does: two fingers
   * slide the space and a pinch moves into it, in every pointer mode.
   */
  wheelMovesCamera() {
    if (this._cameraWheel) return;
    this._cameraWheel = true;
    if (this._bound) this.bindInteraction(this._bound);
  }

  /**
   * A headset's camera mode (`look`, `pan`, `orbit`, `dolly`): while one is
   * on, a drag moves the camera instead of reaching the pointer gestures;
   * `null` hands drags back to them.
   */
  lookWith(mode) {
    const wasLooking = !!this._camera;
    if (this._camera) { this._camera.detach(); this._camera = null; }
    if (!this.element) return;
    if (mode) {
      if (!wasLooking && this._interpreter) this._interpreter.detach();
      this._camera = new ViewpointGestureSource(this, { mode });
      this._camera.attach(this.element);
    } else if (wasLooking && this._interpreter) {
      this._interpreter.attach(this.element);
    }
  }

  unbindInteraction() {
    if (this._camera) { this._camera.detach(); this._camera = null; }
    if (this._wheel) { this._wheel.detach(); this._wheel = null; }
    if (this._interpreter) { this._interpreter.detach(); this._interpreter = null; }
    if (this._overlay) { this._overlay.detach(); this._overlay = null; }
  }

  detach() {
    this.unbindInteraction();
    this.element = null;
    this.canvas = null;
  }

  // --- domain verbs ---

  tap(point, opts) {
    this.transport.tap({
      x: point.x, y: point.y,
      duration: opts && opts.duration,
      edge: opts && opts.edge,
    });
  }

  swipe({ from, to, duration }) {
    this.transport.swipe({ from, to, duration });
  }

  /** The pointer over the screen with no button down, in screen points. */
  hover(point) { this.transport.hover(point); }

  /** A headset's camera moved by a drag in `move`'s mode, or reset. */
  viewpoint(move, delta) { this.transport.viewpoint(move, delta); }

  touchDown(fingers, opts) { this.transport.touchDown(fingers, opts); }
  touchMove(fingers, opts) { this.transport.touchMove(fingers, opts); }
  touchUp  (fingers, opts) { this.transport.touchUp  (fingers, opts); }

  // --- helpers for the interpreter ---

  /**
   * Width × height in the device's screen points — the unit of every
   * gesture's coordinates. The bezel's hole (`rect`) is in the art's
   * pixels, which DeviceKit draws at its own scale per bezel; it stands
   * in only for a device whose model names no screen size.
   */
  get size() {
    const { points, rect } = this.def;
    return points
      ? { width: points.width, height: points.height }
      : { width: rect.width, height: rect.height };
  }
}

export { Screen };

