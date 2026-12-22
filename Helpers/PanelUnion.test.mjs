import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import vm from "node:vm";
import test from "node:test";

const context = vm.createContext({});
vm.runInContext(readFileSync(new URL("./PanelUnion.js", import.meta.url), "utf8").replace(/^\s*\.pragma library\s*/, ""), context);
const contour = context.contour;

const HOLE = { x: 12, y: 20, width: 300, height: 200 };
const c0 = (hole, first, second = null, shelf = null) => contour(hole, first, second, 0, 0, shelf);

// With both radii zero the outline is an orthogonal polygon. Measuring
// perimeter as well as area catches a seam traversed in both directions.
function measure(svg) {
  assert.match(svg, /^M[^MZ]+Z$/);
  const points = svg.slice(1, -1).split("L").map(pair => pair.trim().split(/[ ,]+/).map(Number));
  assert.ok(points.length >= 4);
  let twice = 0, perimeter = 0;
  for (let i = 0; i < points.length; i++) {
    const [x, y] = points[i];
    const [u, v] = points[(i + 1) % points.length];
    assert.notEqual(x === u, y === v, "each edge must be nonzero and axis aligned");
    twice += x * v - u * y;
    perimeter += Math.abs(u - x) + Math.abs(v - y);
  }
  return { area: Math.abs(twice) / 2, perimeter };
}

function checkPath(svg, bounds) {
  assert.match(svg, /^M[^MZ]+Z$/);
  for (const segment of svg.slice(1, -1).split(/[LQC]/)) {
    const coordinates = segment.trim().split(/[ ,]+/).map(Number);
    assert.ok([2, 4, 6].includes(coordinates.length));
    for (let i = 0; i < coordinates.length; i += 2) {
      const x = coordinates[i], y = coordinates[i + 1];
      assert.ok(x >= bounds.x && x <= bounds.x + bounds.width);
      assert.ok(y >= bounds.y && y <= bounds.y + bounds.height);
    }
  }
}

test("invalid and degenerate inputs return empty", () => {
  const docked = { x: 62, y: 20, width: 100, height: 40 };
  assert.equal(contour(null, null, null, 0, 0, null), "");
  assert.equal(contour(HOLE, null, null, 0, 0, null), "");
  assert.equal(c0(HOLE, {}), "");
  assert.equal(c0(HOLE, { ...docked, width: 0 }), "");
  assert.equal(c0(HOLE, { ...docked, height: -1 }), "");
  assert.equal(c0(HOLE, { ...docked, width: NaN }), "");
  assert.equal(c0(HOLE, { ...docked, x: Infinity }), "");
  assert.equal(c0({ x: 12, y: 20, width: 0, height: 200 }, docked), "");
  assert.equal(c0(null, { x: 0, y: 0, width: 40, height: 40 }, { x: 50, y: 0, width: 0, height: 40 }), "");
  assert.equal(c0(HOLE, docked, { x: 100, y: 20, width: 10, height: NaN }), "");
  assert.equal(c0({ x: 0, y: 0, width: 100, height: 100 }, { x: 0, y: 0, width: 100, height: 100 }), "");
});

test("hole contour preserves the empty region for all four sides and corners", () => {
  const cases = [
    [{ x: 62, y: 20, width: 120, height: 40 }, 4800],
    [{ x: 272, y: 70, width: 40, height: 100 }, 4000],
    [{ x: 100, y: 190, width: 140, height: 30 }, 4200],
    [{ x: 12, y: 60, width: 50, height: 80 }, 4000],
    [{ x: 12, y: 20, width: 80, height: 40 }, 3200],
  ];
  for (const [panel, cut] of cases) {
    const m = measure(c0(HOLE, panel));
    assert.equal(m.area, 300 * 200 - cut);
  }
});

test("hole contour accepts two panels on distinct sides and a corner union", () => {
  const top = { x: 110, y: 20, width: 80, height: 30 };
  const left = { x: 12, y: 100, width: 30, height: 70 };
  let m = measure(c0(HOLE, top, left));
  assert.equal(m.area, 60000 - 2400 - 2100);

  const first = { x: 12, y: 20, width: 150, height: 30 };
  const second = { x: 12, y: 20, width: 30, height: 120 };
  m = measure(c0(HOLE, first, second));
  assert.equal(m.area, 60000 - (150 * 30 + 30 * 120 - 30 * 30));
});

