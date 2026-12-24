.pragma library
.import "../MonitorGeometry.js" as MonitorGeometry

var transforms = ["normal", "90", "180", "270", "flipped", "flipped-90", "flipped-180", "flipped-270"];

function parseTransform(value) {
  if (typeof value !== "string" && typeof value !== "number")
    return -1;
  var text = String(value).trim().toLowerCase();
  if (text === "")
    return -1;
  var named = transforms.indexOf(text);
  if (named >= 0)
    return named;
  var normalized = MonitorGeometry.normalizeTransform(text);
  if (normalized === "")
    return -1;
  var index = Number(normalized);
  return Number.isInteger(index) && index >= 0 && index < transforms.length ? index : -1;
}

function transformName(value) {
  var index = parseTransform(value);
  return index >= 0 ? transforms[index] : "";
}

function buildFetchCommand() { return ["umbriel", "outputs", "--json"]; }

function parseOutputs(text) {
  try {
    const entries = JSON.parse(text);
    if (!Array.isArray(entries))
      throw new Error("Umbriel outputs must be an array");
    const outputs = entries.map(entry => {
      const modes = (entry.modes || []).map(mode => ({
        id: MonitorGeometry.canonicalizeModeId(mode.width, mode.height, mode.refresh_mhz / 1000),
        width: mode.width, height: mode.height, refresh: mode.refresh_mhz / 1000,
        preferred: mode.preferred, label: mode.width + "×" + mode.height + " @ " + (mode.refresh_mhz / 1000).toFixed(2) + " Hz"
      }));
      const mode = (entry.modes || []).find(mode => mode.current) || (entry.enabled === false ? (entry.modes || []).find(mode => mode.preferred) : null);
      const transform = parseTransform(entry.transform);
      if (!entry.name || !mode || !Number.isFinite(entry.scale) || !entry.position || transform < 0)
        throw new Error("Incomplete Umbriel geometry: " + entry.name);
      const size = MonitorGeometry.computeLogicalSize(mode.width, mode.height, entry.scale, transform);
      return {
        outputId: entry.name, name: entry.name, description: entry.description,
        make: entry.make, model: entry.model, serial: entry.serial,
        active: entry.enabled, disabled: !entry.enabled,
        x: entry.position.x, y: entry.position.y, isPrimary: entry.position.x === 0 && entry.position.y === 0,
        width: mode.width, height: mode.height, refresh: mode.refresh_mhz / 1000,
        logicalWidth: size.width, logicalHeight: size.height, scale: entry.scale,
        transform: String(transform), modeId: MonitorGeometry.canonicalizeModeId(mode.width, mode.height, mode.refresh_mhz / 1000),
        resolutionLabel: mode.width + "×" + mode.height, availableModes: modes,
        adaptiveSync: typeof entry.adaptive_sync === "boolean" ? entry.adaptive_sync : undefined,
        hdrActive: typeof entry.hdr_active === "boolean" ? entry.hdr_active : undefined
      };
    });
    return { outputs: outputs };
  } catch (error) {
    return { error: String(error) };
  }
}

