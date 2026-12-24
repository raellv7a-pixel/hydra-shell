import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import vm from 'node:vm';
import { fileURLToPath } from 'node:url';
import path from 'node:path';

// Load pure MonitorGeometry source stripping QML .pragma library directive
const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const sourcePath = path.join(__dirname, 'MonitorGeometry.js');
const source = fs.readFileSync(sourcePath, 'utf8').replace(/^\.pragma\s+library\s*;?/m, '');

const sandbox = {
  module: { exports: {} },
  exports: {},
  console,
  Math,
  Number,
  parseInt,
  parseFloat,
  Array,
  Object,
  String,
  Boolean
};
vm.createContext(sandbox);
vm.runInContext(source, sandbox);
const mg = sandbox.module.exports;
const toPlain = value => JSON.parse(JSON.stringify(value));
const backendSource = fs.readFileSync(
  path.join(__dirname, 'backends', 'UmbrielBackend.js'),
  'utf8'
).replace(/^\.pragma\s+library\s*;?/m, '').replace(/^\.import\s+.*$/m, '');
const backendSandbox = { MonitorGeometry: mg };
vm.createContext(backendSandbox);
vm.runInContext(backendSource, backendSandbox);

describe('MonitorGeometry - Logical Footprint & Transforms', () => {
  it('detects quarter-turn transforms (1, 3, 5, 7)', () => {
    assert.strictEqual(mg.isQuarterTurn(0), false);
    assert.strictEqual(mg.isQuarterTurn(1), true);
    assert.strictEqual(mg.isQuarterTurn(2), false);
    assert.strictEqual(mg.isQuarterTurn(3), true);
    assert.strictEqual(mg.isQuarterTurn(4), false);
    assert.strictEqual(mg.isQuarterTurn(5), true);
    assert.strictEqual(mg.isQuarterTurn(6), false);
    assert.strictEqual(mg.isQuarterTurn(7), true);
    assert.strictEqual(mg.isQuarterTurn('90'), true);
    assert.strictEqual(mg.isQuarterTurn('flipped-90'), true);
    assert.strictEqual(mg.isQuarterTurn('normal'), false);
  });

  it('computes logical footprint with standard orientation and scaling', () => {
    const s1 = mg.computeLogicalSize(1920, 1080, 1.0, 0);
    assert.deepStrictEqual(toPlain(s1), { width: 1920, height: 1080 });

    const s2 = mg.computeLogicalSize(1920, 1080, 1.25, 0);
    assert.deepStrictEqual(toPlain(s2), { width: 1536, height: 864 });

    const s3 = mg.computeLogicalSize(3840, 2160, 2.0, 0);
    assert.deepStrictEqual(toPlain(s3), { width: 1920, height: 1080 });
  });

  it('does not invent a logical footprint when physical geometry is invalid', () => {
    assert.deepStrictEqual(toPlain(mg.computeLogicalSize(0, 1080, 1, 0)), { width: 0, height: 0 });
    assert.deepStrictEqual(toPlain(mg.computeLogicalSize(undefined, undefined, 1, 0)), { width: 0, height: 0 });
  });

  it('swaps width and height on quarter-turn transforms (90 and 270 degrees)', () => {
    const turned90 = mg.computeLogicalSize(1920, 1080, 1.0, 1);
    assert.deepStrictEqual(toPlain(turned90), { width: 1080, height: 1920 });

    const turned270Scaled = mg.computeLogicalSize(1920, 1080, 1.5, 3);
    assert.deepStrictEqual(toPlain(turned270Scaled), { width: 720, height: 1280 });

    const flipped90 = mg.computeLogicalSize(2560, 1440, 1.0, 5);
    assert.deepStrictEqual(toPlain(flipped90), { width: 1440, height: 2560 });
  });
});