test("overlapping, contained and segment-adjacent rectangles unite without seams", () => {
  let m = measure(c0(null, { x: 0, y: 0, width: 50, height: 30 }, { x: 50, y: 0, width: 50, height: 30 }));
  assert.equal(m.area, 3000);
  assert.equal(m.perimeter, 260);

  m = measure(c0(null, { x: 20, y: 30, width: 60, height: 40 }, { x: 50, y: 30, width: 60, height: 40 }));
  assert.equal(m.area, 3600);
  assert.equal(m.perimeter, 260);

  m = measure(c0(null, { x: 100, y: 80, width: 120, height: 80 }, { x: 120, y: 100, width: 40, height: 30 }));
  assert.equal(m.area, 9600);
  assert.equal(m.perimeter, 400);

  m = measure(c0(HOLE, { x: 62, y: 20, width: 50, height: 40 }, { x: 112, y: 20, width: 60, height: 40 }));
  assert.equal(m.area, 60000 - 110 * 40);
  assert.equal(m.perimeter, 1000 + 2 * 40);

  m = measure(c0(HOLE, { x: 62, y: 20, width: 60, height: 40 }, { x: 92, y: 20, width: 60, height: 40 }));
  assert.equal(m.area, 60000 - 90 * 40);
  assert.equal(m.perimeter, 1000 + 2 * 40);

  m = measure(c0(HOLE, { x: 62, y: 20, width: 100, height: 40 }, { x: 82, y: 20, width: 30, height: 20 }));
  assert.equal(m.area, 60000 - 4000);
  assert.equal(m.perimeter, 1000 + 2 * 40);
});

test("L-shaped union has no internal edge", () => {
  const m = measure(c0(null, { x: 100, y: 100, width: 120, height: 40 }, { x: 100, y: 100, width: 40, height: 100 }));
  assert.equal(m.area, 7200);
  assert.equal(m.perimeter, 440);
});

test("disjoint and vertex-only panels fall back to conventional rendering", () => {
  assert.equal(c0(null, { x: 20, y: 20, width: 50, height: 40 }, { x: 100, y: 20, width: 40, height: 50 }), "");
  assert.equal(c0(null, { x: 0, y: 0, width: 50, height: 50 }, { x: 50, y: 50, width: 50, height: 50 }), "");
});

test("hole mode rejects any panel without frame contact", () => {
  assert.equal(c0(HOLE, { x: 90, y: 90, width: 80, height: 40 }), "");
  assert.equal(c0(HOLE, { x: 62, y: 20, width: 100, height: 40 }, { x: 150, y: 120, width: 60, height: 30 }), "");
  assert.equal(c0(HOLE, { x: 150, y: 120, width: 60, height: 30 }, { x: 62, y: 20, width: 100, height: 40 }), "");
});

test("a cut splitting the frame into multiple holes falls back instead of painting over one", () => {
  assert.equal(c0(HOLE, { x: 100, y: 20, width: 60, height: 200 }), "");
  assert.equal(c0(HOLE, { x: 100, y: 20, width: 60, height: 100 },
    { x: 160, y: 120, width: 30, height: 100 }), "");
});

test("fractional opening and closing positions preserve the area through a handoff", () => {
  for (const h of [0.125, 17.75, 44, 88.375]) {
    const a = { x: 62, y: 20, width: 180, height: h };
    const b = { x: 82, y: 20, width: 70, height: 100 - h };
    const { area } = measure(c0(HOLE, a, b));
    assert.equal(area, 60000 - 180 * h - 70 * Math.max(0, 100 - 2 * h));
    checkPath(contour(HOLE, a, b, 26, 12, null), HOLE);
  }
});

test("positive radii keep finite coordinates within the clipped geometry", () => {
  const panel = { x: 62, y: 20, width: 80, height: 40 };
  const rounded = contour(HOLE, panel, null, 8, 12, null);
  checkPath(rounded, HOLE);
  assert.notEqual(rounded, contour(HOLE, panel, null, 0, 0, null));
  assert.notEqual(contour(HOLE, panel, null, 0, 12, null), contour(HOLE, panel, null, 0, 0, null));
  assert.notEqual(contour(HOLE, panel, null, 8, 0, null), contour(HOLE, panel, null, 0, 0, null));

  const union = contour(null, { x: 10, y: 20, width: 60, height: 40 }, { x: 70, y: 20, width: 60, height: 40 }, 10, 0, null);
  checkPath(union, { x: 10, y: 20, width: 120, height: 40 });

  const clamped = contour({ x: 0, y: 0, width: 200, height: 60 }, { x: 40, y: 0, width: 80, height: 24 }, null, 500, 500, null);
  checkPath(clamped, { x: 0, y: 0, width: 200, height: 60 });
});

test("optional shelf is null-safe, applies when valid, and rejects conflicts", () => {
  const panel = { x: 200, y: 20, width: 70, height: 40 };
  const plain = c0(HOLE, panel);
  assert.equal(contour(HOLE, panel, null, 0, 0), plain);
  assert.equal(c0(HOLE, panel, null, null), plain);

  const shelf = { top: 100, bottom: 140, depth: 18, shoulder: 6 };
  const withShelf = c0(HOLE, panel, null, shelf);
  assert.ok(withShelf.length > 0, "valid shelf should produce a contour");
  checkPath(withShelf, HOLE);
  assert.notEqual(withShelf, plain);

  assert.equal(c0(HOLE, panel, null, { top: 190, bottom: 10, depth: 18, shoulder: 6 }), "");
  assert.equal(c0(HOLE, panel, null, { top: 10, bottom: 260, depth: 18, shoulder: 6 }), "");
  assert.equal(c0(HOLE, { x: 12, y: 99, width: 80, height: 30 }, null, shelf), "");
});
