// Phone — an iPhone or iPad on the cable: framed in the chrome its user
// picks, described by its own listing, badged with what it can do.
import { deviceOf, describeListed } from '../../device/device.js';
import { pickedChrome } from '../../device/picked-chrome.js';
import { chromePicker } from '../../device/chrome-picker.js';
import { companionScreens } from '../../companions/companions.js';

export function phone(listing, { id, devices, storage, address, reload }) {
  return deviceOf(listing, {
    id,
    family: 'phone',
    frame: { definition: pickedChrome(id, { devices, storage, address }), chromePicker: chromePicker(id, { devices, storage, reload }) },
    badge: true,
    /** Its CarPlay, on Apple's CarPlay Simulator; it pairs no watch here. */
    companions: { mount: (page) => companionScreens(page, { car: 'carplay-simulator', watch: false }) },
    describe: () => describeListed(id, listing, devices),
  });
}
