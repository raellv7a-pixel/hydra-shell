.pragma library

// Curated XKB presets for the visual keyboard picker. Custom layouts stay available in advanced fields.

const MOD_ROWS = [
  ["⌃", "❖", "⌥", "␣", "⌥", "❖", "⌃"]
];

const US_ROWS = [
  ["`", "1", "2", "3", "4", "5", "6", "7", "8", "9", "0", "-", "="],
  ["⇥", "Q", "W", "E", "R", "T", "Y", "U", "I", "O", "P", "[", "]", "\\"],
  ["⇪", "A", "S", "D", "F", "G", "H", "J", "K", "L", ";", "'", "↵"],
  ["⇧", "Z", "X", "C", "V", "B", "N", "M", ",", ".", "/", "⇧"],
  MOD_ROWS[0]
];

const DVORAK_ROWS = [
  US_ROWS[0],
  ["⇥", "'", ",", ".", "P", "Y", "F", "G", "C", "R", "L", "/", "=", "\\"],
  ["⇪", "A", "O", "E", "U", "I", "D", "H", "T", "N", "S", "-", "↵"],
  ["⇧", ";", "Q", "J", "K", "X", "B", "M", "W", "V", "Z", "⇧"],
  MOD_ROWS[0]
];

const COLEMAK_ROWS = [
  US_ROWS[0],
  ["⇥", "Q", "W", "F", "P", "G", "J", "L", "U", "Y", ";", "[", "]", "\\"],
  ["⇪", "A", "R", "S", "T", "D", "H", "N", "E", "I", "O", "'", "↵"],
  ["⇧", "Z", "X", "C", "V", "B", "K", "M", ",", ".", "/", "⇧"],
  MOD_ROWS[0]
];

