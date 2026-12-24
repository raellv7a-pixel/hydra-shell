var applicationIcons = {
  all: "grid-dots",
  AudioVideo: "folder-multimedia",
  Chat: "users",
  Development: "folder-development",
  Education: "folder-education",
  Game: "folder-games",
  Graphics: "folder-creativity",
  Network: "settings-network",
  Office: "folder-productivity",
  System: "folder-system",
  Misc: "folder-utilities",
  WebBrowser: "folder-internet"
};

var smartFolderIcons = {
  tools: "folder-tools",
  productivity: "folder-productivity",
  creativity: "folder-creativity",
  social: "users",
  games: "folder-games",
  media: "folder-multimedia"
};


// Existing semantic Tabler names only; the picker never invents glyphs.
var folderIconChoices = [
  "folder", "folder-open", "folder-code", "folder-heart", "folder-star",
  "folder-share", "folder-cog", "folder-bolt", "folder-search", "folder-plus",
  "briefcase", "code", "palette", "music", "users", "device-gamepad-2",
  "star", "heart", "book", "camera", "photo", "video", "headphones",
  "microphone-2", "world", "terminal-2", "rocket", "school", "tools",
  "settings", "home", "file-text", "map-pin", "calendar", "clock", "shield",
  "lock", "database", "server", "cloud", "leaf", "bolt", "gift", "pencil",
  "award", "layout-dashboard", "apps"
];

var folderColorKeys = ["primary", "secondary", "tertiary", "neutral"];

function categoryIcon(category, provider, defaultProvider) {
  if (provider === defaultProvider && applicationIcons[category])
    return applicationIcons[category];
  return provider?.categoryIcons?.[category] || "grid-dots";
}

function folderIcon(folder) {
  if (folder?.mode === "smart")
    return smartFolderIcons[folder.id] || folder.icon || "folder";
  return folder?.icon || "folder";
}

function folderColor(folder) {
  return folder && folderColorKeys.includes(folder.color) ? folder.color : "primary";
}

