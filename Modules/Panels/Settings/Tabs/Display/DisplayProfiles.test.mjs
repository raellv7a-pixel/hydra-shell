import { readFileSync } from 'node:fs';
import vm from 'node:vm';
import assert from 'node:assert/strict';
import { test } from 'node:test';

const source = readFileSync(new URL('./DisplayProfiles.js', import.meta.url), 'utf8')
  .replace(/^\.pragma library\s*;?/m, '');
const context = vm.createContext({});
vm.runInContext(source, context);
const logic = context;
const plain = value => JSON.parse(JSON.stringify(value));

function output(overrides = {}) {
  return Object.assign({
    outputId: 'WL-1',
    name: 'WL-1',
    description: 'Headless output',
    serial: 'SERIAL-1',
    active: true,
    disabled: false,
    x: 0,
    y: 0,
    width: 1920,
    height: 1080,
    refresh: 60,
    scale: 1,
    transform: 'normal',
    isPrimary: true,
    mirror: '',
    availableModes: [
      { id: '1920x1080@60', width: 1920, height: 1080, refresh: 60, label: '1920×1080 @ 60 Hz' },
      { id: '1920x1080@50', width: 1920, height: 1080, refresh: 50, label: '1920×1080 @ 50 Hz' },
      { id: '1280x720@60', width: 1280, height: 720, refresh: 60, label: '1280×720 @ 60 Hz' }
    ]
  }, overrides);
}

test('layout profile captures every display and derives a valid primary', () => {
  const outputs = [
    output({ outputId: 'WL-1', name: 'WL-1', isPrimary: false, x: 1920 }),
    output({ outputId: 'WL-2', name: 'WL-2', isPrimary: true, x: 0 })
  ];
  const profile = logic.makeLayoutProfile('layout-1', '  Bancada  ', outputs, '', '2026-12-23');
  assert.equal(profile.id, 'layout-1');
  assert.equal(profile.name, 'Bancada');
  assert.equal(profile.primaryId, 'WL-2');
  assert.equal(profile.outputs.length, 2);
  assert.equal(profile.outputs[0].logicalWidth, 1920);
  assert.equal(logic.makeLayoutProfile('x', ' ', outputs, '', ''), null);
  assert.equal(logic.makeLayoutProfile('x', 'Empty', [], '', ''), null);
  assert.equal(logic.makeLayoutProfile('x', 'Off', [output({ active: false, disabled: true })], '', ''), null);
});

test('layout availability separates missing displays, unsupported modes and topology', () => {
  const display = output();
  const profile = logic.makeLayoutProfile('layout-1', 'Desk', [display], 'WL-1', 'now');
  assert.equal(logic.validateLayoutProfile(profile, [display]).available, true);

  const missing = logic.validateLayoutProfile(profile, [output({ outputId: 'WL-9', name: 'WL-9' })]);
  assert.equal(missing.available, false);
  assert.equal(missing.reasonKey, 'panels.display.profiles-reason-missing');
  assert.deepEqual(plain(missing.missing), ['WL-1']);
  assert.equal(missing.params.outputs, 'WL-1');

  const mode = logic.validateLayoutProfile(profile, [output({ availableModes: [
    { id: '1280x720@60', width: 1280, height: 720, refresh: 60 }
  ] })]);
  assert.equal(mode.available, false);
  assert.equal(mode.reasonKey, 'panels.display.profiles-reason-mode');
  assert.equal(mode.params.output, 'WL-1');

  const brokenMirror = JSON.parse(JSON.stringify(profile));
  brokenMirror.outputs[0].mirror = 'WL-404';
  const mirror = logic.validateLayoutProfile(brokenMirror, [display]);
  assert.equal(mirror.available, false);
  assert.equal(mirror.reasonKey, 'panels.display.profiles-reason-topology');

  const brokenPrimary = JSON.parse(JSON.stringify(profile));
  brokenPrimary.primaryId = 'WL-404';
  assert.equal(logic.validateLayoutProfile(brokenPrimary, [display]).reasonKey,
    'panels.display.profiles-reason-topology');
});