describe('MonitorGeometry - Stable Canvas Viewport', () => {
  const monA = { outputId: 'DP-1', name: 'DP-1', x: 0, y: 0, width: 1920, height: 1080, scale: 1, transform: 0 };
  const fit = outputs => mg.fitViewport(mg.computeSceneBounds(outputs), 1000, 400, 20, 0.02, 0.25, 0.72);

  it('fits enabled logical rectangles including negative coordinates, not disabled outliers', () => {
    const outputs = [
      monA,
      { ...monA, outputId: 'DP-2', x: -1920, y: -100 },
      { ...monA, outputId: 'DP-3', x: 50000, active: false },
      { ...monA, outputId: 'DP-4', y: 50000, disabled: true }
    ];
    assert.deepStrictEqual(toPlain(mg.computeSceneBounds(outputs)), {
      minX: -1920, minY: -100, maxX: 1920, maxY: 1080, width: 3840, height: 1180
    });
  });

  it('fits side-by-side equal displays with padding and one shared scale', () => {
    const viewport = fit([monA, { ...monA, outputId: 'DP-2', x: 1920 }]);
    assert.ok(Math.abs(viewport.scale - 0.18) < 1e-12);
    assert.ok(Math.abs(viewport.offsetX - 154.4) < 1e-9);
    assert.ok(Math.abs(viewport.offsetY - 102.8) < 1e-9);
    assert.ok(Math.abs(mg.getRect(monA).width * viewport.scale - 345.6) < 1e-9);
  });

  it('caps zoom for tiny or overlapping layouts and retains a finite scale before layout', () => {
    const overlap = [monA, { ...monA, outputId: 'DP-2' }];
    const viewport = mg.fitViewport(mg.computeSceneBounds(overlap), 1600, 900, 20, 0.02, 0.25, 0.72);
    assert.strictEqual(viewport.scale, 0.25);
    const tiny = mg.fitViewport({ width: 100, height: 100 }, 1000, 400, 20, 0.02, 0.25, 0.72);
    assert.strictEqual(tiny.scale, 0.25);
    const unlaid = mg.fitViewport(mg.computeSceneBounds([]), 0, 0, 20, 0.02, 0.25, 0.72);
    assert.strictEqual(unlaid.scale, 0.02);
    assert.strictEqual(unlaid.offsetX, 20);
    assert.strictEqual(unlaid.offsetY, 20);
  });

  it('limits zoom-out for distant displays instead of collapsing tiles to zero size', () => {
    const viewport = fit([monA, { ...monA, outputId: 'DP-2', x: 100000 }]);
    assert.strictEqual(viewport.scale, 0.02);
  });

  it('uses the same footprint for 1080p@1x and 4K@2x, including rotated geometry', () => {
    const hidpi = { ...monA, outputId: 'DP-2', x: 1920, width: 3840, height: 2160, scale: 2 };
    assert.deepStrictEqual(toPlain(mg.computeSceneBounds([monA, hidpi])),
      { minX: 0, minY: 0, maxX: 3840, maxY: 1080, width: 3840, height: 1080 });
    assert.strictEqual(mg.getRect(hidpi).width, mg.getRect(monA).width);
    assert.strictEqual(mg.getRect(hidpi).height, mg.getRect(monA).height);
    const fractional = mg.getRect({ ...hidpi, width: 2560, height: 1440, scale: 1.25 });
    assert.strictEqual(fractional.width, 2048);
    assert.strictEqual(fractional.height, 1152);
    const rotated = mg.getRect({ ...monA, transform: '90' });
    assert.strictEqual(rotated.width, 1080);
    assert.strictEqual(rotated.height, 1920);
    const rotatedHidpi = mg.getRect({ ...hidpi, transform: '90' });
    assert.strictEqual(rotatedHidpi.width, rotated.width);
    assert.strictEqual(rotatedHidpi.height, rotated.height);
  });
});

