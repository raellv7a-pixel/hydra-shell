import {readFileSync} from 'node:fs';
import assert from 'node:assert/strict';
import {test} from 'node:test';

const source = readFileSync(new URL('./UmbrielPadLogic.js', import.meta.url), 'utf8').replace(/^\.pragma library\s*/, '');
const logic = new Function(source + `
return {
  createPad, updatePadField, updateLayoutField, validatePadName,
  addAppRule, removeAppRule, appList, externalRulesForPad, dedicatedAppId,
  escapeRegex, decodeExactAnchored, appPadAssignments,
  normalizeChord, canonicalChord, chordUsesPrimaryModifier, setPadShortcut, clearPadShortcut,
  targetForAction, formatPadAction, managedForCommand, bindingsForPadAction,
  renamePad, deletePad, analyzePads, padValidation, padLayoutSummary,
  padHasRuleReference, padHasAnyBindingReference,
  isReservedScratchpadName, padNameConflict, padsConflict, ownedChordConflict,
  keybindsConflict, dedicatedBindingsForPad,
  spawnCommandForDesktop, desktopIdFromSpawn, prettifyAppId, isSafeDesktopId
};`)();

function musicDraft() {
  let created = logic.createPad({}, 'Música');
  assert.deepEqual(created.ok, true);
  let draft = { scratchpad: created.pads };
  const one = logic.addAppRule(draft.window_rule || [], 'Música', 'spotify');
  assert.equal(one.status, 'added');
  const two = logic.addAppRule(one.rules, 'Música', 'org.gnome.Elisa');
  assert.equal(two.status, 'added');
  return {
    scratchpad: draft.scratchpad,
    window_rule: two.rules,
    keybinds: {
      'Mod+Space': { action: 'scratchpad-toggle Música' },
      'Mod+Shift+M': 'spawn kitty'
    }
  };
}

test('music pad with two applications creates dedicated anchored rules and removes one only', () => {
  let draft = { scratchpad: [], window_rule: [
    { match: { app_id: '^other$' }, default_scratchpad: 'Jogos', floating: true }
  ] };
  const created = logic.createPad(draft, '  Música  ');
  assert.equal(created.ok, true);
  assert.deepEqual(created.pads, [{ name: 'Música' }]);
  let rules = draft.window_rule;
  const addedOne = logic.addAppRule(rules, 'Música', 'spotify');
  assert.equal(addedOne.status, 'added');
  assert.equal(addedOne.rules.length, 2);
  assert.deepEqual(addedOne.rules[1], { match: { app_id: '^spotify$' }, default_scratchpad: 'Música' });
  assert.equal(addedOne.rules[0], rules[0], 'other rules are preserved by reference');
  const addedTwo = logic.addAppRule(addedOne.rules, 'Música', 'org.gnome.Elisa');
  assert.equal(addedTwo.status, 'added');
  assert.deepEqual(logic.appList(addedTwo.rules, 'Música').map(app => app.appId), ['spotify', 'org.gnome.Elisa']);
  assert.deepEqual(addedTwo.rules[2], {
    match: { app_id: '^org\\.gnome\\.Elisa$' },
    default_scratchpad: 'Música'
  });
  assert.equal(logic.addAppRule(addedTwo.rules, 'Música', 'spotify').status, 'exists');
  const conflict = logic.addAppRule(addedTwo.rules, 'Jogos', 'spotify');
  assert.equal(conflict.status, 'conflict');
  assert.equal(conflict.conflictPad, 'Música');
  assert.deepEqual(conflict.rules, addedTwo.rules, 'conflict does not mutate rules');

  const removed = logic.removeAppRule(addedTwo.rules, 'Música', 'spotify');
  assert.equal(removed.removed, 1);
  assert.deepEqual(removed.rules.map(rule => rule.default_scratchpad), ['Jogos', 'Música']);
  assert.deepEqual(logic.appList(removed.rules, 'Música').map(app => app.appId), ['org.gnome.Elisa']);
  assert.equal(removed.rules[0], rules[0], 'unrelated rules untouched');
});

