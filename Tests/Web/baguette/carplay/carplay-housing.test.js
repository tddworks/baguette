import test from 'node:test';
import assert from 'node:assert/strict';
import { CarPlayHousing } from '../../../../Sources/Baguette/Resources/Web/baguette/carplay/carplay-housing.js';

const offered = [{ id: 'homeview', displayName: 'HomeView' }];

test('should show CarPlay in the housing picked when the car still offers it', () => {
  assert.equal(CarPlayHousing.pick(offered, 'homeview'), 'homeview');
});

test('should show CarPlay in its head unit when the housing picked is no longer offered', () => {
  assert.equal(CarPlayHousing.pick(offered, 'gone'), null);
  assert.equal(CarPlayHousing.pick([], 'homeview'), null);
  assert.equal(CarPlayHousing.pick(offered, null), null);
});

test('should stream CarPlay inside a housing over the device 3D socket with that model', () => {
  const url = new URL(CarPlayHousing.streamURL({
    origin: 'http://127.0.0.1:8421', base: 'devices', udid: 'phone 1', format: 'avcc', housing: 'homeview',
  }));
  assert.equal(url.protocol, 'ws:');
  assert.equal(url.pathname, '/devices/phone%201/stream.3d.avcc');
  assert.equal(url.searchParams.get('model'), 'homeview');
  assert.equal(url.searchParams.get('rotation'), '0,0,0');
});

test('should stream a housing securely when the page is served securely', () => {
  const url = CarPlayHousing.streamURL({
    origin: 'https://host', base: 'devices', udid: 'p', format: 'mjpeg', housing: 'homeview',
  });
  assert.ok(url.startsWith('wss://host/devices/p/stream.3d.mjpeg?'));
});

test('should render a housing on the page background so the pane shows no box around it', () => {
  const url = new URL(CarPlayHousing.streamURL({
    origin: 'http://h', base: 'devices', udid: 'p', format: 'avcc', housing: 'homeview', background: '#f2f3f7',
  }));
  assert.equal(url.searchParams.get('background'), '#f2f3f7');
});

test('should frame a housing close enough to fill the pane', () => {
  assert.deepEqual(CarPlayHousing.camera({ x: 0, y: 0, z: 0 }), {
    type: 'set_3d_camera', rotation: { x: 0, y: 0, z: 0 }, zoom: CarPlayHousing.zoom,
  });
  assert.ok(CarPlayHousing.zoom > 1);
});

test('should turn a housing the way the iPhone turns when its body is dragged', () => {
  const start = { x: 0, y: 10, z: 0 };
  assert.deepEqual(CarPlayHousing.turned(start, { dx: 100, dy: -20 }), { x: -7, y: 45, z: 0 });
});

test('should keep a dragged housing from tipping past its top or bottom', () => {
  assert.equal(CarPlayHousing.turned({ x: 0, y: 0, z: 0 }, { dx: 0, dy: 1000 }).x, 80);
  assert.equal(CarPlayHousing.turned({ x: 0, y: 0, z: 0 }, { dx: 0, dy: -1000 }).x, -80);
});
