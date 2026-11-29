// CompanionScreens — the extra screens a simulator can show beside its
// own glass, as one value. Built from
// `/devices/<udid>/companion-screens.json`; the rail asks it what to
// draw rather than reaching into the payload and re-deriving the same
// three questions at every call site.
//
// Absence is the interesting case, not an error: a device usually has
// neither of these, and the rail's job then is to say how to get one.
// So every screen always gets an entry, and the entry carries its own
// status and its own instructions.
//
//   const screens = CompanionScreens.from(payload);
//   screens.entries()   // always one per kind, stable order
//   screens.openable()  // only the ones a click could show right now
//
// No DOM, no globals: plain payload in, plain values out.
// Each screen's fixed identity — everything that doesn't depend on
// what the host currently reports. `absent` is what the user reads
// when the screen isn't there, and it is the whole point of the
// entry existing in that case.
const KINDS = [
  {
    id: 'external',
    // "External display", not "CarPlay". The plane binds whatever the
    // External Displays menu attached — the CarPlay entry is only one
    // of several resolutions it offers, and on some runtimes it is the
    // one that doesn't work while the others do. Promising CarPlay and
    // showing an 800×480 TVOut under that name is a small lie the rail
    // has no reason to tell.
    label: 'External display',
    absentTitle: 'No external display to stream',
    // baguette attaches the car itself: it describes a CarPlay car to the
    // simulator, plugs it into the device's TVOut screen and restarts
    // CarPlay on it. Simulator.app's menu is only the older-Xcode fallback.
    instructions: [
      'Press Attach a CarPlay display. baguette plugs a CarPlay car into this simulator’s TVOut screen and restarts CarPlay on it — this takes a few seconds.',
      'The simulator has to be a booted iPhone; other devices have no TVOut screen to attach a car to.',
      'If the pane stays black, press Try again: it ends the CarPlay session and attaches the car afresh.',
      'On an Xcode older than 27, baguette uses Simulator.app’s I/O → External Displays → CarPlay instead, which needs Automation and Accessibility access for the terminal running baguette.',
    ],
  },
  {
    id: 'watch',
    label: 'Apple Watch',
    absentTitle: 'No paired watch',
    instructions: [
      'Create a watch simulator in Xcode → Windows → Devices and Simulators.',
      'Pair it to this phone: xcrun simctl pair <watch-udid> <this-udid>',
      'Come back here and reload — a paired watch shows up on its own.',
    ],
  },
];

/**
 * One companion screen, as the rail needs it.
 *
 * `status` is the only thing a caller has to branch on:
 *   'ready'      — attached and streamable; open it
 *   'needs-boot' — it exists but its device is not running
 *   'absent'     — not there; show `instructions`
 */
class CompanionScreen {
  constructor(kind, report) {
    this.id = kind.id;
    this.absentTitle = kind.absentTitle;
    this.instructions = kind.instructions;
    this._kind = kind;
    this._report = report && typeof report === 'object' ? report : {};
  }

  /** The watch is a device of its own, so it is named after itself. */
  get label() {
    return this._report.name || this._kind.label;
  }

  /**
   * The device this screen streams from. Only the watch has one — a
   * CarPlay display is a second plane of the phone we are already
   * looking at, reached with `?display=carplay` on the same udid.
   */
  get udid() {
    return this._report.udid || null;
  }

  get status() {
    if (!this._report.available) return 'absent';
    // A watch that says it is available without saying which device
    // it is cannot be streamed, so it is no better than absent — and
    // pairing instructions are the useful thing to show.
    if (this.id === 'watch') {
      if (!this._report.udid) return 'absent';
      return this._report.state === 'Booted' ? 'ready' : 'needs-boot';
    }
    return 'ready';
  }

  get canOpen() {
    return this.status === 'ready';
  }

  /**
   * One line under the label — what is going on with this screen.
   *
   * An attached external reports its size, because that is the only
   * thing distinguishing the display you asked for from the one the
   * menu actually gave you.
   */
  get detail() {
    switch (this.status) {
      case 'ready':
        if (this.id === 'watch') return 'Booted';
        return this.size ? this.size.width + ' × ' + this.size.height : 'Attached';
      case 'needs-boot': return 'Not booted';
      default:           return this.absentTitle;
    }
  }

  /**
   * Whether this slot would render and stream identically to another.
   *
   * Deliberately compares the streamed identity too, not just the
   * rendered one: a watch swapped for a different watch of the same
   * name and state is a different device to open a socket against.
   */
  sameAs(other) {
    if (!other) return false;
    const size = this.size;
    const otherSize = other.size;
    return this.id === other.id
      && this.status === other.status
      && this.label === other.label
      && this.udid === other.udid
      && Boolean(size) === Boolean(otherSize)
      && (!size || (size.width === otherSize.width && size.height === otherSize.height));
  }

  /** The bound display's pixel size, when the host reported one. */
  get size() {
    const { width, height } = this._report;
    if (!width || !height) return null;
    return { width, height };
  }
}

class CompanionScreens {
  /** @param {object|null} payload  `/devices/<udid>/companion-screens.json` */
  constructor(payload) {
    this.payload = payload && typeof payload === 'object' ? payload : {};
  }

  static from(payload) {
    return new CompanionScreens(payload);
  }

  /** One entry per kind, always, in a stable order. */
  entries() {
    return KINDS.map((kind) => new CompanionScreen(kind, this.payload[kind.id]));
  }

  /** Just the screens a click could show right now. */
  /**
   * Whether this says the same thing as another answer.
   *
   * The rail re-probes every time the page regains focus, because
   * a display can be attached outside the page entirely and there is
   * no event for it. That makes "did anything change?" a hot
   * path, and answering "no" has to be free: acting on an unchanged
   * answer would close and reopen every pane, tearing down live
   * streams each time you tab back to the browser.
   *
   * Compares what the rail actually renders and streams — the slot's
   * state, the display's size, the watch's identity — so a device
   * that came back at a different resolution counts as changed.
   */
  sameAs(other) {
    if (!other || typeof other.entries !== 'function') return false;
    const mine = this.entries();
    const theirs = other.entries();
    if (mine.length !== theirs.length) return false;
    return mine.every((entry, i) => entry.sameAs(theirs[i]));
  }

  openable() {
    return this.entries().filter((entry) => entry.canOpen);
  }
}

export { CompanionScreens, CompanionScreen };
