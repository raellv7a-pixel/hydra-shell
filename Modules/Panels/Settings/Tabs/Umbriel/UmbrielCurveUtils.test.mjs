import {readFileSync} from 'node:fs';
import vm from 'node:vm';
import assert from 'node:assert/strict';
import {test} from 'node:test';

const curve = vm.createContext({});
vm.runInContext(readFileSync(new URL('./UmbrielCurveUtils.js', import.meta.url), 'utf8').replace(/^\.pragma library\s*/, ''), curve);

test('quantize handles exponential tiny decimals and preserves decimal rounding', () => {
  assert.equal(curve.quantize(1e-7, 3), 0);
  assert.equal(Object.is(curve.quantize(-1e-7, 3), 0), true);
  assert.equal(curve.quantize(1e-7, 9), 1e-7);
  assert.equal(curve.quantize(1.005, 2), 1.01);
  assert.equal(curve.quantize(0.0005, 3), 0.001);
  assert.equal(curve.quantize(-0.0006, 3), -0.001);
  assert.equal(curve.quantize(123.4567, 3), 123.457);
  assert.equal(curve.quantize(1e-7, 0), 0);
  assert.equal(curve.quantize(NaN, 3), 0);
});

test('large finite Bézier coordinates remain comparable and serializable', () => {
  for (const y of [1e20, -1e21, Number.MAX_VALUE]) {
    assert.equal(curve.quantize(y, 3), y);
    assert.equal(Number(curve.formatFixed(y, 3, '.')), y);
    const values = [0, y, 1, 1];
    assert.ok(curve.sameBezier(values, values));
  }
});

test('opposite decimal marks distinguish subunits from thousands', () => {
  for (const [point, group] of [['.', ','], [',', '.']]) {
    const parse = text => Number(curve.normalizeNumberText(text, point, group));
    assert.equal(parse(`0${group}001`), 0.001);
    assert.equal(parse(`-0${group}125`), -0.125);
    assert.equal(parse(`1${group}000`), 1000);
    assert.equal(parse(`1${group}000${point}5`), 1000.5);
  }
});

test('percent entry shifts decimal digits without rounding to display precision', () => {
  assert.equal(curve.shiftDecimal(0.12345678, 2), 12.345678);
  assert.equal(curve.shiftDecimal('12.345678', -2), 0.12345678);
  assert.equal(curve.shiftDecimal('1.23e-7', -2), 1.23e-9);
});

test('formatFixed shows zero instead of a blank field for sub-resolution decimals', () => {
  assert.equal(curve.formatFixed(1e-7, 3, '.'), '0.000');
  assert.equal(curve.formatFixed(1e-7, 3, ','), '0,000');
});