const LAYOUTS = [
  {
    id: "us", labelKey: "studioFields.ui.keyboard.layout_us", descriptionKey: "studioFields.ui.keyboard.layout_us_description",
    rows: US_ROWS,
    variants: [
      { id: "", labelKey: "studioFields.ui.keyboard.variant_default" },
      { id: "intl", labelKey: "studioFields.ui.keyboard.variant_intl" },
      { id: "altgr-intl", labelKey: "studioFields.ui.keyboard.variant_altgr_intl" },
      { id: "colemak", labelKey: "studioFields.ui.keyboard.variant_colemak" },
      { id: "dvorak", labelKey: "studioFields.ui.keyboard.variant_dvorak" }
    ]
  },
  {
    id: "br", labelKey: "studioFields.ui.keyboard.layout_br", descriptionKey: "studioFields.ui.keyboard.layout_br_description",
    rows: [
      ["'", "1", "2", "3", "4", "5", "6", "7", "8", "9", "0", "-", "="],
      ["⇥", "Q", "W", "E", "R", "T", "Y", "U", "I", "O", "P", "´", "[", "]"],
      ["⇪", "A", "S", "D", "F", "G", "H", "J", "K", "L", "Ç", "~", "↵"],
      ["⇧", "Z", "X", "C", "V", "B", "N", "M", ",", ".", ";", "/", "⇧"],
      MOD_ROWS[0]
    ],
    variants: [
      { id: "", labelKey: "studioFields.ui.keyboard.variant_default" },
      { id: "abnt2", labelKey: "studioFields.ui.keyboard.variant_abnt2" },
      { id: "nodeadkeys", labelKey: "studioFields.ui.keyboard.variant_nodeadkeys" }
    ]
  },
  {
    id: "de", labelKey: "studioFields.ui.keyboard.layout_de", descriptionKey: "studioFields.ui.keyboard.layout_de_description",
    rows: [
      ["^", "1", "2", "3", "4", "5", "6", "7", "8", "9", "0", "ß", "´"],
      ["⇥", "Q", "W", "E", "R", "T", "Z", "U", "I", "O", "P", "Ü", "+"],
      ["⇪", "A", "S", "D", "F", "G", "H", "J", "K", "L", "Ö", "Ä", "#", "↵"],
      ["⇧", "<", "Y", "X", "C", "V", "B", "N", "M", ",", ".", "-", "⇧"],
      MOD_ROWS[0]
    ],
    variants: [
      { id: "", labelKey: "studioFields.ui.keyboard.variant_default" },
      { id: "nodeadkeys", labelKey: "studioFields.ui.keyboard.variant_nodeadkeys" },
      { id: "neo", labelKey: "studioFields.ui.keyboard.variant_neo" }
    ]
  },
  {
    id: "fr", labelKey: "studioFields.ui.keyboard.layout_fr", descriptionKey: "studioFields.ui.keyboard.layout_fr_description",
    rows: [
      ["²", "&", "É", "\"", "'", "(", "-", "È", "_", "Ç", "À", ")", "="],
      ["⇥", "A", "Z", "E", "R", "T", "Y", "U", "I", "O", "P", "^", "$"],
      ["⇪", "Q", "S", "D", "F", "G", "H", "J", "K", "L", "M", "Ù", "*", "↵"],
      ["⇧", "<", "W", "X", "C", "V", "B", "N", ",", ";", ":", "!", "⇧"],
      MOD_ROWS[0]
    ],
    variants: [
      { id: "", labelKey: "studioFields.ui.keyboard.variant_default" },
      { id: "azerty", labelKey: "studioFields.ui.keyboard.variant_azerty" },
      { id: "bepo", labelKey: "studioFields.ui.keyboard.variant_bepo" },
      { id: "nodeadkeys", labelKey: "studioFields.ui.keyboard.variant_nodeadkeys" }
    ]
  },
  {
    id: "es", labelKey: "studioFields.ui.keyboard.layout_es", descriptionKey: "studioFields.ui.keyboard.layout_es_description",
    rows: [
      ["º", "1", "2", "3", "4", "5", "6", "7", "8", "9", "0", "'", "¡"],
      ["⇥", "Q", "W", "E", "R", "T", "Y", "U", "I", "O", "P", "`", "+"],
      ["⇪", "A", "S", "D", "F", "G", "H", "J", "K", "L", "Ñ", "´", "Ç", "↵"],
      ["⇧", "<", "Z", "X", "C", "V", "B", "N", "M", ",", ".", "-", "⇧"],
      MOD_ROWS[0]
    ],
    variants: [
      { id: "", labelKey: "studioFields.ui.keyboard.variant_default" },
      { id: "nodeadkeys", labelKey: "studioFields.ui.keyboard.variant_nodeadkeys" },
      { id: "catalan", labelKey: "studioFields.ui.keyboard.variant_catalan" }
    ]
  },
  {
    id: "pt", labelKey: "studioFields.ui.keyboard.layout_pt", descriptionKey: "studioFields.ui.keyboard.layout_pt_description",
    rows: [
      ["\\", "1", "2", "3", "4", "5", "6", "7", "8", "9", "0", "'", "«"],
      ["⇥", "Q", "W", "E", "R", "T", "Y", "U", "I", "O", "P", "+", "´"],
      ["⇪", "A", "S", "D", "F", "G", "H", "J", "K", "L", "Ç", "º", "~", "↵"],
      ["⇧", "<", "Z", "X", "C", "V", "B", "N", "M", ",", ".", "-", "⇧"],
      MOD_ROWS[0]
    ],
    variants: [
      { id: "", labelKey: "studioFields.ui.keyboard.variant_default" },
      { id: "nodeadkeys", labelKey: "studioFields.ui.keyboard.variant_nodeadkeys" }
    ]
  },
  {
    id: "gb", labelKey: "studioFields.ui.keyboard.layout_gb", descriptionKey: "studioFields.ui.keyboard.layout_gb_description",
    rows: [
      ["`", "1", "2", "3", "4", "5", "6", "7", "8", "9", "0", "-", "="],
      ["⇥", "Q", "W", "E", "R", "T", "Y", "U", "I", "O", "P", "[", "]"],
      ["⇪", "A", "S", "D", "F", "G", "H", "J", "K", "L", ";", "#", "↵"],
      ["⇧", "\\", "Z", "X", "C", "V", "B", "N", "M", ",", ".", "/", "⇧"],
      MOD_ROWS[0]
    ],
    variants: [
      { id: "", labelKey: "studioFields.ui.keyboard.variant_default" },
      { id: "extd", labelKey: "studioFields.ui.keyboard.variant_extd" },
      { id: "intl", labelKey: "studioFields.ui.keyboard.variant_intl" }
    ]
  },
  {
    id: "it", labelKey: "studioFields.ui.keyboard.layout_it", descriptionKey: "studioFields.ui.keyboard.layout_it_description",
    rows: [
      ["\\", "1", "2", "3", "4", "5", "6", "7", "8", "9", "0", "'", "ì"],
      ["⇥", "Q", "W", "E", "R", "T", "Y", "U", "I", "O", "P", "è", "+"],
      ["⇪", "A", "S", "D", "F", "G", "H", "J", "K", "L", "ò", "à", "ù", "↵"],
      ["⇧", "<", "Z", "X", "C", "V", "B", "N", "M", ",", ".", "-", "⇧"],
      MOD_ROWS[0]
    ],
    variants: [
      { id: "", labelKey: "studioFields.ui.keyboard.variant_default" },
      { id: "nodeadkeys", labelKey: "studioFields.ui.keyboard.variant_nodeadkeys" }
    ]
  },
  {
    id: "ru", labelKey: "studioFields.ui.keyboard.layout_ru", descriptionKey: "studioFields.ui.keyboard.layout_ru_description",
    rows: [
      ["ё", "1", "2", "3", "4", "5", "6", "7", "8", "9", "0", "-", "="],
      ["⇥", "Й", "Ц", "У", "К", "Е", "Н", "Г", "Ш", "Щ", "З", "Х", "Ъ"],
      ["⇪", "Ф", "Ы", "В", "А", "П", "Р", "О", "Л", "Д", "Ж", "Э", "↵"],
      ["⇧", "Я", "Ч", "С", "М", "И", "Т", "Ь", "Б", "Ю", ".", "⇧"],
      MOD_ROWS[0]
    ],
    variants: [
      { id: "", labelKey: "studioFields.ui.keyboard.variant_default" },
      { id: "phonetic", labelKey: "studioFields.ui.keyboard.variant_phonetic" },
      { id: "typewriter", labelKey: "studioFields.ui.keyboard.variant_typewriter" }
    ]
  }
];

