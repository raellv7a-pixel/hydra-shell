import {readFileSync} from 'node:fs';
import vm from 'node:vm';
import assert from 'node:assert/strict';
import {test} from 'node:test';

const schema = vm.createContext({});
vm.runInContext(readFileSync(new URL('./UmbrielOutputSchema.js', import.meta.url), 'utf8').replace(/^\.pragma library\s*/, ''), schema);

test('idle HDR policies do not imply failure; a rejected request reports the fallback', () => {
  const runtime = {connected: true, hdrActive: false};
  const notes = (mode, data) => {
    const color = schema.parseColorOutputs(JSON.stringify({outputs: [{name: 'DP.2', ...data}]}));
    return schema.supportNotes('DP.2', {hdr: mode}, runtime, color['DP.2']);
  };
  for (const mode of ['auto', 'fullscreen']) {
    assert.equal(notes(mode, {hdr_requested: false, hdr_active: false}).length, 0);
    assert.equal(notes(mode, {hdr_active: false}).length, 0);
    assert.equal(notes(mode, {hdr_requested: true, hdr_active: true}).length, 0);
  }
  const rejected = notes('auto', {hdr_requested: true, hdr_active: false, fallback_reason: 'format'});
  assert.equal(rejected[0].params.reason, 'format');
});

test('unknown adaptive sync is not a negative capability report', () => {
  const notes = adaptiveSync => schema.supportNotes('DP.2', {vrr: 'enabled'}, {connected: true, adaptiveSync}, null);
  assert.equal(notes(undefined).length, 0);
  assert.equal(notes(true).length, 0);
  assert.match(notes(false)[0].key, /support-vrr-unavailable$/);
});

test('only dynamic workspaces allow a configured minimum', () => {
  for (const mode of [undefined, 'dynamic'])
    assert.equal(schema.dynamicWorkspaces(mode), true);
  for (const mode of [4, ['Main', 'Work'], 'global'])
    assert.equal(schema.dynamicWorkspaces(mode), false);
});

test('one-sided bounds report only the known limit', () => {
  const low = schema.fieldIssue({type: 'int', min: 1}, 0);
  const high = schema.fieldIssue({type: 'float', max: 1}, 1.1);
  assert.match(schema.issueKey(low), /\.minimum$/);
  assert.match(schema.issueKey(high), /\.maximum$/);
  assert.deepEqual({...low.params}, {min: '1'});
  assert.deepEqual({...high.params}, {max: '1'});
});