describe('MonitorGeometry - Framing, Zoom and Pan', () => {
  it('clamps zoom to the requested range and recovers invalid values', () => {
    assert.strictEqual(mg.clampZoom(4, 0.5, 4), 4);
    assert.strictEqual(mg.clampZoom(0.1, 0.5, 4), 0.5);
    assert.strictEqual(mg.clampZoom('bad', 0.5, 4), 1);
    assert.strictEqual(mg.clampZoom(NaN, 0.5, 4), 1);
    assert.strictEqual(mg.clampZoom(2, 0, 2), 2);
  });

  it('zooms around an anchor without moving the layout point under it', () => {
    const base = { scale: 0.2, offsetX: 100, offsetY: 40 };
    const next = mg.zoomViewport(base, 1, 0, 0, 2, 300, 200, 0.5, 4);
    assert.strictEqual(next.zoomFactor, 2);
    assert.ok(Math.abs(next.panX - (-200)) < 1e-9);
    assert.ok(Math.abs(next.panY - (-160)) < 1e-9);
    const scale = base.scale * next.zoomFactor;
    assert.ok(Math.abs(base.offsetX + next.panX + ((300 - (base.offsetX + 0)) / (base.scale * 1)) * scale - 300) < 1e-9);
    assert.ok(Math.abs(base.offsetY + next.panY + ((200 - (base.offsetY + 0)) / (base.scale * 1)) * scale - 200) < 1e-9);
  });

  it('keeps the current pan when zoom does not change or gets clamped to the same limit', () => {
    const base = { scale: 0.25, offsetX: 10, offsetY: 20 };
    const unchanged = mg.zoomViewport(base, 2, 15, -25, 2, 200, 150, 0.5, 4);
    assert.deepStrictEqual(toPlain(unchanged), { zoomFactor: 2, panX: 15, panY: -25 });
    const limited = mg.zoomViewport(base, 2, 15, -25, 9, 200, 150, 0.5, 4);
    assert.strictEqual(limited.zoomFactor, 4);
    assert.notStrictEqual(limited.panX, 15);
  });

  it('clamps panning so the scene stays reachable inside the viewport', () => {
    const max = mg.clampPan(9999, -9999, 400, 300, 800, 500, 24);
    assert.deepStrictEqual(toPlain(max), { offsetX: 776, offsetY: -276 });
    const min = mg.clampPan(-9999, 9999, 400, 300, 800, 500, 24);
    assert.deepStrictEqual(toPlain(min), { offsetX: -376, offsetY: 476 });
    const free = mg.clampPan(200, 100, 400, 300, 800, 500, 24);
    assert.deepStrictEqual(toPlain(free), { offsetX: 200, offsetY: 100 });
  });

  it('keeps the clamp finite for empty scenes and tiny viewports', () => {
    const empty = mg.clampPan(1000, 1000, 0, 0, 800, 500, 24);
    assert.deepStrictEqual(toPlain(empty), { offsetX: 800, offsetY: 500 });
    const tinyViewport = mg.clampPan(1000, -1000, 400, 300, 10, 10, 24);
    assert.deepStrictEqual(toPlain(tinyViewport), { offsetX: 5, offsetY: -295 });
  });
});

describe('MonitorGeometry - Layout Overlap Feedback', () => {
  const base = { outputId: 'DP-1', name: 'DP-1', x: 0, y: 0, width: 1920, height: 1080, scale: 1, transform: 0 };

  it('reports independent enabled outputs that overlap in the layout', () => {
    const pairs = mg.findOverlaps([base, { ...base, outputId: 'DP-2', name: 'DP-2', x: 1000, y: 200 }]);
    assert.deepStrictEqual(toPlain(pairs), [{ a: 'DP-1', b: 'DP-2', aName: 'DP-1', bName: 'DP-2' }]);
  });

  it('ignores edge-touching outputs, disabled outputs and mirrored duplicates', () => {
    const outputs = [
      base,
      { ...base, outputId: 'DP-2', name: 'DP-2', x: 1920 },
      { ...base, outputId: 'DP-3', name: 'DP-3', disabled: true },
      { ...base, outputId: 'DP-4', name: 'DP-4', x: 10, active: false },
      { ...base, outputId: 'DP-5', name: 'DP-5', x: 20, mirror: 'DP-1' }
    ];
    assert.deepStrictEqual(toPlain(mg.findOverlaps(outputs)), []);
  });
});