test('preparing a layout prepares the draft without mutating inputs and keeps modes', () => {
  const current = [
    output({ outputId: 'WL-1', name: 'WL-1', x: 0, width: 1280, height: 720, refresh: 60, scale: 1 }),
    output({ outputId: 'WL-2', name: 'WL-2', x: 1280, isPrimary: false, scale: 1 })
  ];
  const saved = [
    output({ outputId: 'WL-1', name: 'WL-1', x: 1920, width: 1920, height: 1080, refresh: 50, scale: 1.25, transform: 'flipped', isPrimary: false }),
    output({ outputId: 'WL-2', name: 'WL-2', x: 0, width: 1920, height: 1080, refresh: 60, scale: 1, isPrimary: true })
  ];
  const profile = logic.makeLayoutProfile('layout-1', 'Desk', saved, 'WL-2', 'now');
  const beforeCurrent = JSON.stringify(current);
  const beforeProfile = JSON.stringify(profile);
  const prepared = logic.prepareLayoutProfile(profile, current);
  assert.equal(prepared.ok, true);
  assert.equal(prepared.primaryId, 'WL-2');
  assert.equal(prepared.outputs.length, 2);
  const first = prepared.outputs.find(item => item.outputId === 'WL-1');
  assert.equal(first.x, 1920);
  assert.equal(first.refresh, 50);
  assert.equal(first.scale, 1.25);
  assert.equal(first.transform, 'flipped');
  assert.equal(first.logicalWidth, 1536);
  assert.equal(first.logicalHeight, 864);
  assert.equal(first.modeId, '1920x1080@50');
  assert.equal(first.availableModes.length, 3);
  assert.equal(JSON.stringify(current), beforeCurrent);
  assert.equal(JSON.stringify(profile), beforeProfile);
});

test('resolution presets require a connected display with a matching mode', () => {
  const display = output();
  const preset = logic.makeResolutionPreset('preset-1', '  Teste LAB ', display, 'now');
  assert.deepEqual(plain({
    id: preset.id,
    name: preset.name,
    width: preset.width,
    height: preset.height,
    refresh: preset.refresh,
    scale: preset.scale
  }), {
    id: 'preset-1', name: 'Teste LAB', width: 1920, height: 1080, refresh: 60, scale: 1
  });
  assert.equal(logic.makeResolutionPreset('x', 'Bad', output({ refresh: 0 }), 'now'), null);

  const available = logic.validateResolutionPreset(preset, display);
  assert.equal(available.available, true);
  assert.equal(available.mode.id, '1920x1080@60');
  assert.equal(logic.validateResolutionPreset(preset, null).reasonKey,
    'panels.display.presets-reason-no-output');

  const highRefresh = Object.assign({}, preset, { refresh: 120 });
  const unsupported = logic.validateResolutionPreset(highRefresh, display);
  assert.equal(unsupported.available, false);
  assert.equal(unsupported.reasonKey, 'panels.display.presets-reason-mode');

  const prepare = logic.prepareResolutionPreset(Object.assign({}, preset, { scale: 1.25 }), display);
  assert.equal(prepare.ok, true);
  assert.equal(prepare.changes.width, 1920);
  assert.equal(prepare.changes.height, 1080);
  assert.equal(prepare.changes.refresh, 60);
  assert.equal(prepare.changes.scale, 1.25);
  assert.equal(prepare.changes.logicalWidth, 1536);
  assert.equal(prepare.changes.logicalHeight, 864);
  assert.equal(prepare.changes.modeId, '1920x1080@60');
  assert.equal(prepare.changes.resolutionLabel, '1920×1080');
});

test('profile store round-trips, drops malformed entries and flags corrupt files', () => {
  const raw = JSON.stringify({
    version: 99,
    lastSelectedOutput: 'WL-2',
    layouts: [
      logic.makeLayoutProfile('layout-1', 'Desk', [output()], 'WL-1', 'now'),
      { id: 'bad', name: '', outputs: [] },
      { id: 'layout-1', name: 'Duplicate', outputs: [output({ outputId: 'WL-2', name: 'WL-2' })] }
    ],
    resolutions: [
      logic.makeResolutionPreset('preset-1', 'Teste', output(), 'now'),
      { id: 'bad', name: 'x', width: 0, height: 0, refresh: 0, scale: 1 }
    ]
  });
  const parsed = logic.parseStore(raw);
  assert.equal(parsed.error, false);
  assert.equal(parsed.lastSelectedOutput, 'WL-2');
  assert.equal(parsed.layouts.length, 1);
  assert.equal(parsed.layouts[0].id, 'layout-1');
  assert.equal(parsed.resolutions.length, 1);
  assert.equal(parsed.resolutions[0].id, 'preset-1');

  const serialized = logic.serializeStore(parsed);
  const roundTrip = logic.parseStore(serialized);
  assert.deepEqual(plain(roundTrip.layouts), plain(parsed.layouts));
  assert.deepEqual(plain(roundTrip.resolutions), plain(parsed.resolutions));
  assert.equal(roundTrip.lastSelectedOutput, 'WL-2');

  assert.equal(logic.parseStore('').error, false);
  assert.equal(logic.parseStore('{broken').error, true);
  assert.equal(logic.parseStore('[]').error, true);
  assert.deepEqual(plain(logic.parseStore('{broken').layouts), []);
});

