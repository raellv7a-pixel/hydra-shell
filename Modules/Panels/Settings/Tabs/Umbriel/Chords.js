.pragma library

const MOD_ORDER = ["Mod", "Ctrl", "Alt", "Shift"];
const MODS = { mod: "Mod", super: "Mod", logo: "Mod", win: "Mod", meta: "Mod", cmd: "Mod", control: "Ctrl", ctrl: "Ctrl", alt: "Alt", shift: "Shift" };

const XF86 = {
  xf86audioraisevolume: "XF86AudioRaiseVolume", xf86audiolowervolume: "XF86AudioLowerVolume",
  xf86audiomute: "XF86AudioMute", xf86monbrightnessup: "XF86MonBrightnessUp",
  xf86monbrightnessdown: "XF86MonBrightnessDown", xf86audioplay: "XF86AudioPlay",
  xf86audiopause: "XF86AudioPause", xf86audionext: "XF86AudioNext", xf86audioprev: "XF86AudioPrev",
  xf86audiostop: "XF86AudioStop", xf86audiorecord: "XF86AudioRecord", xf86audiorewind: "XF86AudioRewind",
  xf86audioforward: "XF86AudioForward", xf86audiomedia: "XF86AudioMedia", xf86audiomicmute: "XF86AudioMicMute",
  xf86kbdbrightnessup: "XF86KbdBrightnessUp", xf86kbdbrightnessdown: "XF86KbdBrightnessDown",
  xf86kbdleds: "XF86KbdLeds", xf86sleep: "XF86Sleep", xf86wakeup: "XF86WakeUp",
  xf86poweroff: "XF86PowerOff", xf86eject: "XF86Eject", xf86back: "XF86Back",
  xf86forward: "XF86Forward", xf86refresh: "XF86Refresh", xf86search: "XF86Search",
  xf86homepage: "XF86HomePage", xf86mail: "XF86Mail", xf86calculator: "XF86Calculator",
  xf86display: "XF86Display", xf86favorites: "XF86Favorites", xf86mycomputer: "XF86MyComputer",
  xf86www: "XF86WWW"
};