test('regex escaping anchors application ids and rejects complex patterns as managed', () => {
  assert.equal(logic.escapeRegex('org.example.app+beta(v2)'), 'org\\.example\\.app\\+beta\\(v2\\)');
  assert.equal(logic.decodeExactAnchored('^org\\.example\\.app\\+beta\\(v2\\)$'), 'org.example.app+beta(v2)');
  assert.equal(logic.decodeExactAnchored('^firefox.*$'), '');
  assert.equal(logic.dedicatedAppId({ match: { app_id: '^firefox.*$' }, default_scratchpad: 'Web' }, 'Web'), '');
  const complex = { match: { app_id: '^firefox.*$' }, default_scratchpad: 'Web' };
  assert.deepEqual(logic.externalRulesForPad([complex], 'Web'), [{ index: 0, pattern: '^firefox.*$' }]);
  assert.equal(logic.appList([complex], 'Web').length, 0);
  assert.equal(logic.removeAppRule([complex], 'Web', 'firefox').removed, 0);
});

test('pad field and layout edits are immutable and sparse', () => {
  const pads = [{ name: 'Música', layout: { mode: 'dwindle', dwindle: { preserve_split: true } } }];
  const toggled = logic.updatePadField(pads, 0, 'modal', false);
  assert.equal(toggled[0].modal, false);
  assert.equal(pads[0].modal, undefined);
  const cleared = logic.updatePadField(toggled, 0, 'modal', undefined);
  assert.equal(Object.prototype.hasOwnProperty.call(cleared[0], 'modal'), false);
  const layout = logic.updateLayoutField(pads, 0, 'master.position', 'right');
  assert.equal(layout[0].layout.master.position, 'right');
  assert.equal(pads[0].layout.master, undefined);
  const removed = logic.updateLayoutField(layout, 0, 'dwindle.preserve_split', undefined);
  assert.equal(Object.prototype.hasOwnProperty.call(removed[0].layout, 'dwindle'), false);
  const mode = logic.updateLayoutField(removed, 0, 'mode', 'master');
  assert.equal(mode[0].layout.mode, 'master');
  const empty = logic.updateLayoutField(mode, 0, 'mode', undefined);
  const emptyMaster = logic.updateLayoutField(empty, 0, 'master.position', undefined);
  assert.equal(Object.prototype.hasOwnProperty.call(emptyMaster[0], 'layout'), false);
});

test('names validate uniqueness, reservation and control characters', () => {
  const pads = [{ name: 'Música' }];
  assert.deepEqual(logic.validatePadName('', pads, -1), { ok: false, error: 'empty' });
  assert.equal(logic.validatePadName('default', pads, -1).error, 'reserved');
  assert.equal(logic.validatePadName('Música', pads, -1).error, 'duplicate');
  assert.equal(logic.validatePadName('Música', pads, 0).ok, true);
  assert.equal(logic.validatePadName('a\nb', pads, -1).error, 'control');
  assert.equal(logic.createPad({ scratchpad: pads }, 'Música').ok, false);
});