describe('MonitorGeometry - Captured Logical Drag', () => {
  it('converts every pointer position from its captured origin and scale without accumulating deltas', () => {
    const start = { x: 1920, y: -100, mouseX: 500, mouseY: 200, scale: 0.2 };
    assert.deepStrictEqual(toPlain(mg.dragPosition(start, 400, 210)), { x: 1420, y: -50 });
    assert.deepStrictEqual(toPlain(mg.dragPosition(start, 120, 250)), { x: 20, y: 150 });
    assert.deepStrictEqual(toPlain(mg.dragPosition(start, 500, 200)), { x: 1920, y: -100 });
    assert.deepStrictEqual(start, { x: 1920, y: -100, mouseX: 500, mouseY: 200, scale: 0.2 });
  });

  it('keeps drag conversion independent of overlap auto-fit and snaps HiDPI edges logically', () => {
    const monA = { outputId: 'DP-1', x: 0, y: 0, width: 1920, height: 1080, scale: 1, transform: 0 };
    const monB = { ...monA, outputId: 'DP-2', x: 1920, width: 3840, height: 2160, scale: 2 };
    const start = { x: monB.x, y: monB.y, mouseX: 500, mouseY: 200, scale: 0.18 };
    const position = mg.dragPosition(start, 501.8, 201.8);
    const snapped = mg.snapToNearestEdge({ ...monB, ...position }, [monA], 32);
    assert.strictEqual(snapped.x, 1920);
    assert.strictEqual(snapped.y, 0);
    const overlapPosition = mg.dragPosition(start, 327.2, 200);
    assert.strictEqual(overlapPosition.x, 960);
    const overlappingBounds = mg.computeSceneBounds([monA, { ...monB, ...overlapPosition }]);
    assert.ok(mg.fitViewport(overlappingBounds, 1000, 400, 20, 0.02, 0.25, 0.72).scale > start.scale);
    assert.strictEqual(mg.dragPosition(start, 327.2, 200).x, 960);
  });
});

describe('MonitorGeometry - Output Selection and Overlap', () => {
  const monA = { name: 'DP-1', isPrimary: true, focused: false, x: 0, y: 0, width: 1920, height: 1080, scale: 1, transform: 0 };
  const monB = { ...monA, name: 'DP-2', isPrimary: false, focused: true, x: 1920 };

  it('selects stable names, including the principal output, independent of array order and session focus', () => {
    for (const outputs of [[monA, monB], [monB, monA]]) {
      assert.strictEqual(mg.outputAtPoint(outputs, 100, 100, 'DP-2'), 'DP-1');
      assert.strictEqual(mg.outputAtPoint(outputs, 2000, 100, 'DP-1'), 'DP-2');
      assert.strictEqual(mg.outputAtPoint(outputs, 5000, 100, 'DP-1'), '');
      assert.strictEqual(mg.outputAtPoint(outputs, 1920, 100, 'DP-1'), 'DP-2');
    }
  });

  it('cycles partially and completely overlapping outputs instead of trapping selection on the top tile', () => {
    for (const x of [0, 960]) {
      const outputs = [monA, { ...monB, x }];
      assert.strictEqual(mg.outputAtPoint(outputs, 1000, 100, 'DP-1'), 'DP-2');
      assert.strictEqual(mg.outputAtPoint(outputs, 1000, 100, 'DP-2'), 'DP-1');
      assert.strictEqual(mg.outputAtPoint(outputs, 1000, 100, ''), 'DP-2');
    }
  });

  it('hit-tests logical HiDPI and rotated extents rather than physical mode dimensions', () => {
    const outputs = [monA, { ...monB, width: 3840, height: 2160, scale: 2, transform: '90' }];
    assert.strictEqual(mg.outputAtPoint(outputs, 2500, 1500, ''), 'DP-2');
    assert.strictEqual(mg.outputAtPoint(outputs, 3100, 100, ''), '');
  });
});

