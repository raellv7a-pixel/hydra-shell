import {readFileSync} from 'node:fs';
import vm from 'node:vm';
import assert from 'node:assert/strict';
import {test} from 'node:test';

const logic = vm.createContext({});
vm.runInContext(
  readFileSync(new URL('./UmbrielConfigListLogic.js', import.meta.url), 'utf8')
    .replace(/^\.pragma library\s*/, ''),
  logic
);

test('order-only edits are detected while additions preserve existing order', () => {
  assert.equal(logic.orderChanged(['a', 'b'], ['b', 'a']), true);
  assert.equal(logic.orderChanged(['a', 'b'], ['a', 'b', 'c']), false);
  assert.equal(logic.orderChanged(['a', 'b', 'c'], ['b', 'a', 'c']), true);
  assert.equal(logic.orderChanged(['a', 'b'], ['b', 'c', 'a']), true);
  assert.equal(logic.orderChanged(['a', 'b'], ['a', 'b']), false);
  assert.equal(logic.orderChanged([], []), false);
});

test('order preview is bounded and shortens long entries', () => {
  assert.equal(logic.formatOrder(['a', 'b'], 6, 48), 'a → b');
  const long = ['one', 'two', 'three', 'four', 'five', 'six', 'seven'];
  const preview = logic.formatOrder(long, 6, 48);
  assert.ok(preview.startsWith('one → two → three'));
  assert.ok(preview.endsWith('five → six → seven'));
  assert.ok(preview.includes('…'));
  const shortened = logic.shorten('x'.repeat(120), 40);
  assert.equal(shortened.length, 40);
  assert.ok(shortened.endsWith('…'));
});

test('managed path detection mirrors lexical Python resolution', () => {
  const directory = '/home/u/.config/umbriel';
  const env = {'HOME': '/home/u', 'XDG_CONFIG_HOME': '/home/u/.config'};
  const lookup = name => env[name];
  assert.equal(logic.looksManaged('hydra/studio.toml', directory, lookup), true);
  assert.equal(logic.looksManaged('./hydra/studio.toml', directory, lookup), true);
  assert.equal(logic.looksManaged('./hydra', directory, lookup), true);
  assert.equal(logic.looksManaged('hydra/', directory, lookup), true);
  assert.equal(logic.looksManaged('hydra//nested/../studio.toml', directory, lookup), true);
  assert.equal(logic.looksManaged('hydra/../personal.toml', directory, lookup), false);
  assert.equal(logic.looksManaged('./hydra/../personal.toml', directory, lookup), false);
  assert.equal(logic.looksManaged('~/.config/umbriel/hydra/a.toml', directory, lookup), true);
  assert.equal(logic.looksManaged('$XDG_CONFIG_HOME/umbriel/hydra/a.toml', directory, lookup), true);
  assert.equal(logic.looksManaged('${XDG_CONFIG_HOME}/umbriel/hydra/a.toml', directory, lookup), true);
  assert.equal(logic.looksManaged('/home/u/.config/umbriel/hydra/a.toml', directory, lookup), true);
  assert.equal(logic.looksManaged('/home/u/.config/umbriel/hydra-copy/a.toml', directory, lookup), false);
  assert.equal(logic.looksManaged('/etc/foo.toml', directory, lookup), false);
  assert.equal(logic.looksManaged('$MISSING/hydra/x', directory, lookup), false);
  assert.equal(logic.looksManaged('hydra\\studio.toml', directory, lookup), false);
  assert.equal(logic.looksManaged('hydra/studio.toml', '', lookup), false);
});
