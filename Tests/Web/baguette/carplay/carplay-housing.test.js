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