test('layout illustrations fit the stage with padding and keep output proportions', () => {
  const outputs = [
    output({ outputId: 'WL-1', name: 'WL-1', x: 0, y: 0, width: 1920, height: 1080, scale: 1 }),
    output({ outputId: 'WL-2', name: 'WL-2', x: 1920, y: 0, width: 1920, height: 1080, scale: 2, isPrimary: false })
  ];
  const bounds = logic.layoutBounds(outputs);
  assert.equal(bounds.width, 1920 + 960);
  assert.equal(bounds.height, 1080);
  const stage = logic.scaledLayout(outputs, 300, 120, 12);
  assert.equal(stage.rects.length, 2);
  for (const rect of stage.rects) {
    assert.ok(rect.x >= 11.9);
    assert.ok(rect.y >= 11.9);
    assert.ok(rect.x + rect.width <= 288.1);
    assert.ok(rect.y + rect.height <= 108.1);
    assert.ok(rect.width > 0 && rect.height > 0);
  }
  assert.ok(Math.abs(stage.rects[0].width / stage.rects[0].height - 16 / 9) < 0.01);
  assert.ok(Math.abs(stage.rects[0].width / stage.rects[1].width - 2) < 0.01);
  assert.equal(logic.aspectLabel(1920, 1080), '16:9');
  assert.equal(logic.aspectLabel(0, 1080), '');
});

test('workspace policy distinguishes dynamic, global, count and named layouts', () => {
  assert.equal(logic.workspacePolicy(undefined).mode, 'dynamic');
  assert.equal(logic.workspacePolicy(undefined).axis, 'vertical');
  assert.equal(logic.workspacePolicy('dynamic', {axis: 'horizontal'}).axis, 'horizontal');
  assert.equal(logic.workspacePolicy('dynamic').mode, 'dynamic');
  assert.equal(logic.workspacePolicy('global').mode, 'global');
  const count = logic.workspacePolicy(6, { minimum: 2, axis: 'vertical', cyclic: true });
  assert.equal(count.mode, 'count');
  assert.equal(count.count, 6);
  assert.equal(count.minimum, 2);
  assert.equal(count.axis, 'vertical');
  assert.equal(count.cyclic, true);
  const names = logic.workspacePolicy(['web', 'chat'], { layoutMode: 'scrolling' });
  assert.deepEqual(plain(names.names), ['web', 'chat']);
  assert.equal(names.count, 2);
  assert.equal(names.layoutMode, 'scrolling');
});

test('pending detection and unique ids are stable and non-destructive', () => {
  const before = [output({ outputId: 'WL-1', name: 'WL-1' })];
  const after = [output({ outputId: 'WL-1', name: 'WL-1', x: 40 })];
  assert.equal(logic.hasPendingOutputChanges(before, before), false);
  assert.equal(logic.hasPendingOutputChanges(after, before), true);
  assert.equal(logic.hasPendingOutputChanges(before, after), true);
  assert.equal(logic.uniqueId('layout', [], 'WL'), 'layout-wl');
  assert.equal(logic.uniqueId('layout', [{ id: 'layout-wl' }], 'WL'), 'layout-wl-2');
  assert.equal(logic.uniqueId('layout', [{ id: 'layout-wl' }, { id: 'layout-wl-2' }], 'WL'), 'layout-wl-3');
  assert.equal(logic.findOutput(before, 'WL-1').outputId, 'WL-1');
  assert.equal(logic.findOutput(before, 'WL-2'), null);
});