describe('MonitorGeometry - Resolution-Aware Scale Ladder', () => {
  it('offers only decimal scales with exact logical-pixel dimensions', () => {
    const cases = [
      { width: 3840, height: 2160, transform: 0, required: [1.0, 1.25, 1.5, 2.0, 2.5, 3.0], max: 3.0 },
      { width: 2560, height: 1440, transform: 0, required: [1.0, 1.25, 1.6, 2.0], max: 2.0 },
      { width: 1920, height: 1080, transform: 0, required: [0.8, 1.0, 1.25, 1.5], max: 1.5 },
      { width: 1280, height: 720, transform: 0, required: [0.8, 1.0, 1.25], max: 1.25 }
    ];

    for (const item of cases) {
      const ladder = mg.getScaleLadder(item.width, item.height, item.transform);
      for (const scale of item.required) assert.ok(ladder.includes(scale), `${item.width}x${item.height} includes ${scale}`);
      for (const scale of ladder) {
        assert.ok(scale <= item.max);
        assert.ok(Number.isInteger(item.width / scale), `${item.width}/${scale} is integral`);
        assert.ok(Number.isInteger(item.height / scale), `${item.height}/${scale} is integral`);
      }
    }

    assert.ok(!mg.getScaleLadder(1920, 1080, 0).includes(0.9));
    assert.deepStrictEqual(mg.getScaleLadder(1920, 1080, 1), mg.getScaleLadder(1920, 1080, 0));
    assert.deepStrictEqual(toPlain(mg.getScaleLadder(0, 1080, 0)), [1.0]);
  });

  it('coerces scales to the nearest available discrete step', () => {
    const ladder = mg.getScaleLadder(1920, 1080, 0);
    assert.strictEqual(mg.coerceScale(1.21, ladder), 1.2);
    assert.strictEqual(mg.coerceScale(1.48, ladder), 1.5);
    assert.strictEqual(mg.coerceScale(0.9, ladder), 0.96);
  });
});

describe('MonitorGeometry - Snapping & Overlap', () => {
  const monA = { outputId: 'DP-1', x: 0, y: 0, width: 1920, height: 1080, scale: 1, transform: 0 };

  it('snaps right edge of active to left edge of target when overlapping vertically', () => {
    // monB is placed near left edge of monA (x: -1910, y: 100) -> should snap to x: -1920, y: 100
    const monB = { outputId: 'DP-2', x: -1910, y: 100, width: 1920, height: 1080, scale: 1, transform: 0 };
    const res = mg.snapToNearestEdge(monB, [monA], 32);
    assert.strictEqual(res.snapped, true);
    assert.strictEqual(res.x, -1920);
  });

  it('snaps left edge of active to right edge of target when overlapping vertically', () => {
    // monB placed near right edge of monA (x: 1930, y: 200) -> should snap to x: 1920
    const monB = { outputId: 'DP-2', x: 1930, y: 200, width: 1920, height: 1080, scale: 1, transform: 0 };
    const res = mg.snapToNearestEdge(monB, [monA], 32);
    assert.strictEqual(res.snapped, true);
    assert.strictEqual(res.x, 1920);
  });

  it('does NOT snap horizontally when there is no vertical overlap', () => {
    // monB is below monA vertically (y: 1200 > 1080), so no vertical overlap
    const monB = { outputId: 'DP-2', x: 1930, y: 1200, width: 1920, height: 1080, scale: 1, transform: 0 };
    const res = mg.snapToNearestEdge(monB, [monA], 32);
    assert.strictEqual(res.snapped, false);
    assert.strictEqual(res.x, 1930);
  });

  it('snaps top edge of active to bottom edge of target when overlapping horizontally', () => {
    // monB placed below monA near y: 1090 with horizontal overlap at x: 200
    const monB = { outputId: 'DP-2', x: 200, y: 1090, width: 1920, height: 1080, scale: 1, transform: 0 };
    const res = mg.snapToNearestEdge(monB, [monA], 32);
    assert.strictEqual(res.snapped, true);
    assert.strictEqual(res.y, 1080);
  });

  it('aligns tops when adjacent and near equal Y', () => {
    // monB placed at x: 1920, y: 10 (within 32px of y: 0)
    const monB = { outputId: 'DP-2', x: 1925, y: 10, width: 1920, height: 1080, scale: 1, transform: 0 };
    const res = mg.snapToNearestEdge(monB, [monA], 32);
    assert.strictEqual(res.snapped, true);
    assert.strictEqual(res.x, 1920);
    assert.strictEqual(res.y, 0);
  });
});