const KEYS = {
  esc: "Escape", escape: "Escape", enter: "Return", return: "Return", space: "Space",
  tab: "Tab", backspace: "BackSpace", delete: "Delete", del: "Delete", home: "Home", end: "End",
  insert: "Insert", ins: "Insert", pageup: "Prior", pagedown: "Next", prior: "Prior", next: "Next",
  print: "Print", capslock: "Caps_Lock", caps_lock: "Caps_Lock", numlock: "Num_Lock", num_lock: "Num_Lock",
  iso_left_tab: "ISO_Left_Tab",
  left: "Left", right: "Right", up: "Up", down: "Down",
  comma: "comma", period: "period", minus: "minus", equal: "equal", plus: "plus",
  bracketleft: "bracketleft", bracketright: "bracketright", backslash: "backslash",
  semicolon: "semicolon", apostrophe: "apostrophe", quote: "apostrophe", grave: "grave",
  quoteleft: "grave", slash: "slash",
  ",": "comma", ".": "period", "-": "minus", "=": "equal", "[": "bracketleft", "]": "bracketright",
  "\\": "backslash", ";": "semicolon", "'": "apostrophe", "`": "grave", "/": "slash",
  "~": "dead_tilde", "´": "dead_acute", "^": "dead_circumflex",
  dead_acute: "dead_acute", dead_tilde: "dead_tilde", dead_circumflex: "dead_circumflex",
  dead_grave: "dead_grave", dead_diaeresis: "dead_diaeresis",
  exclam: "exclam", at: "at", numbersign: "numbersign", dollar: "dollar", percent: "percent",
  asciicircum: "asciicircum", ampersand: "ampersand", asterisk: "asterisk",
  parenleft: "parenleft", parenright: "parenright", underscore: "underscore",
  braceleft: "braceleft", braceright: "braceright", bar: "bar", colon: "colon",
  quotedbl: "quotedbl", less: "less", greater: "greater", question: "question", asciitilde: "asciitilde",
  "!": "exclam", "@": "at", "#": "numbersign", "$": "dollar", "%": "percent", "&": "ampersand",
  "*": "asterisk", "(": "parenleft", ")": "parenright", "_": "underscore", "{": "braceleft",
  "}": "braceright", "|": "bar", ":": "colon", '"': "quotedbl", "<": "less", ">": "greater", "?": "question",
  "ç": "Ccedilla", ccedilla: "Ccedilla",
  "á": "Aacute", aacute: "Aacute", "à": "Agrave", agrave: "Agrave",
  "â": "Acircumflex", acircumflex: "Acircumflex", "ã": "Atilde", atilde: "Atilde",
  "ä": "Adiaeresis", adiaeresis: "Adiaeresis",
  "é": "Eacute", eacute: "Eacute", "è": "Egrave", egrave: "Egrave",
  "ê": "Ecircumflex", ecircumflex: "Ecircumflex", "ë": "Ediaeresis", ediaeresis: "Ediaeresis",
  "í": "Iacute", iacute: "Iacute", "ì": "Igrave", igrave: "Igrave",
  "ó": "Oacute", oacute: "Oacute", "ò": "Ograve", ograve: "Ograve",
  "ô": "Ocircumflex", ocircumflex: "Ocircumflex", "õ": "Otilde", otilde: "Otilde",
  "ö": "Odiaeresis", odiaeresis: "Odiaeresis", "ú": "Uacute", uacute: "Uacute",
  "ù": "Ugrave", ugrave: "Ugrave", "ü": "Udiaeresis", udiaeresis: "Udiaeresis",
  "ñ": "Ntilde", ntilde: "Ntilde", "ß": "ssharp", sharp: "ssharp",
  num0: "KP_0", num1: "KP_1", num2: "KP_2", num3: "KP_3", num4: "KP_4",
  num5: "KP_5", num6: "KP_6", num7: "KP_7", num8: "KP_8", num9: "KP_9",
  "num/": "KP_Divide", "num*": "KP_Multiply", "num-": "KP_Subtract", "num+": "KP_Add",
  "num.": "KP_Decimal", numenter: "KP_Enter",
  kp_0: "KP_0", kp_1: "KP_1", kp_2: "KP_2", kp_3: "KP_3", kp_4: "KP_4",
  kp_5: "KP_5", kp_6: "KP_6", kp_7: "KP_7", kp_8: "KP_8", kp_9: "KP_9",
  kp_divide: "KP_Divide", kp_multiply: "KP_Multiply", kp_subtract: "KP_Subtract",
  kp_add: "KP_Add", kp_decimal: "KP_Decimal", kp_enter: "KP_Enter",
  mediaplay: "XF86AudioPlay", mediapause: "XF86AudioPause", medianext: "XF86AudioNext",
  mediaprev: "XF86AudioPrev", mediastop: "XF86AudioStop",
  volumeup: "XF86AudioRaiseVolume", volumedown: "XF86AudioLowerVolume", volumemute: "XF86AudioMute",
  micmute: "XF86AudioMicMute",
  wheelup: "WheelUp", wheeldown: "WheelDown", wheelleft: "WheelLeft", wheelright: "WheelRight",
  mouseleft: "MouseLeft", mouseright: "MouseRight", mousemiddle: "MouseMiddle",
  mouseback: "MouseBack", mouseforward: "MouseForward"
};

function preprocess(value) {
  return String(value || "").replace(/(^|\+)num\+(?=$|\+)/gi, "$1KP_Add");
}

function normalize(value) {
  const parts = preprocess(value).split("+").map(s => s.trim());
  if (!parts.length || parts.some(s => !s)) return "";
  const mods = {};
  const keys = [];
  for (const part of parts) {
    const key = part.toLowerCase();
    if (MODS[key]) {
      mods[MODS[key]] = true;
    } else if (/^[a-z0-9]$/.test(key)) {
      keys.push(key.toUpperCase());
    } else if (/^f(?:[1-9]|1[0-9]|2[0-4])$/.test(key)) {
      keys.push(key.toUpperCase());
    } else if (Object.prototype.hasOwnProperty.call(KEYS, key)) {
      keys.push(KEYS[key]);
    } else if (/^xf86[a-z0-9]+$/.test(key)) {
      keys.push(XF86[key] || ("XF86" + key.slice(4)));
    } else {
      return "";
    }
  }
  if (keys.length !== 1 || (/^(Wheel|Mouse)/.test(keys[0]) && !Object.keys(mods).length))
    return "";
  return MOD_ORDER.filter(m => mods[m]).concat(keys).join("+");
}

function effective(value, mod) {
  const normalized = normalize(value);
  if (!normalized)
    return "";
  if (String(mod || "").toLowerCase() !== "alt")
    return normalized;
  const parts = normalized.split("+");
  const key = parts.pop();
  const mods = {};
  for (const part of parts)
    mods[part === "Mod" ? "Alt" : part] = true;
  return MOD_ORDER.filter(m => mods[m]).concat(key).join("+");
}

