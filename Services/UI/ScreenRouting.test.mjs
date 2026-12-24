import {readFileSync} from 'node:fs';
import vm from 'node:vm';
import assert from 'node:assert/strict';
import {test} from 'node:test';

const routing = vm.createContext({});
vm.runInContext(
  readFileSync(new URL('./ScreenRouting.js', import.meta.url), 'utf8').replace(/^\.pragma library\s*/, ''),
  routing
);

const screens = [
  {name: 'WL-1', x: 0, y: 0},
  {name: 'WL-2', x: 1920, y: 0}
];
const connected = routing.connectedNames(screens);
const primary = routing.primaryScreenName(screens);

test('primary prefers the origin output and falls back to the first screen', () => {
  assert.equal(primary, 'WL-1');
  assert.equal(routing.primaryScreenName([{name: 'A', x: 100, y: 0}, {name: 'B', x: 0, y: 0}]), 'B');
  assert.equal(routing.primaryScreenName([{name: 'A', x: 100, y: 0}, {name: 'B', x: 200, y: 0}]), 'A');
  assert.equal(routing.primaryScreenName([]), '');
});

test('multi-screen selection: empty means all, specific is respected, disconnected list falls back safely', () => {
  assert.equal(routing.visibleOnMonitors([], 'WL-1', connected), true);
  assert.equal(routing.visibleOnMonitors(['WL-2'], 'WL-1', connected), false);
  assert.equal(routing.visibleOnMonitors(['WL-2'], 'WL-2', connected), true);
  // All selected outputs are unplugged: show on every connected screen.
  assert.equal(routing.visibleOnMonitors(['WL-9'], 'WL-1', connected), true);
  assert.equal(routing.visibleOnMonitors(['WL-9'], 'WL-2', connected), true);
  // Mixed connected/unplugged selection still honours the connected ones.
  assert.equal(routing.visibleOnMonitors(['WL-1', 'WL-9'], 'WL-1', connected), true);
  assert.equal(routing.visibleOnMonitors(['WL-1', 'WL-9'], 'WL-2', connected), false);
  const mixed = routing.monitorSelection(['WL-1', 'WL-9'], connected);
  assert.deepEqual([...mixed.connected], ['WL-1']);
  assert.deepEqual([...mixed.disconnected], ['WL-9']);
  assert.equal(mixed.fallbackAll, false);
  assert.deepEqual([...mixed.effective], ['WL-1']);
  const off = routing.monitorSelection(['WL-9'], connected);
  assert.equal(off.fallbackAll, true);
  assert.deepEqual([...off.effective], ['WL-1', 'WL-2']);
});

test('pointer policy follows the requesting screen, then primary, never empty while screens exist', () => {
  assert.equal(routing.resolveSingle({policy: 'pointer'}, 'WL-2', connected, primary), 'WL-2');
  assert.equal(routing.resolveSingle({policy: 'pointer'}, 'ghost', connected, primary), 'WL-1');
  assert.equal(routing.resolveSingle({policy: 'pointer'}, '', connected, primary), 'WL-1');
  assert.equal(routing.resolveSingle({policy: 'pointer'}, 'WL-2', [], primary), '');
  assert.equal(routing.resolveSingle({}, 'WL-2', connected, primary), 'WL-2');
  assert.equal(routing.resolveSingle({policy: 'bogus'}, '', connected, primary), 'WL-1');
});

test('primary policy opens on the primary output and falls back when it is unplugged', () => {
  assert.equal(routing.resolveSingle({policy: 'primary'}, 'WL-2', connected, primary), 'WL-1');
  assert.equal(routing.resolveSingle({policy: 'primary'}, 'WL-2', ['WL-2'], 'WL-1'), 'WL-2');
  const missing = routing.resolveSingleDetailed({policy: 'primary'}, 'WL-2', ['WL-2'], 'WL-1');
  assert.equal(missing.screen, 'WL-2');
  assert.equal(missing.fallback, true);
});

test('output policy uses the chosen output and safely returns to the primary on disconnect', () => {
  assert.equal(routing.resolveSingle({policy: 'output', output: 'WL-2'}, 'WL-1', connected, primary), 'WL-2');
  const disconnected = routing.resolveSingleDetailed({policy: 'output', output: 'WL-9'}, 'WL-2', connected, primary);
  assert.equal(disconnected.screen, 'WL-1');
  assert.equal(disconnected.fallback, true);
  assert.equal(disconnected.missing, 'WL-9');
  // Primary itself gone: falls back to the requesting screen, then the first connected one.
  const noPrimary = routing.resolveSingleDetailed({policy: 'output', output: 'WL-9'}, 'WL-2', ['WL-2'], 'WL-1');
  assert.equal(noPrimary.screen, 'WL-2');
  assert.equal(noPrimary.fallback, true);
  // No connected screens at all: empty string, callers decide.
  assert.equal(routing.resolveSingle({policy: 'output', output: 'WL-2'}, '', [], ''), '');
});

test('single-entry panel names map to routing components and anchored popovers are not hijacked', () => {
  assert.equal(routing.componentKeyForPanel('launcherPanel'), 'launcher');
  assert.equal(routing.componentKeyForPanel('controlCenterPanel'), 'controlCenter');
  assert.equal(routing.componentKeyForPanel('settingsPanel'), 'settings');
  assert.equal(routing.componentKeyForPanel('sessionMenuPanel'), 'panels');
  assert.equal(routing.componentKeyForPanel('wallpaperPanel'), 'panels');
  assert.equal(routing.componentKeyForPanel('polkitPanel'), '');
  assert.equal(routing.componentKeyForPanel('trayDrawerPanel'), '');
  assert.equal(routing.componentKeyForPanel('staticDockPanel'), '');
});
