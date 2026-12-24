import {readFileSync} from 'node:fs';
import vm from 'node:vm';
import assert from 'node:assert/strict';
import {test} from 'node:test';

function load(name) {
  const context = vm.createContext({});
  const source = readFileSync(new URL('./' + name, import.meta.url), 'utf8')
    .replace(/^\.pragma library\s*/, '')
    .replace(/^\.import "([^"]+)" as (\w+)$/gm, (_, file, alias) => {
      context[alias] = load(file);
      return '';
    });
  vm.runInContext(source, context);
  return context;
}

const patterns = load('UmbrielAccessPatterns.js');
const shared = load('UmbrielAccessShared.js');
const diagnostics = load('UmbrielAccessDiagnostics.js');
const plain = value => JSON.parse(JSON.stringify(value));

test('permission scope counts possible overlaps once even without shared grants', () => {
  const firefox = {match: {app_id: '^firefox$'}, allow_globals: ['a']};
  const other = {match: {app_id: '^chromium.*$'}, allow_globals: ['b']};
  const engine = {match: {sandbox_engine: '^flatpak$'}, allow_globals: ['c']};
  const rules = [firefox, other, engine];
  assert.deepEqual(plain(patterns.ruleInteractions(firefox, 0, rules)), [{index: 2, position: 3, shared: []}]);
  const summary = patterns.securitySummary(rules, []);
  assert.equal(summary.overlaps, 2);
  assert.equal(summary.engines, 1);
  assert.equal(summary.apps, 2);
});

test('prototype names are ordinary selectors and unknown grants', () => {
  const names = ['__proto__', 'constructor', 'toString'];
  const catalog = [{name: 'known', risk: 'low'}];
  const rule = {match: {app_id: names}, allow_globals: names};
  assert.deepEqual(plain(patterns.ruleIssues(rule, catalog)), [{code: 'unknown-globals', tone: 'warning', names}]);
  assert.equal(patterns.securitySummary([rule], catalog).risk.unknown, 3);
  assert.equal(patterns.ruleRiskCounts(rule, catalog).medium, 0);
});

test('remediation cannot remove every copy of the last selector or grant', () => {
  const rule = {match: {app_id: ['[', '[']}, allow_globals: ['a', 'b']};
  assert.equal(patterns.canRemovePattern(rule, 'app_id', '['), false);
  assert.equal(patterns.canRemoveGlobals(rule, ['a', 'b']), false);
  assert.equal(patterns.canRemoveGlobals(rule, ['b']), true);
  const withEngine = patterns.withRulePatterns(rule, 'sandbox_engine', ['^flatpak$']);
  assert.equal(patterns.canRemovePattern(withEngine, 'app_id', '['), true);
});

test('pattern warnings distinguish non-portable constructs from inline flags', () => {
  assert.deepEqual(plain(patterns.invalidPatterns(['(?i)foo', '(?=foo)', '(foo)\\1', '['])), ['(?=foo)', '(foo)\\1', '[']);
});

test('window interactions use visible positions and treat selectors as alternatives', () => {
  const rules = [
    {match: {app_id: ['^foo$', '^bar$']}, blur: true},
    {match: {app_id: '^bar$'}, default_scratchpad: 'pad', blur: true},
    {match: {app_id: '^bar$'}, blur: false}
  ];
  const selectors = patterns.Selectors;
  const rows = selectors.visibleRules(rules, ['pad']);
  const visible = rows.map(row => row.rule);
  const [interaction] = selectors.ruleInteractions(visible[0], 0, visible);
  assert.equal(interaction.position, 2);
  assert.equal(rows[interaction.index].index, 2);
  assert.equal(selectors.ruleIssueCount(visible[0], 0, visible, {}), 1);
  assert.equal(selectors.rulesOverlap(visible[1], visible[0]), true);
  assert.equal(selectors.rulesOverlap(visible[0], {match: {app_id: ['^baz$', '^qux$']}}), false);
});

test('sparse Studio data cannot prove external references are invalid', () => {
  const selectors = patterns.Selectors;
  const rule = {match: {title: 'foo'}, border_effect: 'external', default_scratchpad: 'edge'};
  for (const draft of [{}, {effects: {preset: {other: {kind: 'border'}}}, scratchpad: [{name: 'other'}]}]) {
    const issues = selectors.validateRule(rule, draft);
    assert.deepEqual(plain(issues.map(item => item.tone)), ['info', 'info']);
    assert.equal(selectors.ruleIssueCount(rule, 0, [rule], draft), 0);
  }
  const local = {effects: {pool: {external: {kind: 'border'}}}, scratchpad: [{name: 'edge'}]};
  assert.deepEqual(plain(selectors.validateRule(rule, local)), []);
});