test('rename keeps dedicated rules and shortcuts in sync, quoting spaces, and reports ambiguous links', () => {
  const draft = musicDraft();
  draft.window_rule.push({ match: { app_id: '^spotify$', title: '^Spotify$' }, default_scratchpad: 'Música' });
  draft.keybinds['Mod+Alt+M'] = 'scratchpad-toggle Música';
  draft.keybinds['Ctrl+Shift+M'] = { action: 'scratchpad-toggle Música', repeat: false };
  const originalRules = draft.window_rule.slice();
  const originalKeybinds = draft.keybinds['Mod+Space'];

  const result = logic.renamePad(draft, 0, 'Mídia');
  assert.equal(result.ok, true);
  assert.equal(result.changed, true);
  assert.equal(result.name, 'Mídia');
  assert.equal(result.pads[0].name, 'Mídia');
  assert.equal(result.updatedRules, 2);
  assert.equal(result.updatedKeybinds, 1);
  assert.equal(result.rules[0].default_scratchpad, 'Mídia');
  assert.equal(result.rules[1].default_scratchpad, 'Mídia');
  assert.equal(result.rules[2].default_scratchpad, 'Música');
  assert.equal(result.rules[2], originalRules[2], 'non-dedicated rule is left untouched');
  assert.equal(result.ambiguousRules.length, 1);
  assert.equal(result.keybinds['Mod+Space'].action, 'scratchpad-toggle Mídia');
  assert.deepEqual(result.ambiguousKeybinds.map(item => item.chord).sort(), ['Ctrl+Shift+M', 'Mod+Alt+M']);
  assert.equal(result.keybinds['Mod+Alt+M'], 'scratchpad-toggle Música');
  assert.equal(result.keybinds['Ctrl+Shift+M'].action, 'scratchpad-toggle Música');
  assert.equal(result.keybinds['Mod+Shift+M'], 'spawn kitty');
  assert.equal(draft.keybinds['Mod+Space'], originalKeybinds);
  assert.equal(draft.window_rule[0].default_scratchpad, 'Música', 'input draft is not mutated');

  const renameAgain = logic.renamePad(result.rules.length ? { ...draft, window_rule: result.rules, keybinds: result.keybinds, scratchpad: result.pads } : draft, 0, 'default');
  assert.equal(renameAgain.ok, false);
  assert.equal(renameAgain.error, 'reserved');
});

test('rename and delete leave refs intact when a pad name is duplicated', () => {
  const draft = {
    scratchpad: [{ name: 'Música' }, { name: 'Música' }],
    window_rule: [{ match: { app_id: '^spotify$' }, default_scratchpad: 'Música' }],
    keybinds: { 'Mod+M': { action: 'scratchpad-toggle Música' } }
  };
  const diagnostic = logic.analyzePads(draft);
  assert.equal(diagnostic.every(item => item.duplicateName), true);
  const renamed = logic.renamePad(draft, 1, 'Mídia');
  assert.equal(renamed.ok, true);
  assert.equal(renamed.updatedRules, 0);
  assert.equal(renamed.ambiguousRules.length, 1);
  assert.equal(renamed.ambiguousKeybinds.length, 1);
  assert.equal(renamed.rules[0].default_scratchpad, 'Música');
  assert.equal(renamed.keybinds['Mod+M'].action, 'scratchpad-toggle Música');
  const deleted = logic.deletePad(draft, 1);
  assert.equal(deleted.ok, true);
  assert.equal(deleted.pads.length, 1);
  assert.equal(deleted.removedRules, 0);
  assert.equal(deleted.removedKeybinds, 0);
  assert.equal(deleted.ambiguousRules.length, 1);
  assert.equal(deleted.ambiguousKeybinds.length, 1);
});

test('delete removes dedicated rules and shortcuts, preserving other pads and external links', () => {
  const draft = musicDraft();
  draft.scratchpad.push({ name: 'Jogos' });
  draft.window_rule.push({ match: { app_id: '^steam$' }, default_scratchpad: 'Jogos' });
  draft.keybinds['Mod+J'] = { action: 'scratchpad-toggle Jogos' };
  draft.keybinds['Mod+Alt+M'] = 'scratchpad-toggle Música';
  const original = JSON.parse(JSON.stringify(draft));
  const result = logic.deletePad(draft, 0);
  assert.equal(result.ok, true);
  assert.equal(result.oldName, 'Música');
  assert.deepEqual(result.pads, [{ name: 'Jogos' }]);
  assert.equal(result.removedRules, 2);
  assert.equal(result.removedKeybinds, 1);
  assert.deepEqual(result.rules.map(rule => rule.default_scratchpad), ['Jogos']);
  assert.deepEqual(Object.keys(result.keybinds).sort(), ['Mod+Alt+M', 'Mod+J', 'Mod+Shift+M']);
  assert.equal(result.keybinds['Mod+J'].action, 'scratchpad-toggle Jogos');
  assert.equal(result.keybinds['Mod+Alt+M'], 'scratchpad-toggle Música');
  assert.equal(result.ambiguousKeybinds.length, 1);
  assert.deepEqual(draft, original, 'input draft remains unchanged');
});

