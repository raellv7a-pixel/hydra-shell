import {readFileSync} from 'node:fs';
import vm from 'node:vm';
import assert from 'node:assert/strict';
import {test} from 'node:test';

const motion = vm.createContext({});
vm.runInContext(readFileSync(new URL('./UmbrielMotion.js', import.meta.url), 'utf8').replace(/^\.pragma library\s*/, ''), motion);

test('overview workspace timing inherits the global curve independently of the overview curve', () => {
  const defaults = motion.eventSummary({}, 'overview');
  assert.equal(defaults.workspaceCurve, 'spring:1,1000');
  assert.notEqual(defaults.workspaceCurve, defaults.curve);
  const animation = { curve: 'linear', overview: { curve: 'easein' } };
  assert.equal(motion.eventSummary({ animation }, 'overview').workspaceCurve, 'linear');
  animation.overview.workspace_curve = 'easeout';
  const own = motion.eventSummary({ animation }, 'overview');
  assert.equal(own.workspaceCurve, 'easeout');
  assert.deepEqual([...own.timingOwn], ['curve', 'workspace_curve']);
});

test('window overrides have no workspace summary or workspace reset target', () => {
  const animation = { curve: 'linear', windows_in: { curve: 'easeout', workspace_curve: 'easein' } };
  const summary = motion.eventSummary({ animation }, 'windows_in');
  assert.equal(summary.workspaceCurve, '');
  assert.deepEqual([...summary.timingOwn], ['curve']);
});

function cubicY(t, y1, y2) {
  const inv = 1 - t;
  return 3 * inv * inv * t * y1 + 3 * inv * t * t * y2 + t * t * t;
}

function cubicExtrema(y1, y2) {
  const a = 3 * (1 + 3 * y1 - 3 * y2);
  const b = 6 * (y2 - 2 * y1);
  const c = 3 * y1;
  const values = [cubicY(0, y1, y2), cubicY(1, y1, y2)];
  if (Math.abs(a) > 1e-12) {
    const disc = b * b - 4 * a * c;
    if (disc >= 0) {
      const root = Math.sqrt(disc);
      for (const t of [(-b - root) / (2 * a), (-b + root) / (2 * a)]) {
        if (t > 0 && t < 1)
          values.push(cubicY(t, y1, y2));
      }
    }
  } else if (Math.abs(b) > 1e-12) {
    const t = -c / b;
    if (t > 0 && t < 1)
      values.push(cubicY(t, y1, y2));
  }
  return {min: Math.min(...values), max: Math.max(...values)};
}

function sampleExtrema(samples) {
  let min = Infinity;
  let max = -Infinity;
  for (const sample of samples) {
    min = Math.min(min, sample.y);
    max = Math.max(max, sample.y);
  }
  return {min: min, max: max};
}

test('bezierSamples follows actual cubic extrema instead of control handles', () => {
  const samples = motion.bezierSamples([1 / 3, 3, 2 / 3, 3], 80);
  const extrema = cubicExtrema(3, 3);
  assert.ok(extrema.max > 2.39 && extrema.max < 2.5);
  for (let index = 0; index < samples.length; ++index) {
    const t = index / (samples.length - 1);
    assert.ok(Math.abs(samples[index].x - t) < 1e-12);
    assert.ok(Math.abs(samples[index].y - cubicY(t, 3, 3)) < 1e-9);
  }
  const sampled = sampleExtrema(samples);
  assert.ok(Math.abs(sampled.max - extrema.max) < 0.01);
  assert.ok(Math.abs(sampled.min - extrema.min) < 0.01);
});

test('bezierSamples does not flat-clip overshoot at the old preview bounds', () => {
  const high = motion.bezierSamples([1 / 3, 5, 2 / 3, 5], 80);
  const highExtrema = cubicExtrema(5, 5);
  assert.ok(highExtrema.max > 2.5);
  assert.ok(Math.abs(sampleExtrema(high).max - highExtrema.max) < 0.01);

  const low = motion.bezierSamples([1 / 3, -3, 2 / 3, -3], 80);
  const lowExtrema = cubicExtrema(-3, -3);
  assert.ok(lowExtrema.min < -1.5);
  assert.ok(Math.abs(sampleExtrema(low).min - lowExtrema.min) < 0.01);
});