test('security selectors accept exact literals while custom regexes stay visible as custom', () => {
  assert.equal(patterns.exactPattern('org.example.App'), '^org\\.example\\.App$');
  assert.equal(patterns.literal('^org\\.example\\.App$'), 'org.example.App');
  assert.equal(patterns.literal('firefox'), 'firefox');
  assert.equal(patterns.literal('org.example.App'), '');
  assert.equal(patterns.literal('org\\.flatpak'), 'org.flatpak');
  assert.equal(patterns.literal('^a\\\\b$'), 'a\\b');
  assert.equal(patterns.literal('.*'), '');
  assert.equal(patterns.literal('^foo.*$'), '');
  assert.equal(patterns.literal('foo|bar'), '');
  assert.deepEqual(plain(patterns.patternList('a')), ['a']);
  assert.deepEqual(plain(patterns.patternList(['a', 'b'])), ['a', 'b']);
  assert.equal(patterns.toField(['pat']), 'pat');
  assert.deepEqual(plain(patterns.toField(['a', 'b'])), ['a', 'b']);
  assert.equal(patterns.toField([]), undefined);
});

test('rule helpers stay immutable and enforce selectors and capabilities', () => {
  const original = {match: {app_id: '^app$'}, allow_globals: ['zwlr_layer_shell_v1']};
  const withEngine = patterns.withRulePatterns(original, 'sandbox_engine', ['^org\\.flatpak$']);
  assert.deepEqual(original, {match: {app_id: '^app$'}, allow_globals: ['zwlr_layer_shell_v1']});
  assert.deepEqual(plain(withEngine.match), {app_id: '^app$', sandbox_engine: '^org\\.flatpak$'});
  const removed = patterns.withRulePatterns(withEngine, 'app_id', []);
  assert.equal(removed.match.app_id, undefined);
  assert.equal(removed.match.sandbox_engine, '^org\\.flatpak$');
  assert.equal(patterns.withRulePatterns(removed, 'sandbox_engine', []).match, undefined);
  const globals = patterns.withRuleGlobals(withEngine, ['zwlr_layer_shell_v1', 'ext_data_control_manager_v1']);
  assert.deepEqual(plain(globals.allow_globals), ['zwlr_layer_shell_v1', 'ext_data_control_manager_v1']);
  assert.deepEqual(plain(original.allow_globals), ['zwlr_layer_shell_v1']);
  assert.equal(patterns.ruleValid(original), true);
  assert.equal(patterns.ruleValid({match: {}, allow_globals: ['x']}), false);
  assert.equal(patterns.ruleValid({match: {app_id: 'app'}, allow_globals: []}), false);
});

test('application lookup handles desktop ids and fallback labels', () => {
  const apps = [{id: 'firefox.desktop', name: 'Firefox'}, {id: 'org.example.App', name: 'Example'}];
  assert.equal(shared.stripDesktop('firefox.desktop'), 'firefox');
  assert.equal(shared.appName('firefox', apps), 'Firefox');
  assert.equal(shared.appName('org.example.App', apps), 'Example');
  assert.equal(shared.appName('unknown', apps), 'unknown');
  assert.equal(shared.appName('', apps, 'Fallback'), 'Fallback');
  assert.equal(shared.errorText('error: nope\n', (key) => key), 'nope');
  assert.equal(shared.errorText('error: cannot connect to umbriel socket', (key) => key), 'studioAccess.err-disconnected');
});

test('diagnostics parse version, config validation, errors and empty states', () => {
  const tr = key => key;
  assert.deepEqual(JSON.parse(JSON.stringify(diagnostics.parseVersion('umbriel 1.1.0 (rev)\n'))),
                   {raw: 'umbriel 1.1.0 (rev)', version: '1.1.0', revision: 'rev'});
  assert.equal(diagnostics.parseResult('keyboard-layouts', 1, '', 'error: no keyboard', tr).emptyReason, 'no-keyboard');
  const invalidConfig = diagnostics.parseResult('config-validate', 1, JSON.stringify({valid: false, path: 'x', diagnostics: []}), '', tr);
  assert.equal(invalidConfig.ok, true);
  assert.equal(diagnostics.parseResult('outputs', 1, '', 'error: cannot connect to umbriel socket', tr).ok, false);
  assert.equal(diagnostics.isEmpty('outputs', [], ''), true);
  assert.equal(diagnostics.isEmpty('config-validate', {valid: true, diagnostics: []}, ''), false);
  assert.equal(diagnostics.isEmpty('keyboard-layouts', {names: [], current_index: 0}, ''), true);
  assert.equal(diagnostics.emptyKey('windows', ''), 'studioAccess.diag-empty-windows');
  assert.deepEqual(plain(diagnostics.commandFor('outputs')), ['umbriel', 'outputs', '--json']);
  assert.deepEqual(plain(diagnostics.commandFor('version')), ['umbriel', '--version']);
});

