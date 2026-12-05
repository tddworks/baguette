// CarPlayScreen — CarPlay shown in a model that shows it (HomeView): the
// device's live 3D socket on that model, its camera, and turning it by its
// body. Which screen the car has is the car's (`carplay-receiver` → `screen`);
// this only shows it.

// Degrees a drag turns the model per pixel, and how far it may tip — the
// iPhone's own 3D view's (device-3d.js), so both turn the same under a hand.
const DEGREES_PER_PIXEL = 0.35;
const TIP_LIMIT = 80;

export const CarPlayScreen = {
  /** How close the camera stands, so the model fills its pane. */
  zoom: 1.3,

  /** The camera message for the model seen from `rotation`. */
  camera(rotation) {
    return { type: 'set_3d_camera', rotation, zoom: this.zoom };
  },

  /**
   * The model turned by dragging its body `dx`/`dy` pixels from `start`:
   * sideways turns it, up and down tips it, never past its top or bottom.
   */
  turned(start, { dx, dy }) {
    const tip = Math.max(-TIP_LIMIT, Math.min(TIP_LIMIT, start.x + dy * DEGREES_PER_PIXEL));
    return { x: Math.round(tip * 100) / 100, y: Math.round((start.y + dx * DEGREES_PER_PIXEL) * 100) / 100, z: start.z };
  },

  /**
   * The device's live 3D socket showing CarPlay in `model`, from the front;
   * the server shows the car as it is and pushes `screen_quad` for taps.
   * Rendered on the page's own colour, so the pane draws no box around it.
   */
  streamURL({ origin, base, udid, format, model, background }) {
    const page = new URL(origin);
    const proto = page.protocol === 'https:' ? 'wss:' : 'ws:';
    const query = new URLSearchParams({ model, rotation: '0,0,0', width: '960', height: '960' });
    if (background) query.set('background', background);
    return `${proto}//${page.host}/${base}/${encodeURIComponent(udid)}/stream.3d.${format}?${query}`;
  },
};
