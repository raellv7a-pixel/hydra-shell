import {readFileSync} from 'node:fs';
import vm from 'node:vm';
import assert from 'node:assert/strict';
import {test} from 'node:test';

const effects = vm.createContext({});
vm.runInContext(readFileSync(new URL('./UmbrielFieldEffects.js', import.meta.url), 'utf8').replace(/^\.pragma library\s*/, ''), effects);

test('prototype names are free unless a real preset or pool uses them', () => {
  for (const name of ['toString', 'constructor', '__proto__', 'hasOwnProperty']) {
    assert.equal(effects.uniquePresetName(name, []), name);
    assert.equal(effects.uniquePresetName(name, [name]), `${name}-2`);
  }
});

test('table ownership yields a blocked import instead of seeking a writable sibling', () => {
  for (const root of ['effects', 'effects.preset']) {
    const store = {isOwned: path => path === root};
    const name = effects.uniquePresetName('night', ['night'], store);
    assert.equal(effects.pathIsLocked(store, `effects.preset.${name}`), true);
  }
});

test('owned leaves reserve only their preset, even in a crowded namespace', () => {
  const store = {
    owned: {'effects.preset.night.shader': 'external.toml'},
    ownedPaths: {'effects.preset.night-2': 'external.toml', effects: 'external.toml'},
    isOwned(path) { return Object.hasOwn(this.owned, path); }
  };
  const taken = Array.from({length: 1000}, (_, i) => `night-${i + 3}`);
  assert.equal(effects.uniquePresetName('night', taken, store), 'night-1003');
  assert.equal(effects.uniquePresetName('dawn', taken, store), 'dawn');
});