describe('MonitorGeometry - Touches & Flush Attachment', () => {
  const monA = { outputId: 'DP-1', x: 0, y: 0, width: 1920, height: 1080, scale: 1, transform: 0 };

  it('correctly identifies touching vs separated monitors', () => {
    const touching = { outputId: 'DP-2', x: 1920, y: 0, width: 1920, height: 1080, scale: 1, transform: 0 };
    assert.strictEqual(mg.touches(mg.getRect(monA), mg.getRect(touching)), true);
    assert.strictEqual(mg.touchesAny(touching, [monA]), true);

    const separated = { outputId: 'DP-2', x: 1930, y: 0, width: 1920, height: 1080, scale: 1, transform: 0 };
    assert.strictEqual(mg.touches(mg.getRect(monA), mg.getRect(separated)), false);
    assert.strictEqual(mg.touchesAny(separated, [monA]), false);
  });

  it('attaches a far-dropped monitor flush to the nearest edge', () => {
    const far = { outputId: 'DP-2', x: 5000, y: 200, width: 1920, height: 1080, scale: 1, transform: 0 };
    const attached = mg.attachFlush(far, [monA]);
    // Nearest edge for (5000, 200) is the right edge of monA (x: 1920)
    assert.strictEqual(attached.x, 1920);
    assert.strictEqual(mg.touches(mg.getRect(monA), { ...far, x: attached.x, y: attached.y }), true);
  });

  it('preserves position if monitor is already touching', () => {
    const touching = { outputId: 'DP-2', x: 1920, y: 100, width: 1920, height: 1080, scale: 1, transform: 0 };
    const res = mg.attachFlush(touching, [monA]);
    assert.strictEqual(res.x, 1920);
    assert.strictEqual(res.y, 100);
  });
});

describe('MonitorGeometry - Tidy Gaps', () => {
  it('closes small unintentional gaps between monitors', () => {
    const list = [
      { outputId: 'DP-1', x: 0, y: 0, width: 1920, height: 1080, scale: 1, transform: 0 },
      { outputId: 'DP-2', x: 1930, y: 0, width: 1920, height: 1080, scale: 1, transform: 0 } // 10px gap
    ];
    const tidied = mg.tidyGaps(list, 20);
    assert.strictEqual(tidied[1].x, 1920);
  });
  it('does not move disabled outputs while closing active-monitor gaps', () => {
    const list = [
      { outputId: 'DP-1', active: true, x: 0, y: 0, width: 1920, height: 1080, scale: 1, transform: 0 },
      { outputId: 'DP-2', active: true, x: 1930, y: 0, width: 1920, height: 1080, scale: 1, transform: 0 },
      { outputId: 'DP-3', active: false, x: 5000, y: 0, width: 1920, height: 1080, scale: 1, transform: 0 }
    ];
    const tidied = mg.tidyGaps(list, 20);
    assert.strictEqual(tidied[1].x, 1920);
    assert.strictEqual(tidied[2].x, 5000);
  });

  it('does not alter monitors separated by intentional large gaps', () => {
    const list = [
      { outputId: 'DP-1', x: 0, y: 0, width: 1920, height: 1080, scale: 1, transform: 0 },
      { outputId: 'DP-2', x: 2200, y: 0, width: 1920, height: 1080, scale: 1, transform: 0 } // 280px gap
    ];
    const tidied = mg.tidyGaps(list, 20);
    assert.strictEqual(tidied[1].x, 2200);
  });
});

