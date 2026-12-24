.pragma library

function plainText(value) {
  return String(value || "")
    .replace(/<[^>]*>/g, " ")
    .replace(/&lt;/g, "<")
    .replace(/&gt;/g, ">")
    .replace(/&quot;/g, "\"")
    .replace(/&#39;/g, "'")
    .replace(/&amp;/g, "&")
    .replace(/\s+/g, " ")
    .trim();
}

function initials(value) {
  const text = String(value || "").trim();
  if (text === "")
    return "?";
  const words = text.split(/[\s._-]+/).filter(function (word) {
    return word.length > 0;
  });
  if (words.length === 0)
    return "?";
  if (words.length === 1)
    return words[0].charAt(0).toUpperCase();
  return (words[0].charAt(0) + words[words.length - 1].charAt(0)).toUpperCase();
}

function timestampMs(value) {
  if (value instanceof Date)
    return value.getTime();
  const numeric = Number(value);
  return isFinite(numeric) ? numeric : 0;
}

function previewText(summary, body) {
  const title = plainText(summary);
  const message = plainText(body);
  if (title !== "" && message !== "")
    return title + ": " + message;
  return title || message;
}

function safeImageSource(source, notificationsDir) {
  if (source === undefined || source === null)
    return "";
  const value = String(source).trim();
  if (value === "" || value.length > 8 * 1024 * 1024)
    return "";
  const lower = value.toLowerCase();
  if (lower.startsWith("image://qsimage/") || lower.startsWith("data:image/")) {
    if (value.indexOf("..") >= 0 || value.indexOf("\u0000") >= 0)
      return "";
    if (value.indexOf("%") >= 0) {
      try {
        if (decodeURIComponent(value).indexOf("..") >= 0)
          return "";
      } catch (e) {
        return "";
      }
    }
    return value;
  }
  if (lower.startsWith("http://") || lower.startsWith("https://") || lower.startsWith("ftp://") || lower.startsWith("//") || lower.startsWith("qrc:") || lower.startsWith("resource:"))
    return "";
  let path = value;
  if (lower.startsWith("file://")) {
    path = value.substring(7);
  } else if (value.indexOf("://") >= 0) {
    return "";
  }
  if (path.indexOf("%") >= 0) {
    try {
      path = decodeURIComponent(path);
    } catch (e) {
      return "";
    }
  }
  if (!path.startsWith("/") || path.indexOf("..") >= 0 || path.indexOf("\u0000") >= 0)
    return "";
  let dir = String(notificationsDir || "");
  if (dir !== "" && !dir.endsWith("/"))
    dir += "/";
  if (dir === "" || !path.startsWith(dir) || path.length <= dir.length)
    return "";
  return value;
}

function isSafeExternalUrl(link) {
  const value = String(link || "").trim().toLowerCase();
  return value.startsWith("http://") || value.startsWith("https://") || value.startsWith("mailto:");
}