test('new windows for duplicate rule shape are preserved and existing rules can block duplicate app binding', () => {
  const rules = [{ match: { app_id: '^spotify$' }, default_scratchpad: 'Música', default_floating: true }];
  assert.equal(logic.addAppRule(rules, 'Música', 'spotify').status, 'external-exists');
  assert.equal(logic.addAppRule(rules, 'Jogos', 'spotify').status, 'conflict');
  const external = logic.removeAppRule(rules, 'Música', 'spotify');
  assert.equal(external.removed, 0);
  assert.equal(external.externalRemaining, 1);
  assert.equal(external.rules, rules);
});

test('chord normalization and real Umbriel key names', () => {
  assert.equal(logic.normalizeChord('mod+space'), 'Mod+Space');
  assert.equal(logic.normalizeChord('super+Control+s'), 'Mod+Ctrl+S');
  assert.equal(logic.normalizeChord('alt+shift+F12'), 'Alt+Shift+F12');
  assert.equal(logic.normalizeChord('Mod+Minus'), 'Mod+Minus');
  assert.equal(logic.normalizeChord('Mod'), '');
  assert.equal(logic.normalizeChord('Mod++A'), '');
  assert.equal(logic.normalizeChord('Mod+A+B'), '');
  assert.equal(logic.normalizeChord('Mod+Print'), 'Mod+Print');
  assert.equal(logic.normalizeChord('XF86AudioMute'), 'XF86AudioMute');
  assert.equal(logic.chordUsesPrimaryModifier('Mod+M'), true);
  assert.equal(logic.chordUsesPrimaryModifier('Ctrl+Alt+M'), true);
  assert.equal(logic.chordUsesPrimaryModifier('Shift+M'), false);
  assert.equal(logic.chordUsesPrimaryModifier('M'), false);
});

test('shortcut conflicts are detected against existing chords, synonyms and other pads without overwriting', () => {
  let draft = musicDraft();
  const before = JSON.parse(JSON.stringify(draft.keybinds));
  const conflict = logic.setPadShortcut(draft.keybinds, 'Música', 'move', 'mod+space');
  assert.equal(conflict.ok, false);
  assert.equal(conflict.error, 'conflict');
  assert.equal(conflict.conflict.chord, 'Mod+Space');
  assert.equal(conflict.conflict.action, 'scratchpad-toggle Música');
  assert.deepEqual(draft.keybinds, before, 'draft keybinds are not mutated on conflict');

  const submapSafe = logic.setPadShortcut(
    { 'submap[resize],Mod+H': 'spawn kitty', 'mod+comma': 'scratchpad-toggle outro' },
    'Música', 'move', 'Mod+Comma');
  assert.equal(submapSafe.ok, false, 'case-insensitive canonical conflict still detected');
  assert.equal(submapSafe.conflict.chord, 'mod+comma');

  const submapIgnored = logic.setPadShortcut(
    { 'submap[resize],Mod+H': 'spawn kitty' },
    'Música', 'move', 'Mod+H');
  assert.equal(submapIgnored.ok, true, 'submap chords do not collide with the default context');
  assert.equal(submapIgnored.chord, 'Mod+H');
  assert.deepEqual(submapIgnored.keybinds['Mod+H'], { action: 'window-move-to-scratchpad Música' });

  const added = logic.setPadShortcut(
    { 'Mod+Comma': { action: 'spawn kitty' }, 'submap[resize],Mod+H': 'spawn kitty' },
    'Música', 'move', 'alt+shift+m');
  assert.equal(added.ok, true);
  assert.equal(added.chord, 'Alt+Shift+M');
  assert.deepEqual(added.keybinds['Alt+Shift+M'], { action: 'window-move-to-scratchpad Música' });
  assert.deepEqual(added.keybinds['Mod+Comma'], { action: 'spawn kitty' });
  assert.deepEqual(added.keybinds['submap[resize],Mod+H'], 'spawn kitty');

  const padConflict = logic.setPadShortcut(
    { 'Mod+M': { action: 'scratchpad-toggle Jogos' } },
    'Música', 'toggle', 'Mod+M');
  assert.equal(padConflict.ok, false);
  assert.equal(padConflict.conflict.action, 'scratchpad-toggle Jogos');

  const blocked = logic.setPadShortcut(
    { 'Mod+Space': 'scratchpad-toggle Música' },
    'Música', 'toggle', 'Mod+Space');
  assert.equal(blocked.ok, false, 'existing unmanaged string binding is never overwritten');
});

