.pragma library

// Color utilities for Umbriel color fields and picker dialogs. Colors cross the
// Umbriel schema boundary as #rrggbbaa CSS strings.

function clampByte(value) {
  const number = Number(value);
  if (!Number.isFinite(number))
    return 0;
  return Math.max(0, Math.min(255, Math.round(number)));
}

function byteHex(value) {
  return clampByte(value).toString(16).padStart(2, "0");
}

function parseHex(value) {
  let text = String(value === undefined || value === null ? "" : value).trim();
  if (text === "")
    return null;
  if (text.charAt(0) === "#")
    text = text.slice(1);
  if (!/^[0-9a-fA-F]+$/.test(text))
    return null;
  if (text.length === 3 || text.length === 4) {
    let expanded = "";
    for (let index = 0; index < text.length; ++index) {
      const character = text.charAt(index);
      expanded += character + character;
    }
    text = expanded;
  }
  if (text.length === 6)
    text += "ff";
  if (text.length !== 8)
    return null;
  return {
    r: parseInt(text.slice(0, 2), 16),
    g: parseInt(text.slice(2, 4), 16),
    b: parseInt(text.slice(4, 6), 16),
    a: parseInt(text.slice(6, 8), 16)
  };
}

function formatCss(parsed) {
  const value = parsed || {};
  return "#" + byteHex(value.r) + byteHex(value.g) + byteHex(value.b) + byteHex(value.a === undefined ? 255 : value.a);
}

function normalizeCss(value) {
  const parsed = parseHex(value);
  return parsed ? formatCss(parsed) : "";
}

function fromQmlColor(color) {
  if (typeof color === "string")
    return parseHex(color) || ({ r: 0, g: 0, b: 0, a: 255 });
  if (!color || typeof color !== "object")
    return { r: 0, g: 0, b: 0, a: 255 };
  return {
    r: clampByte(Number(color.r) * 255),
    g: clampByte(Number(color.g) * 255),
    b: clampByte(Number(color.b) * 255),
    a: clampByte((color.a === undefined ? 1 : Number(color.a)) * 255)
  };
}

function cssFromColor(color) {
  return formatCss(fromQmlColor(color));
}

function qmlColorFromCss(value) {
  const parsed = parseHex(value);
  if (!parsed)
    return "transparent";
  return "#" + byteHex(parsed.a) + byteHex(parsed.r) + byteHex(parsed.g) + byteHex(parsed.b);
}

function displayHex(value) {
  const parsed = parseHex(value);
  return parsed ? formatCss(parsed).toUpperCase() : "";
}

function rgbToHsv(r, g, b) {
  const red = clampByte(r) / 255;
  const green = clampByte(g) / 255;
  const blue = clampByte(b) / 255;
  const maximum = Math.max(red, green, blue);
  const minimum = Math.min(red, green, blue);
  const delta = maximum - minimum;
  let hue = 0;
  if (delta > 0) {
    if (maximum === red)
      hue = ((green - blue) / delta) % 6;
    else if (maximum === green)
      hue = (blue - red) / delta + 2;
    else
      hue = (red - green) / delta + 4;
    hue /= 6;
    if (hue < 0)
      hue += 1;
  }
  return {
    h: hue,
    s: maximum === 0 ? 0 : delta / maximum,
    v: maximum
  };
}

function hsvToRgb(h, s, v) {
  const hue = ((Number(h) % 1) + 1) % 1;
  const saturation = Math.max(0, Math.min(1, Number(s)));
  const value = Math.max(0, Math.min(1, Number(v)));
  const sector = hue * 6;
  const index = Math.floor(sector);
  const fraction = sector - index;
  const p = value * (1 - saturation);
  const q = value * (1 - fraction * saturation);
  const t = value * (1 - (1 - fraction) * saturation);
  let red = value;
  let green = t;
  let blue = p;
  switch (index % 6) {
  case 0:
    red = value; green = t; blue = p;
    break;
  case 1:
    red = q; green = value; blue = p;
    break;
  case 2:
    red = p; green = value; blue = t;
    break;
  case 3:
    red = p; green = q; blue = value;
    break;
  case 4:
    red = t; green = p; blue = value;
    break;
  default:
    red = value; green = p; blue = q;
    break;
  }
  return {
    r: clampByte(red * 255),
    g: clampByte(green * 255),
    b: clampByte(blue * 255)
  };
}
