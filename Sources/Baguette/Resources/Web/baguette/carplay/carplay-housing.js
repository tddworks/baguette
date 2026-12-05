// CarPlayHousing — what the CarPlay pane shows the car's screen in besides
// its flat head unit: a 3D model that shows CarPlay (HomeView), rendered by
// the server with the car attached at that model's screen. The server says
// which housings a car takes (`carplay-receiver` → `housings`); the page only
// remembers the pick per device and opens the matching socket.

const STORAGE_PREFIX = 'baguette.carplay.housing.';
// Degrees a drag turns the housing per pixel, and how far it may tip — the
// iPhone's own 3D view's (device-3d.js), so both turn the same under a hand.
const DEGREES_PER_PIXEL = 0.35;
const TIP_LIMIT = 80;

export const CarPlayHousing = {
  /** The housing picked for this device, if one is stored. */
  stored(udid, storage = globalThis.localStorage) {
    try { return (storage && storage.getItem(STORAGE_PREFIX + udid)) || null; } catch (_) { return null; }
  },

  /** Remember a pick; `null` goes back to the head unit. */
  remember(udid, housing, storage = globalThis.localStorage) {
    try {
      if (!storage) return;
      if (housing) storage.setItem(STORAGE_PREFIX + udid, housing);
      else storage.removeItem(STORAGE_PREFIX + udid);
    } catch (_) { /* private mode: the pick lasts this page only */ }
  },

  /** The stored pick when the car still offers it, else null (the head unit). */
  pick(offered, stored) {
    if (!stored || !Array.isArray(offered)) return null;
    return offered.some((housing) => housing.id === stored) ? stored : null;
  },

  /** How close the camera stands, so the housing fills its pane. */
  zoom: 1.3,

  /** The camera message for a housing seen from `rotation`. */
  camera(rotation) {
    return { type: 'set_3d_camera', rotation, zoom: this.zoom };
  },

  /**
   * The housing turned by dragging its body `dx`/`dy` pixels from
   * `start`: sideways turns it, up and down tips it, never past its top
   * or bottom.
   */
  turned(start, { dx, dy }) {
    const tip = Math.max(-TIP_LIMIT, Math.min(TIP_LIMIT, start.x + dy * DEGREES_PER_PIXEL));
    return { x: Math.round(tip * 100) / 100, y: Math.round((start.y + dx * DEGREES_PER_PIXEL) * 100) / 100, z: start.z };
  },

  /**
   * The device's live 3D socket showing CarPlay inside `housing`, seen from
   * the front: the server attaches the car with the housing's screen and
   * pushes `screen_quad` so taps can be mapped onto it.
   */
  streamURL({ origin, base, udid, format, housing, background }) {
    const page = new URL(origin);
    const proto = page.protocol === 'https:' ? 'wss:' : 'ws:';
    const query = new URLSearchParams({
      model: housing, rotation: '0,0,0', width: '960', height: '960',
    });
    // Rendered on the page's own colour, so the pane draws no box around it.
    if (background) query.set('background', background);
    return `${proto}//${page.host}/${base}/${encodeURIComponent(udid)}/stream.3d.${format}?${query}`;
  },
};