test('recording a new pad shortcut replaces its previous managed binding and clearing preserves external ones', () => {
  const initial = {
    'Mod+M': { action: 'scratchpad-toggle Música' },
    'Ctrl+Alt+Space': 'scratchpad-toggle Música',
    'Mod+J': { action: 'scratchpad-toggle Jogos' }
  };
  const replaced = logic.setPadShortcut(initial, 'Música', 'toggle', 'Mod+Shift+M');
  assert.equal(replaced.ok, true);
  assert.equal(Object.prototype.hasOwnProperty.call(replaced.keybinds, 'Mod+M'), false);
  assert.deepEqual(replaced.keybinds['Mod+Shift+M'], { action: 'scratchpad-toggle Música' });
  assert.deepEqual(replaced.keybinds['Ctrl+Alt+Space'], 'scratchpad-toggle Música');
  assert.deepEqual(replaced.keybinds['Mod+J'], { action: 'scratchpad-toggle Jogos' });

  const cleared = logic.clearPadShortcut(replaced.keybinds, 'Música', 'toggle');
  assert.equal(cleared.removed, 1);
  assert.equal(cleared.remainingExternal, 1);
  assert.equal(cleared.keybinds['Mod+Shift+M'], undefined);
  assert.equal(cleared.keybinds['Ctrl+Alt+Space'], 'scratchpad-toggle Música');
  assert.ok(cleared.keybinds['Mod+J']);
});

test('action formatting quotes names with spaces, quotes and backslashes and parses them back', () => {
  assert.equal(logic.formatPadAction('scratchpad-toggle', 'music'), 'scratchpad-toggle music');
  const spaces = logic.formatPadAction('window-move-to-scratchpad', 'Minha Música');
  assert.equal(spaces, 'window-move-to-scratchpad "Minha Música"');
  assert.deepEqual(logic.targetForAction(spaces), { command: 'window-move-to-scratchpad', pad: 'Minha Música' });
  const quotes = logic.formatPadAction('scratchpad-toggle', 'Pad "A" \\ B');
  assert.equal(quotes, 'scratchpad-toggle "Pad \\"A\\" \\\\ B"');
  assert.deepEqual(logic.targetForAction(quotes), { command: 'scratchpad-toggle', pad: 'Pad "A" \\ B' });
  assert.equal(logic.targetForAction('scratchpad-toggle'), null);
  assert.equal(logic.targetForAction('spawn kitty'), null);
  assert.equal(logic.targetForAction('scratchpad-toggle "unclosed'), null);
});

test('diagnostics identify ambiguous apps, external rules and external shortcuts', () => {
  const draft = {
    scratchpad: [{ name: 'Música' }, { name: 'Jogos' }],
    window_rule: [
      { match: { app_id: '^spotify$' }, default_scratchpad: 'Música' },
      { match: { app_id: '^spotify$' }, default_scratchpad: 'Música' },
      { match: { app_id: '^org.gnome.Elisa$' }, default_scratchpad: 'Jogos' },
      { match: { app_id: '^kitty$' }, default_scratchpad: 'Música', floating: true }
    ],
    keybinds: {
      'Mod+M': { action: 'scratchpad-toggle Música' },
      'Mod+Alt+M': 'scratchpad-toggle Música',
      'Mod+J': { action: 'scratchpad-toggle Jogos' }
    }
  };
  const diag = logic.analyzePads(draft);
  assert.equal(diag[0].duplicateName, false);
  assert.deepEqual(diag[0].duplicateApps, ['spotify']);
  assert.equal(diag[0].externalRules.length, 1);
  assert.equal(diag[0].externalKeybinds.length, 1);
  assert.equal(diag[0].externalKeybinds[0].chord, 'Mod+Alt+M');
  assert.equal(diag[0].conflictingApps.length, 0);
  const conflictDraft = {
    scratchpad: [{ name: 'Música' }, { name: 'Jogos' }],
    window_rule: [
      { match: { app_id: '^spotify$' }, default_scratchpad: 'Música' },
      { match: { app_id: '^spotify$' }, default_scratchpad: 'Jogos' }
    ]
  };
  const conflictDiag = logic.analyzePads(conflictDraft);
  assert.deepEqual(conflictDiag[0].conflictingApps, [{ appId: 'spotify', otherPads: ['Jogos'] }]);
  assert.deepEqual(conflictDiag[1].conflictingApps, [{ appId: 'spotify', otherPads: ['Música'] }]);
});

