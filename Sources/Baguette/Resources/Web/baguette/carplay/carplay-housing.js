// CarPlayHousing — what the CarPlay pane shows the car's screen in besides
// its flat head unit: a 3D model that shows CarPlay (HomeView), rendered by
// the server with the car attached at that model's screen. The server says
// which housings a car takes (`carplay-receiver` → `housings`); the page only
// remembers the pick per device and opens the matching socket.

const STORAGE_PREFIX = 'baguette.carplay.housing.';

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

  /**
   * The device's live 3D socket showing CarPlay inside `housing`, seen from
   * the front: the server attaches the car with the housing's screen and
   * pushes `screen_quad` so taps can be mapped onto it.
   */
  streamURL({ origin, base, udid, format, housing }) {
    const page = new URL(origin);
    const proto = page.protocol === 'https:' ? 'wss:' : 'ws:';
    const query = new URLSearchParams({
      model: housing, rotation: '0,0,0', width: '960', height: '960',
    });
    return `${proto}//${page.host}/${base}/${encodeURIComponent(udid)}/stream.3d.${format}?${query}`;
  },
};
