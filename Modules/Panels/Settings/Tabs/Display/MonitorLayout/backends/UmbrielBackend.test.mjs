import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import vm from 'node:vm';
import { fileURLToPath } from 'node:url';
import path from 'node:path';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const geometrySource = fs.readFileSync(
  path.join(__dirname, '..', 'MonitorGeometry.js'), 'utf8'
).replace(/^\.pragma\s+library\s*;?/m, '');
const geometrySandbox = { module: { exports: {} }, exports: {}, console, Math, Number, parseInt, parseFloat, Array, Object, String, Boolean, isFinite };
vm.createContext(geometrySandbox);
vm.runInContext(geometrySource, geometrySandbox);
const mg = geometrySandbox.module.exports;

const backendSource = fs.readFileSync(
  path.join(__dirname, 'UmbrielBackend.js'), 'utf8'
).replace(/^\.pragma\s+library\s*;?/m, '').replace(/^\.import\s+.*$/m, '');
const backendSandbox = { MonitorGeometry: mg };
vm.createContext(backendSandbox);
vm.runInContext(backendSource, backendSandbox);
const parseOutputs = text => vm.runInContext('parseOutputs', backendSandbox)(text);
const mismatchDetails = (expected, actual) => JSON.parse(JSON.stringify(
  vm.runInContext('mismatchDetails', backendSandbox)(expected, actual)
));

function rawOutputs(scale = 1.0, extra = {}) {
  return JSON.stringify([
    {
      name: 'WL-1', enabled: true, scale: 1.0, transform: 'normal',
      position: { x: 0, y: 0 },
      modes: [{ current: true, width: 1788, height: 948, refresh_mhz: 0 }]
    },
    {
      name: 'HYDRA-UX', enabled: true, scale, transform: 'normal',
      position: { x: 1788, y: 0 },
      modes: [{ current: true, width: 1920, height: 1080, refresh_mhz: 60000 }],
      ...extra
    }
  ]);
}

function draftAtScale(scale) {
  const parsed = parseOutputs(rawOutputs(scale)).outputs;
  return parsed;
}

describe('UmbrielBackend - verification diagnostics', () => {
  it('matches normalized transforms and reports no details for equal layouts', () => {
    const expected = draftAtScale(1.25);
    const actual = parseOutputs(rawOutputs(1.25)).outputs;
    expected[1].transform = 'normal';
    assert.deepStrictEqual(mismatchDetails(expected, actual), []);
  });

  it('reports scale, mode, position and orientation values', () => {
    const expected = draftAtScale(1.25);
    const actual = parseOutputs(rawOutputs(1.0)).outputs;
    assert.deepStrictEqual(mismatchDetails(expected, actual), [
      { output: 'HYDRA-UX', field: 'scale', expected: '1.25', actual: '1' }
    ]);

    actual[1].width = 2560;
    actual[1].height = 1440;
    actual[1].refresh = 59.94;
    actual[1].x = 1900;
    actual[1].transform = '90';
    const fields = mismatchDetails(expected, actual).map(detail => detail.field);
    assert.deepStrictEqual(fields, ['mode', 'scale', 'position', 'transform']);
    const details = mismatchDetails(expected, actual);
    assert.deepStrictEqual(details[0], {
      output: 'HYDRA-UX', field: 'mode', expected: '1920x1080@60Hz', actual: '2560x1440@59.94Hz'
    });
    assert.deepStrictEqual(details[2], {
      output: 'HYDRA-UX', field: 'position', expected: '1788, 0', actual: '1900, 0'
    });
    assert.deepStrictEqual(details[3], {
      output: 'HYDRA-UX', field: 'transform', expected: 'normal', actual: '90'
    });
  });

  it('reports missing, extra and disabled outputs consistently with layoutsMatch', () => {
    const expected = draftAtScale(1.25);
    const missing = parseOutputs(rawOutputs(1.25)).outputs.slice(0, 1);
    assert.deepStrictEqual(mismatchDetails(expected, missing)[0], {
      output: 'HYDRA-UX', field: 'missing', expected: '', actual: ''
    });
    assert.strictEqual(mg.layoutsMatch(expected, missing), false);

    const extra = parseOutputs(rawOutputs(1.25)).outputs.concat([{
      outputId: 'DP-9', name: 'DP-9', active: true, width: 1280, height: 720,
      refresh: 60, scale: 1, x: 0, y: 950, transform: '0'
    }]);
    assert.deepStrictEqual(mismatchDetails(expected, extra)[0], {
      output: 'DP-9', field: 'extra', expected: '', actual: ''
    });
    assert.strictEqual(mg.layoutsMatch(expected, extra), false);

    const disabled = parseOutputs(rawOutputs(1.25)).outputs;
    disabled[1].active = false;
    disabled[1].disabled = true;
    const disabledExpected = draftAtScale(1.25);
    disabledExpected[1].active = false;
    disabledExpected[1].disabled = true;
    assert.deepStrictEqual(mismatchDetails(disabledExpected, disabled), []);
    assert.strictEqual(mg.layoutsMatch(disabledExpected, disabled), true);
  });
});