test('startup-app commands are generated only from safe desktop ids', () => {
  assert.equal(logic.spawnCommandForDesktop('org.gnome.Nautilus'), 'gtk-launch org.gnome.Nautilus');
  assert.equal(logic.desktopIdFromSpawn('gtk-launch org.gnome.Nautilus'), 'org.gnome.Nautilus');
  assert.equal(logic.desktopIdFromSpawn('gtk-launch "org.gnome.Nautilus"'), 'org.gnome.Nautilus');
  assert.equal(logic.spawnCommandForDesktop('firefox; rm -rf ~'), '');
  assert.equal(logic.spawnCommandForDesktop('-bad'), '');
  assert.equal(logic.desktopIdFromSpawn('foot btop'), '');
  assert.equal(logic.desktopIdFromSpawn('gtk-launch bad;cmd'), '');
  assert.equal(logic.prettifyAppId('org.gnome.Nautilus'), 'Nautilus');
});

test('ownership conflicts stay scoped to the exact pad name or normalized chord', () => {
  const ownedPads = {
    'hydra-default': 'hydra/keybinds.toml',
    'hydra-edge-browser': 'hydra/keybinds.toml',
    notes: 'personal.toml'
  };
  const ownedPaths = {
    'Mod+Space': 'hydra/keybinds.toml',
    'SUPER+Q': 'personal.toml'
  };
  assert.equal(logic.isReservedScratchpadName('hydra-default'), true);
  assert.equal(logic.isReservedScratchpadName('hydra-edge-browser'), true);
  assert.equal(logic.isReservedScratchpadName('Música'), false);
  assert.equal(logic.padNameConflict(ownedPads, 'Música'), '');
  assert.equal(logic.padNameConflict(ownedPads, 'hydra-default'), 'scratchpad.hydra-default');
  assert.equal(logic.padNameConflict(ownedPads, 'notes'), 'scratchpad.notes');
  assert.equal(logic.padsConflict(ownedPads, [{ name: 'Música' }, { name: 'Jogos' }]), '');
  assert.equal(logic.padsConflict(ownedPads, [{ name: 'Música' }, { name: 'notes' }]), 'scratchpad.notes');
  assert.equal(logic.ownedChordConflict(ownedPaths, 'Mod+Space'), 'keybinds.Mod+Space');
  assert.equal(logic.ownedChordConflict(ownedPaths, 'mod+space'), 'keybinds.Mod+Space');
  assert.equal(logic.ownedChordConflict(ownedPaths, 'super+q'), 'keybinds.SUPER+Q');
  assert.equal(logic.ownedChordConflict(ownedPaths, 'Mod+Shift+M'), '');
  assert.equal(logic.keybindsConflict(ownedPaths, { 'Mod+Shift+M': { action: 'spawn kitty' } }), '');
  assert.equal(logic.keybindsConflict(ownedPaths, {
    'Mod+Shift+M': { action: 'spawn kitty' },
    'mod+Space': { action: 'spawn foo' }
  }), 'keybinds.Mod+Space');
  const keybinds = {
    'Mod+M': { action: 'scratchpad-toggle Música' },
    'Mod+Alt+M': 'scratchpad-toggle Música',
    'Mod+Shift+M': { action: 'window-move-to-scratchpad Música' },
    'Mod+J': { action: 'scratchpad-toggle Jogos' }
  };
  assert.deepEqual(logic.dedicatedBindingsForPad(keybinds, 'Música', 'scratchpad-toggle'), [
    { chord: 'Mod+M', action: 'scratchpad-toggle Música', command: 'scratchpad-toggle' }
  ]);
});

