// A headset's camera modes on the toolbar, as Device Hub lays them out: one
// segmented group — Interact, Free look, Pan, Orbit, Dolly — with exactly one
// selected. Interact hands drags to the pointer gestures; any other mode
// makes a drag move the camera (Screen.lookWith). What it needs of the page:
// { screen(): the live Screen or null, buttons(): the mode buttons }.

export function viewpointModes({ screen, buttons }) {
  return {
    /** Select `arg` (`interact` or a camera mode) and drag in it. */
    pick(arg) {
      const live = screen();
      if (live) live.lookWith(arg === 'interact' ? null : arg);
      for (const button of buttons()) {
        button.setAttribute('aria-pressed', String(button.dataset.arg === arg));
      }
    },
  };
}
