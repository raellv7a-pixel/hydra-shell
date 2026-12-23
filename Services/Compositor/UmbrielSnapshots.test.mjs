import {readFileSync} from 'node:fs';
import vm from 'node:vm';
import assert from 'node:assert/strict';
import {test} from 'node:test';
const snapshots = vm.createContext({});
vm.runInContext(readFileSync(new URL('./UmbrielSnapshots.js', import.meta.url),'utf8').replace(/^\.pragma library\s*/,''), snapshots);
test('submap snapshots replace active name, including reset to normal context', () => {
  assert.equal(snapshots.submap('resize'),'resize');
  assert.equal(snapshots.submap(null),'');
  assert.equal(snapshots.submap(''),'');
});
test('window snapshots preserve opaque IDs and hidden tab membership', () => {
  const id = 'd933353cc56fc85346b75aea6cd70859';
  const [window] = snapshots.windows([{id, workspace:'opaque', active:true, focused:false, tab_hidden:true, tab_index:2, tabbed:true}], {opaque:{output:'DP-2'}});
  assert.equal(window.id,id);
  assert.equal(window.output,'DP-2');
  assert.equal(window.isActive,true);
  assert.equal(window.tabHidden,true);
  assert.equal(window.tabIndex,2);
});
test('live output snapshots distinguish unknown HDR and adaptive sync from inactive states', () => {
  const [active, unknown] = snapshots.outputs([
    {name:'DP.2', make:'Maker', model:'Panel', hdr_active:true, adaptive_sync:false,
      modes:[{width:1920, height:1080, preferred:true}, {width:2560, height:1440, current:true, refresh_mhz:59940}]},
    {name:'DP.3', hdr_active:'false', adaptive_sync:null}
  ]);
  assert.equal(active.make,'Maker');
  assert.equal(active.model,'Panel');
  assert.equal(active.width,2560);
  assert.equal(active.refresh,59.94);
  assert.equal(active.hdrActive,true);
  assert.equal(active.adaptiveSync,false);
  assert.equal(unknown.hdrActive,undefined);
  assert.equal(unknown.adaptiveSync,undefined);
});