test('pad validation reports actionable name and diagnostic issues', () => {
  assert.deepEqual(logic.padValidation(null, null), [{ code: 'empty-name', tone: 'error' }]);
  assert.deepEqual(logic.padValidation({ name: '   ' }, {}), [{ code: 'empty-name', tone: 'error' }]);
  assert.deepEqual(logic.padValidation({ name: 'hydra-edge-browser' }, {}), [
    { code: 'reserved-name', tone: 'error', name: 'hydra-edge-browser' }
  ]);
  assert.deepEqual(logic.padValidation({ name: 'default' }, {}), [
    { code: 'reserved-name', tone: 'error', name: 'default' }
  ]);
  assert.deepEqual(logic.padValidation({ name: 'bad\u0001name' }, {}), [
    { code: 'control-name', tone: 'error', name: 'bad\u0001name' }
  ]);
  assert.deepEqual(logic.padValidation({ name: '  Work  ' }, {}), []);
  assert.deepEqual(logic.padValidation({ name: 'Work' }, {
    duplicateName: true,
    duplicateApps: ['firefox', 'kitty'],
    conflictingApps: [
      { appId: 'firefox', otherPads: ['Web', 'Docs'] },
      null,
      { appId: 'kitty', otherPads: 'ignored' }
    ],
    externalRules: [{}, {}],
    externalKeybinds: [{ chord: 'Mod+Alt+W' }, { chord: '' }, null, { foo: 1 }]
  }), [
    { code: 'duplicate-name', tone: 'error' },
    { code: 'duplicate-apps', tone: 'error', apps: ['firefox', 'kitty'] },
    {
      code: 'conflicting-apps',
      tone: 'error',
      conflicts: [
        { appId: 'firefox', otherPads: ['Web', 'Docs'] },
        { appId: 'kitty', otherPads: [] }
      ]
    },
    { code: 'external-rules', tone: 'warning', count: 2 },
    { code: 'external-keybinds', tone: 'warning', chords: ['Mod+Alt+W'] }
  ]);
  assert.deepEqual(logic.padValidation({ name: 'Work' }, {
    duplicateApps: [],
    conflictingApps: [null],
    externalKeybinds: [{ chord: '' }]
  }), []);
});

test('pad layout summary distinguishes inherited, custom and unknown modes', () => {
  assert.deepEqual(logic.padLayoutSummary(null), { inherited: true, mode: '', custom: false });
  assert.deepEqual(logic.padLayoutSummary({}), { inherited: true, mode: '', custom: false });
  assert.deepEqual(logic.padLayoutSummary({ layout: {} }), { inherited: true, mode: '', custom: false });
  for (const mode of ['scrolling', 'dwindle', 'master', 'stacking']) {
    assert.deepEqual(logic.padLayoutSummary({ layout: { mode } }), {
      inherited: false, mode, custom: false
    });
  }
  assert.deepEqual(logic.padLayoutSummary({ layout: { mode: 'master', gap: 12 } }), {
    inherited: false, mode: 'master', custom: true
  });
  assert.deepEqual(logic.padLayoutSummary({ layout: { gap: 12 } }), {
    inherited: true, mode: '', custom: true
  });
  assert.deepEqual(logic.padLayoutSummary({ layout: { mode: 'unknown', gap: 12 } }), {
    inherited: true, mode: '', custom: true
  });
  assert.deepEqual(logic.padLayoutSummary({ layout: { mode: 'dwindle', gap: undefined } }), {
    inherited: false, mode: 'dwindle', custom: false
  });
  assert.deepEqual(logic.padLayoutSummary({ layout: 'dwindle' }), {
    inherited: true, mode: '', custom: false
  });
});
