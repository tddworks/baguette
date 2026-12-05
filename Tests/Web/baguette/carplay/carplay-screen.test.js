import test from 'node:test';
import assert from 'node:assert/strict';
import { CarPlayScreen } from '../../../../Sources/Baguette/Resources/Web/baguette/carplay/carplay-screen.js';

test('should stream CarPlay in a model that shows it over the device 3D socket', () => {
  const url = new URL(CarPlayScreen.streamURL({
    origin: 'http://127.0.0.1:8421', base: 'devices', udid: 'phone 1', format: 'avcc', model: 'homeview',
  }));
  assert.equal(url.protocol, 'ws:');
  assert.equal(url.pathname, '/devices/phone%201/stream.3d.avcc');
  assert.equal(url.searchParams.get('model'), 'homeview');
  assert.equal(url.searchParams.get('rotation'), '0,0,0');
});

test('should stream it securely when the page is served securely', () => {
  const url = CarPlayScreen.streamURL({
    origin: 'https://host', base: 'devices', udid: 'p', format: 'mjpeg', model: 'homeview',
  });
  assert.ok(url.startsWith('wss://host/devices/p/stream.3d.mjpeg?'));
});

test('should render it on the page background so the pane shows no box around it', () => {
  const url = new URL(CarPlayScreen.streamURL({
    origin: 'http://h', base: 'devices', udid: 'p', format: 'avcc', model: 'homeview', background: '#f2f3f7',
  }));
  assert.equal(url.searchParams.get('background'), '#f2f3f7');
});

test('should frame it close enough to fill the pane', () => {
  assert.deepEqual(CarPlayScreen.camera({ x: 0, y: 0, z: 0 }), {
    type: 'set_3d_camera', rotation: { x: 0, y: 0, z: 0 }, zoom: CarPlayScreen.zoom,
  });
  assert.ok(CarPlayScreen.zoom > 1);
});

test('should turn it the way the iPhone turns when its body is dragged', () => {
  const start = { x: 0, y: 10, z: 0 };
  assert.deepEqual(CarPlayScreen.turned(start, { dx: 100, dy: -20 }), { x: -7, y: 45, z: 0 });
});

test('should keep it from tipping past its top or bottom when dragged', () => {
  assert.equal(CarPlayScreen.turned({ x: 0, y: 0, z: 0 }, { dx: 0, dy: 1000 }).x, 80);
  assert.equal(CarPlayScreen.turned({ x: 0, y: 0, z: 0 }, { dx: 0, dy: -1000 }).x, -80);
});
