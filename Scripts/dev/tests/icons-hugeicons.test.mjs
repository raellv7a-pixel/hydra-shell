import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { existsSync, readdirSync, readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import vm from "node:vm";
import test from "node:test";

const root = new URL("../../../", import.meta.url);
const read = (path) => readFileSync(new URL(path, root), "utf8");
const loadLibrary = (path) => {
  const context = vm.createContext({});
  vm.runInContext(read(path).replace(/^\.pragma library\s*/, ""), context);
  return context;
};

const semantic = loadLibrary("Commons/IconsSemantic.js");
const hugeiconsLib = loadLibrary("Commons/IconsHugeicons.js");
const hugeicons = hugeiconsLib.iconMap();

function extractObject(source, name) {
  const marker = `readonly property var ${name}: {`;
  const markerIndex = source.indexOf(marker);
  assert.notEqual(markerIndex, -1, `missing ${name} map`);
  const start = source.indexOf("{", markerIndex);
  let depth = 0;
  let quote = null;
  let escaped = false;
  for (let i = start; i < source.length; i++) {
    const c = source[i];
    if (quote) {
      if (escaped) escaped = false;
      else if (c === "\\") escaped = true;
      else if (c === quote) quote = null;
      continue;
    }
    if (c === '"' || c === "'") {
      quote = c;
      continue;
    }
    if (c === "{") depth++;
    else if (c === "}") {
      depth--;
      if (depth === 0) return vm.runInNewContext(`(${source.slice(start, i + 1)})`, {});
    }
  }
  throw new Error(`unterminated ${name} map`);
}

const tablerSource = read("Commons/IconsTabler.qml");
const aliases = extractObject(tablerSource, "aliases");
const tablerIcons = extractObject(tablerSource, "icons");

const usedNames = read("Scripts/dev/tests/fixtures/icons-used-436.txt")
  .split(/\r?\n/)
  .map((line) => line.trim())
  .filter((line) => line !== "" && !line.startsWith("#"));

const manifest = JSON.parse(read("Assets/Icons/Hugeicons/manifest.json"));

test("coverage over 436 real names: 413 Hugeicons + 23 explicit Tabler fallbacks", () => {
  assert.equal(usedNames.length, 436);
  assert.equal(new Set(usedNames).size, 436);
  assert.equal(Object.keys(aliases).length, 171);
  assert.ok(Object.keys(tablerIcons).length > 5000, "Tabler compatibility table remains available");

  const counts = { hugeicons: 0, tabler: 0, missing: 0 };
  const canonicalSet = new Set();
  const fallbackNames = [];
  for (const name of usedNames) {
    const canonical = semantic.canonicalName(name, aliases);
    canonicalSet.add(canonical);
    assert.ok(
      Object.prototype.hasOwnProperty.call(hugeicons, canonical),
      `no explicit Hugeicons or Tabler decision for used name "${name}" (${canonical})`
    );

    const result = semantic.resolve(name, aliases, hugeicons, tablerIcons);
    counts[result.kind]++;
    if (result.kind === "hugeicons") {
      assert.ok(hugeicons[canonical], `mapped "${name}" has no SVG name`);
      assert.ok(
        Object.prototype.hasOwnProperty.call(manifest.files, `${result.name}.svg`),
        `mapped asset for "${name}" is not in manifest: ${result.name}`
      );
    } else if (result.kind === "tabler") {
      assert.ok(result.glyph !== undefined, `fallback "${name}" has no Tabler glyph`);
      assert.notEqual(result.name, "skull", `used name "${name}" fell back to skull`);
      fallbackNames.push(name);
    }
  }

  assert.deepEqual(counts, { hugeicons: 413, tabler: 23, missing: 0 });
  assert.equal(canonicalSet.size, 377);
  assert.equal(Object.keys(hugeicons).length, 379);
  const mappedCanonicals = Object.values(hugeicons).filter((value) => typeof value === "string").length;
  assert.equal(mappedCanonicals, 356);
  assert.equal(Object.values(hugeicons).filter((value) => value === null).length, 23);
  assert.equal(fallbackNames.length, 23);

  for (const canonical of canonicalSet) {
    const mapped = hugeicons[canonical];
    if (mapped === null) {
      assert.ok(tablerIcons[canonical] !== undefined, `Tabler fallback missing Glyph for ${canonical}`);
    } else {
      assert.equal(typeof mapped, "string");
      assert.ok(existsSync(new URL(`Assets/Icons/Hugeicons/icons/${mapped}.svg`, root)), `missing SVG ${mapped}`);
    }
  }
});

test("semantic curation picks meaning over name similarity", () => {
  const resolve = (name) => semantic.resolve(name, aliases, hugeicons, tablerIcons);
  const mapped = (name) => resolve(name).name;

  assert.equal(mapped("x"), "cancel-01");
  assert.equal(mapped("close"), "cancel-01");
  assert.equal(mapped("refresh"), "refresh");
  assert.equal(mapped("check"), "check");
  assert.equal(mapped("settings"), "settings-01");
  assert.equal(mapped("search"), "search-01");
  assert.equal(mapped("add"), "plus");
  assert.equal(mapped("person"), "user");
  assert.equal(mapped("trash"), "trash");

  assert.equal(mapped("volume"), "volume-high");
  assert.equal(mapped("volume-high"), "volume-high");
  assert.equal(mapped("volume-low"), "volume-low");
  assert.equal(mapped("volume-x"), "volume-x");
  assert.equal(mapped("volume-mute"), "volume-off");
  assert.equal(mapped("volume-off"), "volume-off");
  assert.equal(new Set(["volume-high", "volume-low", "volume-x", "volume-off"].map(mapped)).size, 4);

  assert.equal(mapped("microphone"), "mic-01");
  assert.equal(mapped("microphone-off"), "mic-off-01");
  assert.equal(mapped("battery-1"), "battery-low");
  assert.equal(mapped("battery-2"), "battery-medium-01");
  assert.equal(mapped("battery-3"), "battery-medium-02");
  assert.equal(mapped("battery-4"), "battery-full");
  assert.equal(mapped("battery-charging"), "battery-charging-01");
  assert.equal(mapped("battery-charging-2"), "battery-charging-02");
  assert.equal(mapped("battery-exclamation"), "battery-warning");
  assert.equal(new Set(["battery-1", "battery-2", "battery-3", "battery-4"].map(mapped)).size, 4);

  assert.equal(mapped("wifi"), "wifi-01");
  assert.equal(mapped("wifi-3"), "wifi-02");
  assert.equal(mapped("wifi-2"), "wifi-high");
  assert.equal(mapped("wifi-1"), "wifi-low");
  assert.equal(mapped("wifi-0"), "wifi-zero");
  assert.equal(mapped("wifi-off"), "wifi-off-01");
  assert.equal(mapped("wifi-exclamation"), "wifi-error-01");
  assert.equal(new Set(["wifi-0", "wifi-1", "wifi-2", "wifi-3", "wifi"].map(mapped)).size, 5);

  assert.equal(mapped("antenna-bars-1"), "signal-low-01");
  assert.equal(mapped("antenna-bars-2"), "signal-low-medium");
  assert.equal(mapped("antenna-bars-3"), "signal-medium-01");
  assert.equal(mapped("antenna-bars-4"), "signal-full-01");
  assert.equal(mapped("antenna-bars-5"), "signal-high");
  assert.equal(new Set(["antenna-bars-1", "antenna-bars-2", "antenna-bars-3", "antenna-bars-4", "antenna-bars-5"].map(mapped)).size, 5);

  assert.equal(mapped("ethernet"), "ethernet-port");
  assert.equal(mapped("plane-off"), "airplane-mode-off");
  assert.equal(mapped("photo-off"), "image-off");
  assert.equal(mapped("world-search"), "global-search");
  assert.equal(mapped("current-location"), "gps-01");
  assert.equal(mapped("sun"), "sun-03");
  assert.equal(mapped("brightness-low"), "sun-dim");
  assert.equal(mapped("brightness-high"), "sun-01");
});

test("fills, state gaps, unknown Tabler choices and aliases stay explicit", () => {
  const resolve = (name) => semantic.resolve(name, aliases, hugeicons, tablerIcons);

  for (const name of [
    "border-radius",
    "brand-steam",
    "ethernet-exclamation",
    "ethernet-off",
    "ethernet-question",
    "grid-4x4",
    "heart-filled",
    "hydra",
    "id-off",
    "keep-awake-off",
    "nightlight-off",
    "number-123",
    "official-plugin",
    "photo-search",
    "player-eject",
    "player-record-filled",
    "question-mark",
    "rocket-off",
    "settings-automation",
    "shadow",
    "star-filled",
    "sun-off",
    "wifi-question"
  ]) {
    const canonical = semantic.canonicalName(name, aliases);
    assert.equal(hugeicons[canonical], null, `${name} should be an explicit Tabler fallback`);
    assert.equal(resolve(name).kind, "tabler");
  }

  assert.equal(resolve("brand-obs").kind, "hugeicons");
  assert.equal(resolve("brand-obs").name, "live-streaming-01");
  assert.equal(resolve("layers").kind, "hugeicons");
  assert.equal(resolve("layers").name, "layers-01");
  assert.equal(resolve("keep-awake-on").kind, "hugeicons");
  assert.equal(resolve("keep-awake-on").name, "coffee-02");

  const customTablerName = Object.keys(tablerIcons).find((name) => aliases[name] === undefined && !Object.prototype.hasOwnProperty.call(hugeicons, name));
  assert.ok(customTablerName, "expected a Tabler-only custom name");
  assert.equal(resolve(customTablerName).kind, "tabler");
  assert.equal(resolve(customTablerName).glyph, tablerIcons[customTablerName]);

  assert.equal(resolve("").kind, "missing");
  assert.equal(resolve(undefined).kind, "missing");
  assert.equal(resolve("definitely-not-an-icon").kind, "missing");

  assert.equal(aliases.close, "x");
  assert.equal(aliases.add, "plus");
  assert.equal(aliases.menu, "menu-2");
  assert.equal(aliases["media-play"], "player-play-filled");
  assert.equal(aliases["nightlight-off"], "moon-off");
  assert.equal(aliases["volume-high"], "volume");
  assert.equal(aliases["volume-low"], "volume-2");
  assert.equal(aliases["volume-x"], "volume-3");
  assert.equal(aliases.warning, "exclamation-circle");
  assert.equal(aliases.info, "file-description");
  assert.equal(aliases["official-plugin"], "shield-filled");
  assert.equal(aliases["filepicker-folder-current"], "checks");
});

test("resolution does not mutate the shared icon tables used by NIconPicker", () => {
  const freeze = (value) => {
    if (value && typeof value === "object") {
      Object.freeze(value);
      for (const child of Object.values(value)) freeze(child);
    }
    return value;
  };
  const frozenAliases = freeze({ ...aliases });
  const frozenHugeicons = freeze({ ...hugeicons });
  const frozenTabler = freeze({ ...tablerIcons });
  const before = Object.keys(frozenTabler).length;
  for (const name of usedNames) {
    semantic.resolve(name, frozenAliases, frozenHugeicons, frozenTabler);
  }
  assert.equal(Object.keys(frozenTabler).length, before);
  assert.equal(Object.keys(frozenHugeicons).length, 379);
  assert.equal(Object.keys(frozenAliases).length, 171);
});

test("vendored Hugeicons assets are pinned, licensed, local and complete", () => {
  assert.equal(manifest.source.repository, "https://github.com/hugeicons/hugeicons");
  assert.equal(manifest.source.commit, "cfb6a87635f19eb8c008a95f67806183fba52552");
  assert.equal(manifest.source.license, "MIT");

  const license = read("Assets/Icons/Hugeicons/LICENSE.md");
  assert.match(license, /MIT License/);
  assert.match(license, /Copyright \(c\) 2025 Hugeicons/);
  const attribution = read("Assets/Icons/Hugeicons/ATTRIBUTION.md");
  assert.match(attribution, /cfb6a87635f19eb8c008a95f67806183fba52552/);
  assert.match(attribution, /No network access is used at runtime/);

  const manifestFiles = Object.keys(manifest.files).sort();
  const onDisk = readdirSync(fileURLToPath(new URL("Assets/Icons/Hugeicons/icons/", root)))
    .filter((name) => name.endsWith(".svg"))
    .sort();
  assert.deepEqual(onDisk, manifestFiles);

  const mappedFiles = [...new Set(Object.values(hugeicons).filter((value) => typeof value === "string"))];
  for (const name of mappedFiles) {
    assert.ok(manifest.files[`${name}.svg`], `mapped icon missing from manifest: ${name}`);
  }
  for (const file of manifestFiles) {
    const data = readFileSync(new URL(`Assets/Icons/Hugeicons/icons/${file}`, root));
    assert.equal(data.length, manifest.files[file].bytes, `byte size mismatch for ${file}`);
    assert.equal(createHash("sha256").update(data).digest("hex"), manifest.files[file].sha256, `hash mismatch for ${file}`);
    const svg = data.toString("utf8");
    assert.match(svg, /^<svg[^>]*viewBox="0 0 24 24"/, `unexpected SVG viewBox in ${file}`);
    assert.doesNotMatch(svg, /<image\b|href\s*=|url\(/i, `unexpected external/reference content in ${file}`);
  }
});

test("local source URLs are encoded and stay inside the bundled asset directory", () => {
  assert.equal(
    hugeiconsLib.sourceUrl("cancel-01", "/opt/hydra"),
    "file:///opt/hydra/Assets/Icons/Hugeicons/icons/cancel-01.svg"
  );
  assert.equal(
    hugeiconsLib.sourceUrl("x", "/tmp/Hydra Shell"),
    "file:///tmp/Hydra%20Shell/Assets/Icons/Hugeicons/icons/x.svg"
  );
  assert.equal(hugeiconsLib.sourceUrl("", "/tmp"), "");
});