function key(value) {
  const text = String(value || "").trim();
  if (!text) return "";
  const lower = text.toLowerCase();
  if (MODS[lower]) return "";
  if (Object.prototype.hasOwnProperty.call(KEYS, lower)) return KEYS[lower];
  if (/^[a-z0-9]$/.test(lower)) return lower.toUpperCase();
  if (/^f(?:[1-9]|1[0-9]|2[0-4])$/.test(lower)) return lower.toUpperCase();
  const normalized = normalize(text);
  if (normalized) {
    const parts = normalized.split("+");
    return parts[parts.length - 1];
  }
  return "";
}

const ACTION_RE = /^[a-z][a-z0-9-]*(?: [^\s\u0000-\u001f\u007f]+(?: +[^\s\u0000-\u001f\u007f]+)*)?$/;
const WHEEL_KEY_RE = /^Wheel/;

function scopeOf(row) {
  return row && typeof row.submap === "string" ? row.submap : "";
}

function scopeKey(row) {
  return JSON.stringify([scopeOf(row), normalize(row && row.chord)]);
}

function isValidSubmap(value) {
  if (value === undefined || value === null || value === "")
    return true;
  if (typeof value !== "string")
    return false;
  if (value === "disable" || value.indexOf("]") !== -1)
    return false;
  for (let i = 0; i < value.length; i++) {
    const code = value.charCodeAt(i);
    if (code < 32 || code === 127)
      return false;
  }
  return true;
}

function isValidRelease(value) {
  if (value === undefined || value === null || value === "")
    return true;
  if (typeof value !== "string")
    return false;
  if (/[\u0000-\u001f\u007f]/.test(value))
    return false;
  return ACTION_RE.test(value);
}

function releaseAllowedForChord(release, chord) {
  if (!release)
    return true;
  const normalized = normalize(chord);
  if (!normalized)
    return true;
  return !WHEEL_KEY_RE.test(normalized.split("+").pop());
}

function conflicts(rows, mod) {
  const list = Array.isArray(rows) ? rows : [];
  const seen = {};
  const result = {};
  for (const row of list) {
    if (!row || row.enabled === false)
      continue;
    const normalized = effective(row.chord, mod);
    if (!normalized)
      continue;
    const key = JSON.stringify([scopeOf(row), normalized]);
    if (seen[key]) {
      result[row.id] = seen[key].id;
      result[seen[key].id] = row.id;
    } else {
      seen[key] = row;
    }
  }
  return result;
}

function adoptSwitcherDefaults(rows, overrides) {
  return rows.filter(row => !(
    (row.id === "shell.switcher" || row.id === "shell.switcher.previous")
    && !Object.prototype.hasOwnProperty.call(overrides, row.id)
    && rows.some(other => other !== row && normalize(other.chord) === normalize(row.chord)
        && scopeOf(other) === scopeOf(row))));
}

