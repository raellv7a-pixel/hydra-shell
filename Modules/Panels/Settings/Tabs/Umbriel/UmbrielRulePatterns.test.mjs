import {readFileSync} from 'node:fs';
import vm from 'node:vm';
import assert from 'node:assert/strict';
import {test} from 'node:test';

function load() {
  const context = vm.createContext({});
  const source = readFileSync(new URL('./UmbrielRulePatterns.js', import.meta.url), 'utf8')
    .replace(/^\.pragma library\s*/, '');
  vm.runInContext(source, context);
  return context;
}

const patterns = load();
const plain = value => JSON.parse(JSON.stringify(value));

test('explicit targets create escaped rules without touching the draft', () => {
  const target = {kind: 'app', appId: ' org.example.Player '};
  const rule = patterns.ruleFromTarget(target);
  assert.deepEqual(plain(rule), {match: {app_id: '^org\\.example\\.Player$'}});
  assert.equal(target.appId, ' org.example.Player ');
  assert.deepEqual(plain(patterns.ruleFromTarget({kind: 'app', appId: '   '})), {});
  assert.deepEqual(plain(patterns.ruleFromTarget({kind: 'any'})), {});
  assert.deepEqual(plain(patterns.ruleFromTarget(null)), {});
  assert.deepEqual(plain(patterns.ruleFromTarget({kind: 'title', title: 'Preferências (1)'})), {
    match: {title: '^Preferências \\(1\\)$'},
  });
});

test('rule targets distinguish app, title, output, layout and general rules', () => {
  assert.deepEqual(plain(patterns.ruleTarget({match: {app_id: '^kitty$'}})), {kind: 'app', appId: 'kitty', text: ''});
  assert.equal(patterns.ruleTarget({match: {app_id: ['raw.*regex']}}).kind, 'custom-app');
  assert.deepEqual(plain(patterns.ruleTarget({match: {title: '^Preferences$', app_id: '^kitty$'}})),
    {kind: 'app', appId: 'kitty', text: ''});
  assert.deepEqual(plain(patterns.ruleTarget({match: {title: '^Preferences$'}})),
    {kind: 'title', appId: '', text: 'Preferences'});
  assert.equal(patterns.ruleTarget({match: {title: ['^a$', '^b$']}}).kind, 'custom');
  assert.deepEqual(plain(patterns.ruleTarget({match: {output: '^DP-1$'}})),
    {kind: 'output', appId: '', text: 'DP-1'});
  assert.deepEqual(plain(patterns.ruleTarget({match: {layout: 'master'}})),
    {kind: 'layout', appId: '', text: 'master'});
  assert.deepEqual(plain(patterns.ruleTarget({})), {kind: 'all', appId: '', text: ''});
});

test('guided fields map to explicit editor stages', () => {
  assert.equal(patterns.stageForField('window_rule[].match.app_id'), 'condition');
  assert.equal(patterns.stageForField('window_rule[].match.title'), 'condition');
  assert.equal(patterns.stageForField('window_rule[].default_floating'), 'behavior');
  assert.equal(patterns.stageForField('window_rule[].default_position.x'), 'advanced');
  assert.equal(patterns.stageForField('window_rule[].default_maximize_to_edges'), 'advanced');
  assert.equal(patterns.stageForField('window_rule[].default_focused'), 'advanced');
  assert.equal(patterns.stageForField('window_rule[].opacity'), 'behavior');
  assert.equal(patterns.stageForField('window_rule[].block_capture'), 'behavior');
  assert.equal(patterns.stageForField('window_rule[].default_output'), 'destination');
  assert.equal(patterns.stageForField('window_rule[].default_workspace'), 'destination');
  assert.equal(patterns.stageForField('window_rule[].default_scratchpad'), 'destination');
  assert.equal(patterns.stageForField('window_rule[].border_color_focused'), 'appearance');
  assert.equal(patterns.stageForField('window_rule[].corner_radius'), 'appearance');
  assert.equal(patterns.stageForField('window_rule[].window_effect'), 'appearance');
  assert.equal(patterns.stageForField('window_rule[].title_bar_font'), 'advanced');

  assert.equal(patterns.stageForKey('studioRules.rule-criteria-app-label'), 'condition');
  assert.equal(patterns.stageForKey('studioRules.target-search-label'), 'condition');
  assert.equal(patterns.stageForKey('studioRules.rule-action-floating'), 'behavior');
  assert.equal(patterns.stageForKey('studioRules.rule-actions-live-title'), 'behavior');
  assert.equal(patterns.stageForKey('studioRules.rule-preset-maximize'), 'behavior');
  assert.equal(patterns.stageForKey('studioRules.rule-action-output-label'), 'destination');
  assert.equal(patterns.stageForKey('studioRules.rule-action-workspace-label'), 'destination');
  assert.equal(patterns.stageForKey('studioRules.rule-action-scratchpad-label'), 'destination');
  assert.equal(patterns.stageForKey('studioRules.rule-advanced-timing'), 'advanced');
  assert.equal(patterns.stageForKey('panels.umbriel.studioReview.rule.border-color-focused'), 'appearance');
  assert.equal(patterns.stageForKey('panels.umbriel.studioReview.rule.field-opacity'), 'behavior');
  assert.equal(patterns.stageForKey('panels.umbriel.studioReview.rule.issue-no-criteria'), 'review');
  assert.equal(patterns.stageForKey('studioRules.rules-title'), '');
});

