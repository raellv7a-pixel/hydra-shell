.pragma library

function inside(r, x1, y1, x2, y2) {
    return r != null
        && x1 >= r.x && x2 <= r.x + r.width
        && y1 >= r.y && y2 <= r.y + r.height;
}

function addCuts(r, xs, ys) {
    if (r == null) return;
    xs.push(r.x, r.x + r.width);
    ys.push(r.y, r.y + r.height);
}

function uniqueSorted(v) {
    v.sort((a, b) => a - b);
    let count = 0;
    for (let i = 0; i < v.length; i++)
        if (!count || v[i] !== v[count - 1]) v[count++] = v[i];
    v.length = count;
}

// At most three rectangles: 5 × 5 cells. Cancel all shared sides before
// rounding; drawing a path for each rectangle would leave interior strokes.
function boundary(hole, a, b) {
    const xs = [];
    const ys = [];
    addCuts(hole, xs, ys);
    addCuts(a, xs, ys);
    addCuts(b, xs, ys);
    uniqueSorted(xs);
    uniqueSorted(ys);

    const cols = xs.length - 1;
    const rows = ys.length - 1;
    const occ = new Array(cols * rows);
    for (let j = 0; j < rows; j++) {
        for (let i = 0; i < cols; i++) {
            const panel = inside(a, xs[i], ys[j], xs[i + 1], ys[j + 1])
                       || inside(b, xs[i], ys[j], xs[i + 1], ys[j + 1]);
            // The caller has already clipped both panels to the hole.
            occ[j * cols + i] = hole ? !panel : panel;
        }
    }

    const stride = xs.length;
    const next = new Array(stride * ys.length);
    let start = -1, edgeCount = 0;
    function edge(from, to) {
        // Two exits at the same vertex mean a point contact, not a seam.
        if (next[from] !== undefined) return false;
        if (start < 0) start = from;
        next[from] = to;
        edgeCount++;
        return true;
    }

    for (let j = 0; j < rows; j++) {
        for (let i = 0; i < cols; i++) {
            const cell = j * cols + i;
            if (!occ[cell]) continue;
            const tl = j * stride + i, bl = tl + stride;
            if (!occ[cell - cols] && !edge(tl, tl + 1)) return [];
            if ((i === cols - 1 || !occ[cell + 1]) && !edge(tl + 1, bl + 1)) return [];
            if (!occ[cell + cols] && !edge(bl + 1, bl)) return [];
            if ((i === 0 || !occ[cell - 1]) && !edge(bl, tl)) return [];
        }
    }

    if (start < 0) return [];
    const points = [];
    let cur = start, previous = -1;
    do {
        const to = next[cur];
        // The first occupied cell starts at a top-left turn. Skip straight
        // subdivisions so rounding never adds a notch on a common edge.
        if (cur === start || to - cur !== cur - previous)
            points.push({x: xs[cur % stride], y: ys[Math.floor(cur / stride)]});
        previous = cur;
        cur = to;
        edgeCount--;
    } while (cur !== start);
    return edgeCount === 0 ? points : [];
}

function valid(rect, hole) {
    if (!rect || !(rect.width > 0 && rect.height > 0)) return false;
    const right = rect.x + rect.width, bottom = rect.y + rect.height;
    if (!Number.isFinite(right) || !Number.isFinite(bottom)) return false;
    if (!hole) return true;
    return inside(hole, rect.x, rect.y, right, bottom)
        && (rect.x === hole.x || rect.y === hole.y
            || right === hole.x + hole.width || bottom === hole.y + hole.height);
}

function shelfPath(x, shelf) {
    // Follow BarBackground's four cubic shoulders, traversing the left edge up.
    const d = shelf.depth, s = shelf.shoulder, b = shelf.bottom, t = shelf.top;
    return `L${x} ${b}C${x} ${b-s/3} ${x+d/4} ${b-s/2} ${x+d/2} ${b-s/2}`
         + `C${x+3*d/4} ${b-s/2} ${x+d} ${b-2*s/3} ${x+d} ${b-s}`
         + `L${x+d} ${t+s}C${x+d} ${t+2*s/3} ${x+3*d/4} ${t+s/2} ${x+d/2} ${t+s/2}`
         + `C${x+d/4} ${t+s/2} ${x} ${t+s/3} ${x} ${t}`;
}

function contour(hole, a, b, radius, frameRadius, shelf) {
    if ((hole && !valid(hole)) || !valid(a, hole) || (b && !valid(b, hole))) return "";
    if (shelf) {
        if (!hole || !(shelf.depth > 0 && shelf.depth < hole.width && shelf.shoulder > 0
                && shelf.bottom - shelf.top > 2 * shelf.shoulder)) return "";
        const conflicts = p => p && p.x < hole.x + shelf.depth + radius
            && p.y < shelf.bottom && p.y + p.height > shelf.top;
        if (conflicts(a) || conflicts(b)) return "";
    }
    const points = boundary(hole, a, b);
    const count = points.length;
    if (count < 4) return "";

    let path = "", inserted = false, lastX, lastY;
    for (let i = 0; i < count; i++) {
        const p = points[i], before = points[(i + count - 1) % count], after = points[(i + 1) % count];
        const frameCorner = hole && (p.x === hole.x || p.x === hole.x + hole.width)
            && (p.y === hole.y || p.y === hole.y + hole.height);
        const inX = Math.sign(before.x - p.x), inY = Math.sign(before.y - p.y);
        const outX = Math.sign(after.x - p.x), outY = Math.sign(after.y - p.y);
        const r = Math.min(frameCorner ? frameRadius : radius,
            (Math.abs(p.x - before.x) + Math.abs(p.y - before.y)) / 2,
            (Math.abs(p.x - after.x) + Math.abs(p.y - after.y)) / 2);
        const x = p.x + inX * r, y = p.y + inY * r;
        const endX = p.x + outX * r, endY = p.y + outY * r;
        if (!i) path = `M${x} ${y}`;
        else if (x !== lastX || y !== lastY) path += `L${x} ${y}`;
        if (r > 0) path += `Q${p.x} ${p.y} ${endX} ${endY}`;
        lastX = endX;
        lastY = endY;
        if (shelf && p.x === hole.x && outY === -1 && endY >= shelf.bottom && after.y <= shelf.top) {
            const topRadius = after.y === hole.y ? frameRadius : radius;
            if (after.y + Math.min(topRadius, (p.y - after.y) / 2) > shelf.top) return "";
            path += shelfPath(p.x, shelf);
            lastY = shelf.top;
            inserted = true;
        }
    }
    return shelf && !inserted ? "" : path + "Z";
}