describe('MonitorGeometry - Primary Derivation & Rebase', () => {
  it('rebases layout so chosen primary is at (0, 0) preserving relative offsets', () => {
    const outputs = [
      { outputId: 'DP-1', name: 'DP-1', x: 0, y: 0, logicalWidth: 1920, logicalHeight: 1080 },
      { outputId: 'DP-2', name: 'DP-2', x: 1920, y: 0, logicalWidth: 1920, logicalHeight: 1080 }
    ];

    // Designate DP-2 as primary
    const rebased = mg.rebaseToPrimary(outputs, 'DP-2');
    assert.strictEqual(rebased[1].x, 0);
    assert.strictEqual(rebased[1].y, 0);
    assert.strictEqual(rebased[1].isPrimary, true);

    // DP-1 should be shifted to -1920, relative distance is exactly 1920
    assert.strictEqual(rebased[0].x, -1920);
    assert.strictEqual(rebased[0].y, 0);
    assert.strictEqual(rebased[0].isPrimary, false);
  });
});

describe('MonitorGeometry - Live Geometry & Apply Readback', () => {
  it('derives rectangles from physical mode data instead of stale cached logical sizes', () => {
    const rect = mg.getRect({
      outputId: 'DP-1',
      x: 0,
      y: 0,
      width: 1920,
      height: 1080,
      scale: 2,
      transform: 1,
      logicalWidth: 9999,
      logicalHeight: 9999
    });
    assert.strictEqual(rect.width, 540);
    assert.strictEqual(rect.height, 960);
  });

  it('accepts readback only when every active output matches the requested mode and placement', () => {
    const wanted = {
      outputId: 'DP-1',
      active: true,
      width: 1920,
      height: 1080,
      refresh: 144,
      scale: 1.25,
      transform: 0,
      x: 0,
      y: 0
    };
    const actual = { ...wanted, transform: '0', logicalWidth: 1536, logicalHeight: 864 };

    assert.strictEqual(mg.layoutsMatch([wanted], [actual]), true);
    assert.strictEqual(mg.layoutsMatch([{ ...wanted, transform: 'normal' }], [actual]), true);
    assert.strictEqual(mg.layoutsMatch([{ ...wanted, transform: '90' }], [actual]), false);
    assert.strictEqual(mg.layoutsMatch([wanted], [{ ...actual, width: 2560 }]), false);
    assert.strictEqual(mg.layoutsMatch([wanted], [{ ...actual, refresh: 60 }]), false);
    assert.strictEqual(mg.layoutsMatch([wanted], [{ ...actual, x: 24 }]), false);
    assert.strictEqual(mg.layoutsMatch([wanted], []), false);
    assert.strictEqual(mg.layoutsMatch([wanted, { outputId: 'DP-2', active: false }], [actual]), true);
    assert.strictEqual(mg.layoutsMatch([wanted], [{ ...actual, mirror: 'DP-2' }]), false);
    const mirrorWanted = { outputId: 'DP-2', active: true, mirror: 'DP-1' };
    assert.strictEqual(mg.layoutsMatch([mirrorWanted], [{ outputId: 'DP-2', mirror: 'DP-1' }]), true);
    assert.strictEqual(mg.layoutsMatch([mirrorWanted], [{ outputId: 'DP-2', mirror: 'DP-3' }]), false);
  });

});
describe('Umbriel monitor normalization', () => {
  it('preserves native scales, refresh and transformed geometry across monitors', () => {
    const parsed = backendSandbox.parseOutputs(JSON.stringify([{
      name: 'DP-1', enabled: true, position: { x: -864, y: 0 },
      scale: 1.25, transform: '90',
      modes: [{ width: 1920, height: 1080, refresh_mhz: 59940, current: true, preferred: true }]
    }, {
      name: 'DP-2', enabled: true, position: { x: 0, y: 0 },
      scale: 1.5, transform: 'normal',
      modes: [{ width: 1920, height: 1080, refresh_mhz: 60000, current: true }]
    }]));
    assert.strictEqual(parsed.error, undefined);
    assert.strictEqual(parsed.outputs[0].logicalWidth, 864);
    assert.strictEqual(parsed.outputs[0].logicalHeight, 1536);
    assert.strictEqual(parsed.outputs[0].modeId, '1920x1080@59.94');
    assert.strictEqual(parsed.outputs[1].logicalWidth, 1280);
    assert.strictEqual(parsed.outputs[1].scale, 1.5);
    assert.strictEqual(parsed.outputs[1].isPrimary, true);
  });

  it('rejects incomplete monitor geometry rather than inventing a mode or scale', () => {
    const parsed = backendSandbox.parseOutputs(JSON.stringify([{
      name: 'DP-1', enabled: true, position: { x: 0, y: 0 },
      transform: 'normal', modes: []
    }]));
    assert.ok(parsed.error);
    assert.strictEqual(parsed.outputs, undefined);
  });

  it('rejects missing, null and empty transforms instead of normalizing them to normal', () => {
    const base = {
      name: 'DP-1', enabled: true, position: { x: 0, y: 0 }, scale: 1,
      modes: [{ width: 1920, height: 1080, refresh_mhz: 60000, current: true }]
    };
    for (const transform of [undefined, null, '', '   ']) {
      const entry = transform === undefined ? { ...base } : { ...base, transform };
      const parsed = backendSandbox.parseOutputs(JSON.stringify([entry]));
      assert.ok(parsed.error);
      assert.strictEqual(parsed.outputs, undefined);
    }
    assert.strictEqual(backendSandbox.parseTransform(undefined), -1);
    assert.strictEqual(backendSandbox.parseTransform(null), -1);
    assert.strictEqual(backendSandbox.parseTransform(''), -1);
    assert.strictEqual(mg.normalizeTransform(''), '');
    assert.strictEqual(mg.normalizeTransform(null), '');
    assert.strictEqual(mg.normalizeTransform('flipped-90'), '5');
    assert.strictEqual(mg.normalizeTransform(3), '3');
  });

  it('maps numeric and named transforms and refuses to mask invalid transforms in config TOML', () => {
    const parsed = backendSandbox.parseOutputs(JSON.stringify([{
      name: 'DP-1', enabled: true, position: { x: 0, y: 0 }, scale: 1, transform: 1,
      modes: [{ width: 1920, height: 1080, refresh_mhz: 60000, current: true }]
    }, {
      name: 'DP-2', enabled: true, position: { x: 0, y: 0 }, scale: 1, transform: 'flipped-90',
      modes: [{ width: 1920, height: 1080, refresh_mhz: 60000, current: true }]
    }]));
    assert.strictEqual(parsed.error, undefined);
    assert.strictEqual(parsed.outputs[0].transform, '1');
    assert.strictEqual(parsed.outputs[0].logicalWidth, 1080);
    assert.strictEqual(parsed.outputs[0].logicalHeight, 1920);
    assert.strictEqual(parsed.outputs[1].transform, '5');
    assert.strictEqual(parsed.outputs[1].logicalWidth, 1080);
    assert.strictEqual(parsed.outputs[1].logicalHeight, 1920);

    const valid = backendSandbox.buildConfigFileContent([{
      name: 'DP-1', active: true, width: 1920, height: 1080, refresh: 60,
      x: 0, y: 0, scale: 1, transform: '1'
    }]);
    assert.strictEqual(valid.error, undefined);
    assert.match(valid.content, /transform = "90"/);

    const invalid = backendSandbox.buildConfigFileContent([{
      name: 'DP-1', active: true, width: 1920, height: 1080, refresh: 60,
      x: 0, y: 0, scale: 1, transform: 'bogus'
    }]);
    assert.ok(invalid.error);
    assert.strictEqual(invalid.content, undefined);
  });
});