test('demo state follows behavior priority and inherited appearance', () => {
  const draft = {
    appearance: {border_width: 3, outer_border_width: 1, corner_radius: 12},
    colors: {border: {focused: '#11223344', unfocused: '#55667788', outer: '#99aabbcc'}},
    effects: {border: 'neon', border_unfocused: true},
  };
  const base = patterns.ruleDemoState({}, draft, 'focused');
  assert.equal(base.behavior, 'tiled');
  assert.equal(base.borderWidth, 3);
  assert.equal(base.outerWidth, 1);
  assert.equal(base.radius, 12);
  assert.equal(base.borderColor, '#11223344');
  assert.equal(base.outerColor, '#99aabbcc');
  assert.equal(base.effect, 'neon');
  assert.equal(base.previewState, 'focused');

  const unfocused = patterns.ruleDemoState({}, draft, 'unfocused');
  assert.equal(unfocused.borderColor, '#55667788');
  assert.equal(unfocused.effect, 'neon');

  const custom = patterns.ruleDemoState({
    default_floating: true,
    default_maximize: true,
    default_position: {x: 0, y: 0, anchor: 'center'},
    opacity: 0.42,
    blur: true,
    block_capture: true,
    default_output: 'DP-1',
    default_workspace: 'code',
    default_scratchpad: 'notes',
    border_color_focused: '#aabbccdd',
    border_width: 8,
    corner_radius: 20,
    border_effect: 'off',
    border_effect_unfocused: false,
  }, draft, 'unfocused');
  assert.equal(custom.behavior, 'maximized');
  assert.equal(custom.centered, false);
  assert.equal(custom.opacity, 0.42);
  assert.equal(custom.blur, true);
  assert.equal(custom.blockCapture, true);
  assert.equal(custom.output, 'DP-1');
  assert.equal(custom.workspace, 'code');
  assert.equal(custom.scratchpad, 'notes');
  assert.equal(custom.borderColor, '#55667788');
  assert.equal(custom.borderWidth, 8);
  assert.equal(custom.radius, 20);
  assert.equal(custom.unfocusedEffect, false);
  assert.equal(custom.effect, '');

  const fullscreen = patterns.ruleDemoState({default_floating: true, default_maximize: true, default_fullscreen: true}, draft);
  assert.equal(fullscreen.behavior, 'fullscreen');
  const floating = patterns.ruleDemoState({default_floating: true, default_position: {x: 0, y: 0, anchor: 'center'}}, draft);
  assert.equal(floating.behavior, 'floating');
  assert.equal(floating.centered, true);
  const clamped = patterns.ruleDemoState({opacity: 2.5}, draft);
  assert.equal(clamped.opacity, 1);
});

test('invalid appearance values fall back to inherited studio values', () => {
  const draft = {
    appearance: {border_width: 2, outer_border_width: 0, corner_radius: 10},
    colors: {border: {focused: '#01020304', unfocused: '#05060708', outer: '#090a0b0c'}},
  };
  const state = patterns.ruleDemoState({
    border_color_focused: 'not-a-color',
    border_width: 999,
    outer_border_width: 1.5,
    corner_radius: -2,
  }, draft, 'focused');
  assert.equal(state.borderColor, '#01020304');
  assert.equal(state.borderColorValid, false);
  assert.equal(state.borderWidth, 2);
  assert.equal(state.outerWidth, 0);
  assert.equal(state.radius, 10);
});

test('target-only rule stays valid under existing validation helpers', () => {
  const rule = patterns.ruleFromTarget({kind: 'app', appId: 'kitty'});
  assert.deepEqual(plain(patterns.validateRule(rule, {})).map(issue => issue.code), ['no-actions']);
  assert.deepEqual(plain(patterns.ruleInteractions(rule, 0, [rule])), []);
  assert.equal(patterns.ruleIssueCount(rule, 0, [rule], {}), 1);
});