function shellQuote(value) { return "'" + String(value).replace(/'/g, "'\\''") + "'"; }

function buildApplyCommand(outputs, cfg) {
  if (!outputs.length || !cfg?.script)
    return { error: "No Umbriel configuration writer or outputs" };
  return { script: "python3 " + shellQuote(cfg.script) + " outputs " + shellQuote(JSON.stringify(outputs)) };
}

function _mismatchNumber(value) {
  var number = Number(value);
  if (!Number.isFinite(number))
    return String(value === undefined || value === null ? "—" : value);
  if (Number.isInteger(number))
    return String(number);
  return String(Math.round(number * 1000) / 1000);
}

function _mismatchMode(output) {
  if (!output)
    return "—";
  return _mismatchNumber(output.width) + "x" + _mismatchNumber(output.height) + "@" + _mismatchNumber(output.refresh) + "Hz";
}

function _mismatchTransform(value) {
  var normalized = Number(MonitorGeometry.normalizeTransform(value));
  if (Number.isInteger(normalized) && normalized >= 0 && normalized < transforms.length)
    return transforms[normalized];
  return String(value === undefined || value === null ? "—" : value);
}

function mismatchDetails(expectedOutputs, actualOutputs) {
  var details = [];
  var expected = (expectedOutputs || []).filter(function (output) {
    return output && output.active !== false && !output.disabled;
  });
  var actual = (actualOutputs || []).filter(function (output) {
    return output && output.active !== false && !output.disabled;
  });
  var matched = {};
  for (var i = 0; i < expected.length; i++) {
    var wanted = expected[i];
    var id = String(wanted.outputId || wanted.name || "");
    var found = null;
    for (var j = 0; j < actual.length; j++) {
      var candidate = actual[j];
      if (String(candidate.outputId || candidate.name || "") === id) {
        found = candidate;
        break;
      }
    }
    if (!found) {
      details.push({ output: id, field: "missing", expected: "", actual: "" });
      continue;
    }
    matched[id] = true;
    if (wanted.mirror) {
      if (String(found.mirror || "") !== String(wanted.mirror))
        details.push({ output: id, field: "mirror", expected: String(wanted.mirror), actual: String(found.mirror || "") });
      continue;
    }
    if (found.mirror) {
      details.push({ output: id, field: "mirror", expected: "", actual: String(found.mirror) });
      continue;
    }
    var values = [
      Number(found.width),
      Number(found.height),
      Number(found.refresh),
      Number(found.scale),
      Number(found.x),
      Number(found.y),
      Number(wanted.width),
      Number(wanted.height),
      Number(wanted.refresh),
      Number(wanted.scale),
      Number(wanted.x),
      Number(wanted.y)
    ];
    var valid = true;
    for (var valueIndex = 0; valueIndex < values.length; valueIndex++) {
      if (!Number.isFinite(values[valueIndex])) {
        valid = false;
        break;
      }
    }
    if (!valid) {
      details.push({ output: id, field: "mode", expected: _mismatchMode(wanted), actual: _mismatchMode(found) });
      continue;
    }
    if (values[0] !== values[6] ||
        values[1] !== values[7] ||
        Math.abs(values[2] - values[8]) > 0.05) {
      details.push({ output: id, field: "mode", expected: _mismatchMode(wanted), actual: _mismatchMode(found) });
    }
    if (Math.abs(values[3] - values[9]) > 0.01) {
      details.push({ output: id, field: "scale", expected: _mismatchNumber(values[9]), actual: _mismatchNumber(values[3]) });
    }
    if (Math.abs(values[4] - values[10]) > 1 || Math.abs(values[5] - values[11]) > 1) {
      details.push({
        output: id,
        field: "position",
        expected: _mismatchNumber(values[10]) + ", " + _mismatchNumber(values[11]),
        actual: _mismatchNumber(values[4]) + ", " + _mismatchNumber(values[5])
      });
    }
    if (MonitorGeometry.normalizeTransform(found.transform) !== MonitorGeometry.normalizeTransform(wanted.transform)) {
      details.push({ output: id, field: "transform", expected: _mismatchTransform(wanted.transform), actual: _mismatchTransform(found.transform) });
    }
  }
  for (var k = 0; k < actual.length; k++) {
    var extraId = String(actual[k].outputId || actual[k].name || "");
    if (!matched[extraId])
      details.push({ output: extraId, field: "extra", expected: "", actual: "" });
  }
  return details;
}

function buildConfigFileContent(outputs) {
  const lines = ["# Hydra-owned Umbriel outputs"];
  for (const output of outputs) {
    lines.push("", "[output." + JSON.stringify(output.name) + "]", "enabled = " + String(output.active !== false && !output.disabled));
    if (output.active !== false && !output.disabled) {
      const transform = transformName(output.transform);
      if (transform === "")
        return { error: "Invalid Umbriel transform: " + output.name };
      lines.push("mode = " + JSON.stringify(output.width + "x" + output.height + "@" + output.refresh),
                 "position = [" + output.x + ", " + output.y + "]", "scale = " + output.scale,
                 "transform = " + JSON.stringify(transform));
    }
  }
  return { content: lines.join("\n") + "\n" };
}
