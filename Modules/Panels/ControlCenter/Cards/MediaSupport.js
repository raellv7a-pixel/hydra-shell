.pragma library

// Session cache for ambient colours sampled from album artwork. Keeping raw
// RGB values lets the QML side tune them against the active Hydra palette.
var colors = ({})
var order = []
var maxEntries = 24

function cached(url) {
  if (!url)
    return null;
  var entry = colors[url];
  return entry ? entry : null;
}

function remember(url, color) {
  if (!url || !color)
    return color;
  if (!colors[url]) {
    order.push(url);
    if (order.length > maxEntries) {
      var stale = order.shift();
      delete colors[stale];
    }
  }
  colors[url] = color;
  return color;
}