function keyName(event) {
  const key = event.key;
  const keypad = (event.modifiers & Qt.KeypadModifier) !== 0;
  const map = {};
  if (keypad) {
    if (key >= Qt.Key_0 && key <= Qt.Key_9)
      return "KP_" + String.fromCharCode(key);
    map[Qt.Key_Plus] = "KP_Add";
    map[Qt.Key_Minus] = "KP_Subtract";
    map[Qt.Key_Asterisk] = "KP_Multiply";
    map[Qt.Key_Slash] = "KP_Divide";
    map[Qt.Key_Period] = "KP_Decimal";
    map[Qt.Key_Enter] = "KP_Enter";
    map[Qt.Key_Return] = "KP_Enter";
    return map[key] || "";
  }
  if ((key >= Qt.Key_A && key <= Qt.Key_Z) || (key >= Qt.Key_0 && key <= Qt.Key_9))
    return String.fromCharCode(key);
  if (key >= Qt.Key_F1 && key <= Qt.Key_F24)
    return "F" + (key - Qt.Key_F1 + 1);
  map[Qt.Key_Escape] = "Escape";
  map[Qt.Key_Return] = "Return";
  map[Qt.Key_Enter] = "Return";
  map[Qt.Key_Space] = "Space";
  map[Qt.Key_Tab] = "Tab";
  map[Qt.Key_Backtab] = "ISO_Left_Tab";
  map[Qt.Key_Left] = "Left";
  map[Qt.Key_Right] = "Right";
  map[Qt.Key_Up] = "Up";
  map[Qt.Key_Down] = "Down";
  map[Qt.Key_Print] = "Print";
  map[Qt.Key_Backspace] = "BackSpace";
  map[Qt.Key_Delete] = "Delete";
  map[Qt.Key_Home] = "Home";
  map[Qt.Key_End] = "End";
  map[Qt.Key_Insert] = "Insert";
  map[Qt.Key_PageUp] = "Prior";
  map[Qt.Key_PageDown] = "Next";
  map[Qt.Key_CapsLock] = "Caps_Lock";
  map[Qt.Key_Comma] = "comma";
  map[Qt.Key_Period] = "period";
  map[Qt.Key_Minus] = "minus";
  map[Qt.Key_Equal] = "equal";
  map[Qt.Key_Plus] = "plus";
  map[Qt.Key_BracketLeft] = "bracketleft";
  map[Qt.Key_BracketRight] = "bracketright";
  map[Qt.Key_Backslash] = "backslash";
  map[Qt.Key_Semicolon] = "semicolon";
  map[Qt.Key_Apostrophe] = "apostrophe";
  map[Qt.Key_QuoteLeft] = "grave";
  map[Qt.Key_Slash] = "slash";
  map[Qt.Key_Exclam] = "exclam";
  map[Qt.Key_At] = "at";
  map[Qt.Key_NumberSign] = "numbersign";
  map[Qt.Key_Dollar] = "dollar";
  map[Qt.Key_Percent] = "percent";
  map[Qt.Key_AsciiCircum] = "asciicircum";
  map[Qt.Key_Ampersand] = "ampersand";
  map[Qt.Key_Asterisk] = "asterisk";
  map[Qt.Key_ParenLeft] = "parenleft";
  map[Qt.Key_ParenRight] = "parenright";
  map[Qt.Key_Underscore] = "underscore";
  map[Qt.Key_BraceLeft] = "braceleft";
  map[Qt.Key_BraceRight] = "braceright";
  map[Qt.Key_Bar] = "bar";
  map[Qt.Key_Colon] = "colon";
  map[Qt.Key_QuoteDbl] = "quotedbl";
  map[Qt.Key_Less] = "less";
  map[Qt.Key_Greater] = "greater";
  map[Qt.Key_Question] = "question";
  map[Qt.Key_AsciiTilde] = "asciitilde";
  if (Qt.Key_MediaPlay !== undefined) map[Qt.Key_MediaPlay] = "XF86AudioPlay";
  if (Qt.Key_MediaPause !== undefined) map[Qt.Key_MediaPause] = "XF86AudioPause";
  if (Qt.Key_MediaTogglePlayPause !== undefined) map[Qt.Key_MediaTogglePlayPause] = "XF86AudioPlay";
  if (Qt.Key_MediaNext !== undefined) map[Qt.Key_MediaNext] = "XF86AudioNext";
  if (Qt.Key_MediaPrevious !== undefined) map[Qt.Key_MediaPrevious] = "XF86AudioPrev";
  if (Qt.Key_MediaStop !== undefined) map[Qt.Key_MediaStop] = "XF86AudioStop";
  if (Qt.Key_VolumeUp !== undefined) map[Qt.Key_VolumeUp] = "XF86AudioRaiseVolume";
  if (Qt.Key_VolumeDown !== undefined) map[Qt.Key_VolumeDown] = "XF86AudioLowerVolume";
  if (Qt.Key_VolumeMute !== undefined) map[Qt.Key_VolumeMute] = "XF86AudioMute";
  if (Qt.Key_Dead_Acute !== undefined) map[Qt.Key_Dead_Acute] = "dead_acute";
  if (Qt.Key_Dead_Grave !== undefined) map[Qt.Key_Dead_Grave] = "dead_grave";
  if (Qt.Key_Dead_Tilde !== undefined) map[Qt.Key_Dead_Tilde] = "dead_tilde";
  if (Qt.Key_Dead_Circumflex !== undefined) map[Qt.Key_Dead_Circumflex] = "dead_circumflex";
  if (Qt.Key_Dead_Diaeresis !== undefined) map[Qt.Key_Dead_Diaeresis] = "dead_diaeresis";
  return map[key] || "";
}

function fromEvent(event) {
  const key = keyName(event);
  if (!key) return "";
  const mods = [];
  if (event.modifiers & Qt.MetaModifier) mods.push("Mod");
  if (event.modifiers & Qt.ControlModifier) mods.push("Ctrl");
  if (event.modifiers & Qt.AltModifier) mods.push("Alt");
  if (event.modifiers & Qt.ShiftModifier) mods.push("Shift");
  return normalize(mods.concat(key).join("+"));
}
