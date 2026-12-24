import {readFileSync} from 'node:fs';
import vm from 'node:vm';
import assert from 'node:assert/strict';
import {test} from 'node:test';
const chords = vm.createContext({});
vm.runInContext(readFileSync(new URL('./Chords.js',import.meta.url),'utf8').replace(/^\.pragma library\s*/,''),chords);
test('existing personal Alt+Tab hides only the unclaimed default, not other choices',()=>{
  const rows=[{id:'shell.switcher',chord:'Alt+Tab'},{id:'shell.switcher.previous',chord:'Alt+Shift+Tab'},{id:'custom.0',chord:'alt+tab'}];
  const adopted=chords.adoptSwitcherDefaults(rows,{});
  assert.deepEqual(Array.from(adopted,row=>row.id),['shell.switcher.previous','custom.0']);
  assert.deepEqual(Object.keys(chords.conflicts(adopted)),[]);
  const explicit=chords.adoptSwitcherDefaults(rows,{'shell.switcher':{action:'windowSwitcher open'}});
  assert.deepEqual(Object.keys(chords.conflicts(explicit)).sort(),['custom.0','shell.switcher']);
});

test('binding submap scopes collisions while distinct scopes coexist',()=>{
  const rows=[
    {id:'global',chord:'mod+y'},
    {id:'resize',chord:'Mod+Y',submap:'resize'},
    {id:'move',chord:'mod+y',submap:'move'},
    {id:'resize-dup',chord:'MOD+Y',submap:'resize'}
  ];
  const found=chords.conflicts(rows);
  assert.deepEqual(Object.keys(found).sort(),['resize','resize-dup']);
  assert.equal(found['resize'],'resize-dup');
  assert.equal(found['resize-dup'],'resize');
  const scopedDefault=chords.adoptSwitcherDefaults(
    [{id:'shell.switcher',chord:'Alt+Tab'},{id:'custom.0',chord:'alt+tab',submap:'resize'}],
    {});
  assert.deepEqual(Array.from(scopedDefault,row=>row.id),['shell.switcher','custom.0']);
  const sameScopeDefault=chords.adoptSwitcherDefaults(
    [{id:'shell.switcher',chord:'Alt+Tab'},{id:'custom.0',chord:'alt+tab'}],
    {});
  assert.deepEqual(Array.from(sameScopeDefault,row=>row.id),['custom.0']);
});

test('native release and binding submap validation stay distinct from actions',()=>{
  assert.equal(chords.isValidSubmap(''),true);
  assert.equal(chords.isValidSubmap('resize'),true);
  assert.equal(chords.isValidSubmap('a b'),true);
  assert.equal(chords.isValidSubmap('disable'),false);
  assert.equal(chords.isValidSubmap('a]b'),false);
  assert.equal(chords.isValidSubmap('a\nb'),false);
  assert.equal(chords.isValidSubmap(7),false);
  assert.equal(chords.isValidRelease(''),true);
  assert.equal(chords.isValidRelease('window-close'),true);
  assert.equal(chords.isValidRelease('spawn notify-send "done"'),true);
  assert.equal(chords.isValidRelease('submap reset'),true);
  assert.equal(chords.isValidRelease('Window-close'),false);
  assert.equal(chords.isValidRelease('window-close\t'),false);
  assert.equal(chords.isValidRelease('window-close\n'),false);
  assert.equal(chords.isValidRelease(' window-close'),false);
  assert.equal(chords.releaseAllowedForChord('window-close','Mod+MouseLeft'),true);
  assert.equal(chords.releaseAllowedForChord('window-close','Mod+WheelDown'),false);
  assert.equal(chords.releaseAllowedForChord('','Mod+WheelDown'),true);
});
