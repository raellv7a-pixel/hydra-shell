import { readFileSync } from 'node:fs';
import vm from 'node:vm';
import assert from 'node:assert/strict';
import { test } from 'node:test';

function load(file) {
  const context = vm.createContext({});
  vm.runInContext(readFileSync(new URL(file, import.meta.url), 'utf8').replace(/^\.pragma library\s*/, ''), context);
  return context;
}

const studio = load('./Studio.js');
const guides = load('./UmbrielLiveGuides.js');

test('an environment or effect name is data, never a prototype lookup', () => {
  const original = JSON.parse('{"environment":{"__proto__":"kept","A.B":"literal"}}');
  const draft = studio.updated(original, 'effects.preset.__proto__.speed', 3);
  assert.equal(studio.get(draft, 'environment.__proto__'), 'kept');
  assert.equal(draft.environment['A.B'], 'literal');
  assert.equal(studio.get(draft, 'effects.preset.__proto__.speed'), 3);
  assert.equal(studio.has(draft, 'effects.preset.constructor'), false);
  assert.equal(vm.runInContext('({}).speed', studio), undefined);
  const reverted = studio.updated(draft, 'effects.preset.__proto__', undefined);
  assert.equal(studio.canonical(reverted), studio.canonical(original));
});

test('workspace preview separates creation from assignment and uses the right output', () => {
  const plan = guides.workspacePlan({layout: {mode: 'master'}, workspace: [
    {name: 'work', home_output: 'DP.1', layout: {mode: 'dwindle'}},
    {index: 2, output: 'DP.2', layout: {mode: 'unknown'}}
  ]});
  assert.deepEqual(Array.from(plan.entries, row => [row.kind, row.output, row.effectiveMode]), [
    ['create', 'DP.1', 'dwindle'], ['assign', 'DP.2', 'master']
  ]);
});

test('overview keys reject ambiguous and nonprintable mappings', () => {
  assert.equal(guides.validateShortcutKeys('aA').error, 'duplicate');
  assert.equal(guides.validateShortcutKeys('a ').error, 'printable');
  assert.equal(guides.validateShortcutKeys('a').error, 'short');
  assert.equal(guides.keyForWorkspace('az', 2), 'z');
  assert.equal(guides.keyForWorkspace('az', 3), '');
});
