import {readFileSync} from 'node:fs';
import vm from 'node:vm';
import assert from 'node:assert/strict';
import {test} from 'node:test';

const gradient = vm.createContext({});
vm.runInContext(
  readFileSync(new URL('./UmbrielBorderGradient.js', import.meta.url), 'utf8').replace(/^\.pragma library\s*/, ''),
  gradient
);

test('a palette reset previews the retained theme role without a render cache', () => {
  const appearance = vm.createContext({});
  vm.runInContext(
    readFileSync(new URL('./UmbrielAppearance.js', import.meta.url), 'utf8').replace(/^\.pragma library\s*/, ''),
    appearance
  );
  const theme = appearance.parseTemplateColors(
    '[colors]\n# Hydra inherited: accent_primary = "#ABCDEF"\n# warning = "#123456"\n');
  assert.equal(theme.palette.warning, undefined);
  assert.equal(appearance.resolvePaletteColors({}, theme.palette, {}).accent_primary, '#abcdefff');
  const draft = {colors: {accent_primary: '#11223399'}};
  assert.equal(appearance.resolvePaletteColors(draft, theme.palette, {}).accent_primary, '#11223399');
});

function draftWithPresetNames(names) {
  const preset = {};
  for (const name of names)
    preset[name] = {kind: 'border', palette: true};
  return {effects: {preset}};
}

test('recognizes externally included bundled gradients with resolved shader paths', () => {
  const shellDir = '/opt/hydra-shell';
  const external = '/home/user/Assets/Umbriel/Effects/border/hydra-gradient-perimeter/shader.glsl';
  assert.equal(gradient.shaderInfo(external, shellDir).direction, 'perimeter');
  assert.equal(
    gradient.shaderInfo(gradient.shaderPath(shellDir, 'diagonal'), shellDir).direction,
    'diagonal');
  assert.equal(gradient.shaderInfo('shader.glsl', shellDir), null);

  const preset = {
    kind: 'border',
    palette: true,
    shader: external,
    padding: 31,
    speed: 2.5,
    animated: false,
    light: {spread: 70, intensity: 2.0, threshold: 0.2}
  };
  const info = gradient.gradientPreset(
    {}, [{name: ' bundled-gradient ', preset}], shellDir, 'bundled-gradient');
  assert.equal(info.source, 'external');
  assert.equal(info.name, 'bundled-gradient');
  assert.equal(info.direction, 'perimeter');
  assert.equal(info.preset.padding, 31);
  assert.equal(info.preset.speed, 2.5);
  assert.equal(info.preset.animated, false);
  assert.deepEqual(info.preset.light, preset.light);
});

test('active includes outrank inactive gradients unless shadowed by a draft', () => {
  const shell = '/opt/hydra';
  const external = [{name: 'active', preset: gradient.defaultPreset(shell, 'vertical')}];
  const draft = {effects: {preset: {' hydra-gradient ': gradient.defaultPreset(shell, 'horizontal')},
                          pool: {' hydra-gradient-2 ': {}}}};
  assert.equal(gradient.gradientPreset(draft, external, shell, 'active').source, 'external');
  draft.effects.preset[' active '] = {kind: 'window'};
  const info = gradient.gradientPreset(draft, external, shell, 'active');
  assert.equal(info.name, 'hydra-gradient');
  assert.equal(info.rawName, ' hydra-gradient ');
  assert.equal(info.direction, 'horizontal');
  assert.equal(gradient.freePresetName(draft, external), 'hydra-gradient-3');
});

test('free preset names avoid suffix exhaustion and custom-name collisions', () => {
  const names = ['hydra-gradient', 'hydra-gradient-custom'];
  for (let index = 2; index <= 99; ++index)
    names.push('hydra-gradient-' + index);
  assert.equal(gradient.freePresetName(draftWithPresetNames(names), []), 'hydra-gradient-100');

  const through100 = names.concat(['hydra-gradient-100']);
  assert.equal(gradient.freePresetName(draftWithPresetNames(through100), []), 'hydra-gradient-101');

  const external = [{name: ' hydra-gradient-101 ', preset: {kind: 'window'}}];
  assert.equal(
    gradient.freePresetName(draftWithPresetNames(through100), external),
    'hydra-gradient-102');
});

test('discovered non-gradient preset names reserve the base name too', () => {
  assert.equal(
    gradient.freePresetName({}, [{name: 'hydra-gradient', preset: {kind: 'window'}}]),
    'hydra-gradient-2');
});