test('diagnostic models cover every reported field without raw JSON markers', () => {
  const samples = {
    version: {raw: 'umbriel 1.1.0 (rev)', version: '1.1.0', revision: 'rev'},
    'config-validate': {valid: false, path: '/tmp/config.toml', diagnostics: [
      {severity: 'error', message: 'bad key', file: '/tmp/config.toml', line: 3, column: 4}
    ]},
    outputs: [{
      name: 'DP-1', description: 'Display', make: 'Acme', model: 'M', serial: 'S', config_name: 'Acme M S',
      physical_size: {width_mm: 300, height_mm: 200}, enabled: true, powered: true, focused: true,
      active_workspace: 'DP-1:1', position: {x: 0, y: 0}, logical_size: {width: 1920, height: 1080},
      usable_area: {x: 0, y: 0, width: 1920, height: 1080}, transform: 'normal', scale: 1,
      adaptive_sync: true, hdr_active: false,
      direct_scanout: {active: false, reason: 'hidden', window: null, commits: 3, scanout_commits: 1, commit_seq: 9},
      modes: [{width: 1920, height: 1080, refresh_mhz: 60000, preferred: true, current: true}]
    }],
    'keyboard-layouts': {names: ['English (US)', 'Portuguese (Brazil)'], current_index: 1},
    workspaces: [{id: 'DP-1:1', name: '1', named: false, persistent: false, home_output: null, index: 1,
      output: 'DP-1', active: true, previous: false, focused: true, occupied: true, window_count: 1,
      focused_window: 'w', urgent: false, layout: 'scrolling', layout_override: false}],
    windows: [{id: 'w', workspace: 'DP-1:1', scratchpad: '', active: true, app_id: 'app', title: 'Title',
      xdg_tag: '', content_type: 'none', floating: false, title_bar: true, fullscreen: false,
      windowed_fullscreen: false, maximized: false, maximized_to_edges: false, pinned: false, visible: true,
      output: 'DP-1', parent: '', column: 0, row: 0, tabbed: false, tab_index: -1, tab_hidden: false,
      minimizable: true, minimized: false, region: null,
      border_effect: {name: 'b', pool: '', source: 'default', suppressed: false, overlay: ''},
      window_effect: {name: '', pool: '', source: 'runtime', suppressed: false},
      focused: false, urgent: false, xwayland: false, pid: 10, x: 1, y: 2, w: 100, h: 200}],
    layers: [{layer: 'top', namespace: 'panel', output: 'DP-1', mapped: true, pid: 20,
      keyboard_interactivity: 'exclusive', focused: false, exclusive_zone: 40, anchor: ['top', 'left'],
      margin: {top: 0, right: 0, bottom: 0, left: 0}, x: 0, y: 0, w: 100, h: 20}],
    color: {color_manager: true, renderer: {input_color_transform: true, output_color_transform: true, timeline: true},
      outputs: [{name: 'DP-1', enabled: true, hdr_mode: 'auto', hdr_requested: true, hdr_active: false,
        fallback_reason: 'unsupported', render_format: 'XR24', transfer_function: 'sRGB', primaries: 'sRGB',
        sdr_white: 200, sdr_transfer: 'gamma22', color_profile: 'edid', color_profile_resolved: 'edid',
        sdr_gamut: 'srgb', sdr_gamut_staged: true, vcgt_staged: false, bit_depth: 8, bit_depth_active: false,
        bit_depth_fallback_reason: '', supported_transfer_functions: ['sRGB'], supported_primaries: ['sRGB'],
        max_cll: 0, max_fall: 0, panel_primaries: null, panel_transfer: null,
        mastering_display_primaries: null, mastering_luminance: null}], surfaces: []},
    tearing: {protocol: true, outputs: [{name: 'DP-1', allowed: false, requested: false,
      last_commit_tearing: false, fallback_reason: '', last_presentation_presented: true,
      last_presentation_flags: 0, last_presentation_vsync: true}], surfaces: [{id: 'w', app_id: 'app', title: 'Title',
      output: 'DP-1', hint: 'vsync', fullscreen: false, eligible: false, rule_override: null}]},
    effects: {presets: [{name: 'fade', kind: 'border', state: 'compiled', overlay: ''}],
      pools: [{name: 'pool', kind: 'window', policy: 'unused_first', members: [{name: 'fade', held: 2}]}],
      cursor: {name: '', pool: '', source: 'default', suppressed: false},
      owners: [{type: 'window', id: 'w', app_id: 'app', slots: {border: {name: 'fade', pool: '', source: 'rule', suppressed: false, overlay: ''}}},
               {type: 'output', name: 'DP-1', slots: {screen: {name: '', pool: '', source: 'default', suppressed: false}}}]}
  };
  const used = [];
  const tr = (key) => {
    used.push(key);
    return key;
  };
  for (const [key, data] of Object.entries(samples)) {
    const model = diagnostics.model(key, data, tr);
    assert.ok(model.summary.length > 0, key + ' has a summary');
    assert.ok(model.advanced.length > 0, key + ' has advanced details');
    assert.ok(!JSON.stringify(model).includes('undefined'), key + ' has no undefined values');
  }
  assert.ok(used.includes('studioAccess.f-direct-scanout-reason'));
  assert.ok(used.includes('studioAccess.f-last-presentation-vsync'));
  assert.ok(used.includes('studioAccess.f-mastering-luminance'));
});