const MODELS = [
  { id: "", labelKey: "studioFields.ui.keyboard.model_default" },
  { id: "pc105", labelKey: "studioFields.ui.keyboard.model_pc105" },
  { id: "pc104", labelKey: "studioFields.ui.keyboard.model_pc104" },
  { id: "pc101", labelKey: "studioFields.ui.keyboard.model_pc101" },
  { id: "pc103", labelKey: "studioFields.ui.keyboard.model_pc103" },
  { id: "apple", labelKey: "studioFields.ui.keyboard.model_apple" },
  { id: "applealu_ansi", labelKey: "studioFields.ui.keyboard.model_apple_ansi" },
  { id: "applealu_iso", labelKey: "studioFields.ui.keyboard.model_apple_iso" },
  { id: "asus_laptop", labelKey: "studioFields.ui.keyboard.model_laptop" }
];

const OPTIONS = [
  { id: "grp:alt_shift_toggle", labelKey: "studioFields.ui.keyboard.option_alt_shift" },
  { id: "grp:win_space_toggle", labelKey: "studioFields.ui.keyboard.option_super_space" },
  { id: "grp:caps_toggle", labelKey: "studioFields.ui.keyboard.option_caps_toggle" },
  { id: "caps:escape", labelKey: "studioFields.ui.keyboard.option_caps_escape" },
  { id: "ctrl:nocaps", labelKey: "studioFields.ui.keyboard.option_caps_ctrl" },
  { id: "ctrl:swapcaps", labelKey: "studioFields.ui.keyboard.option_swap_ctrl_caps" },
  { id: "compose:ralt", labelKey: "studioFields.ui.keyboard.option_compose_ralt" },
  { id: "compose:menu", labelKey: "studioFields.ui.keyboard.option_compose_menu" },
  { id: "lv3:ralt_switch", labelKey: "studioFields.ui.keyboard.option_lv3_ralt" }
];

function findLayout(id) {
  const wanted = String(id || "").toLowerCase();
  return LAYOUTS.find(layout => layout.id === wanted) || null;
}

function rowsFor(layoutId, variant) {
  const id = String(layoutId || "").toLowerCase();
  const v = String(variant || "").toLowerCase();
  if (id === "us" && v === "dvorak") return DVORAK_ROWS;
  if (id === "us" && v === "colemak") return COLEMAK_ROWS;
  const layout = findLayout(id);
  return layout ? layout.rows : US_ROWS;
}

function variantsFor(layoutId) {
  const layout = findLayout(layoutId);
  if (!layout) return [{ id: "", labelKey: "studioFields.ui.keyboard.variant_default" }];
  return layout.variants;
}

function splitOptions(text) {
  return String(text || "").split(",").map(part => part.trim()).filter(Boolean);
}

function toggleOption(text, optionId, checked) {
  let parts = splitOptions(text);
  if (checked) {
    if (parts.indexOf(optionId) === -1) parts.push(optionId);
  } else {
    parts = parts.filter(part => part !== optionId);
  }
  return parts.join(",");
}
