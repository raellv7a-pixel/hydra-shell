pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.Commons
import qs.Services.Compositor
import qs.Widgets

// Standalone regression for Shortcut Studio conflict resolution and PT labels.
// Runs in the private checkout facade/XDG supplied by the test runner; uses only
// in-memory store state and never starts the backend, applies, or writes files.
ShellRoot {
  id: root

  property int passed: 0
  property int failed: 0

  function check(ok, name) {
    if (ok) {
      root.passed++;
      console.log("PASS: " + name);
    } else {
      root.failed++;
      console.error("FAIL: " + name);
    }
  }

  function makeRow(id, chord, extra) {
    const base = {
      "id": id,
      "label": id,
      "category": "QA",
      "chord": chord,
      "type": "command",
      "action": "true",
      "enabled": true,
      "source": "custom",
      "custom": true,
      "favorite": false,
      "repeat": false,
      "release": "",
      "submap": "",
      "allow_when_locked": false,
      "allow_when_inhibited": false,
      "cooldown_ms": 0,
      "compact": false
    };
    if (extra && typeof extra === "object") {
      for (const key of Object.keys(extra))
        base[key] = extra[key];
    }
    return base;
  }

  function reset(rows) {
    const store = ShortcutStudioStore;
    store.loaded = true;
    store.busy = false;
    store.pending = "";
    store.mod = "Alt";
    return store.begin(rows, "QA", "");
  }

  function findRow(store, id) {
    for (const row of store.rows || []) {
      if (row && row.id === id)
        return row;
    }
    return null;
  }

  function state(store) {
    return JSON.stringify({
                             "rows": store.rows,
                             "name": store.name,
                             "profileId": store.profileId
                           });
  }

  function testNewShortcutSwap() {
    const store = ShortcutStudioStore;
    reset([root.makeRow("keep", "Mod+Shift+Q")]);
    const before = root.state(store);
    const accepted = store.update({
                                    "id": "",
                                    "label": "Novo atalho",
                                    "chord": "Mod+Shift+Q",
                                    "action": "true",
                                    "enabled": true
                                  }, "swap");
    root.check(accepted === false, "new shortcut swap against Mod+Shift+Q returns false");
    root.check(root.state(store) === before, "new shortcut swap leaves rows and profile untouched");
    root.check(store.canUndo === false && store.canRedo === false, "new shortcut swap leaves history empty");
    root.check(store.undo() === false && store.redo() === false, "new shortcut swap leaves undo and redo unavailable");
    root.check(root.state(store) === before, "new shortcut swap still untouched after undo/redo attempts");
  }

  function testValidSwapWithHistory() {
    const store = ShortcutStudioStore;
    reset([
      root.makeRow("a", "Ctrl+F9"),
      root.makeRow("b", "Alt+Shift+Q")
    ]);
    const accepted = store.update({
                                    "id": "a",
                                    "chord": "Alt+Shift+Q"
                                  }, "swap");
    const a = root.findRow(store, "a");
    const b = root.findRow(store, "b");
    root.check(accepted === true, "valid swap Ctrl+F9 <-> Alt+Shift+Q succeeds");
    root.check(!!a && a.chord === "Alt+Shift+Q" && !!b && b.chord === "Ctrl+F9", "valid swap exchanges both combinations");
    root.check(!!a && a.enabled === true && !!b && b.enabled === true, "valid swap keeps both shortcuts active");
    root.check(store.canUndo === true, "valid swap records undo history");

    const undone = store.undo();
    const ua = root.findRow(store, "a");
    const ub = root.findRow(store, "b");
    root.check(undone === true && !!ua && ua.chord === "Ctrl+F9" && !!ub && ub.chord === "Alt+Shift+Q", "undo restores swapped combinations");
    root.check(store.canRedo === true, "undo records redo history");

    const redone = store.redo();
    const ra = root.findRow(store, "a");
    const rb = root.findRow(store, "b");
    root.check(redone === true && !!ra && ra.chord === "Alt+Shift+Q" && !!rb && rb.chord === "Ctrl+F9", "redo reapplies swapped combinations");
  }

  function testReplacePreservesPartnerChord() {
    const store = ShortcutStudioStore;
    reset([
      root.makeRow("a", "Ctrl+F10"),
      root.makeRow("b", "Alt+Shift+W")
    ]);
    const accepted = store.update({
                                    "id": "a",
                                    "chord": "Alt+Shift+W"
                                  }, "replace");
    const a = root.findRow(store, "a");
    const b = root.findRow(store, "b");
    root.check(accepted === true && !!a && a.enabled === true, "replace assigns the new combination");
    root.check(!!b && b.enabled === false, "replace disables the conflicting partner");
    root.check(!!b && b.chord === "Alt+Shift+W", "replace preserves the disabled partner's previous combination");
  }

  function testBlockedSwaps() {
    const store = ShortcutStudioStore;

    reset([
      root.makeRow("a", "Ctrl+F11", { "enabled": false }),
      root.makeRow("b", "Alt+Shift+Z")
    ]);
    let before = root.state(store);
    let accepted = store.update({
                                  "id": "a",
                                  "chord": "Alt+Shift+Z",
                                  "enabled": true
                                }, "swap");
    root.check(accepted === false && root.state(store) === before, "swap blocked when the edited previous shortcut is inactive");

    reset([
      root.makeRow("a", "Ctrl+F11"),
      root.makeRow("b", "Alt+Shift+Z", { "enabled": false })
    ]);
    before = root.state(store);
    accepted = store.update({
                              "id": "a",
                              "chord": "Alt+Shift+Z"
                            }, "swap");
    root.check(accepted === false && root.state(store) === before, "swap blocked when the only partner is inactive");

    reset([
      root.makeRow("a", "Ctrl+F12"),
      root.makeRow("b", "Alt+Shift+M"),
      root.makeRow("c", "Alt+Shift+M")
    ]);
    before = root.state(store);
    accepted = store.update({
                              "id": "a",
                              "chord": "Alt+Shift+M"
                            }, "swap");
    root.check(accepted === false && root.state(store) === before, "swap blocked when more than one shortcut conflicts");

    reset([
      root.makeRow("a", "Ctrl+F8", { "submap": "" }),
      root.makeRow("b", "Alt+Shift+R", { "submap": "resize" })
    ]);
    before = root.state(store);
    accepted = store.update({
                              "id": "a",
                              "chord": "Alt+Shift+R",
                              "submap": ""
                            }, "swap");
    root.check(accepted === false && root.state(store) === before, "swap blocked when conflicts are in different scopes");
  }

  function testPortugueseLabels() {
    I18n.langCode = "pt";

    const closeLabel = String(StudioText.actionName("umbriel", "window-close", "window-close") || "");
    const closeLower = closeLabel.toLowerCase();
    const closeKeywords = String(StudioText.keywords("umbriel", "window-close") || "").toLowerCase();
    root.check(closeLabel !== "" && closeLower !== "window-close", "PT window-close is not the technical identifier");
    root.check(closeLower.indexOf("window") === -1 && closeLower.indexOf("close") === -1, "PT window-close label is not English");
    root.check((closeLower + " " + closeKeywords).indexOf("fechar") !== -1
               && (closeLower + " " + closeKeywords).indexOf("encerrar") !== -1,
               "PT window-close recognizes both fechar and encerrar");

    const launcherLabel = String(StudioText.actionName("hydra", "launcher toggle", "launcher toggle") || "");
    const launcherLower = launcherLabel.toLowerCase();
    const launcherKeywords = String(StudioText.keywords("hydra", "launcher toggle") || "").toLowerCase();
    const launcherText = launcherLower + " " + launcherKeywords;
    root.check(launcherLabel !== "" && launcherLower !== "launcher toggle", "PT launcher toggle is not the raw technical label");
    root.check(launcherLower.indexOf("launcher") === -1 && launcherLower.indexOf("toggle") === -1, "PT launcher toggle label is not English");
    root.check(launcherText.indexOf("lançador") !== -1 || launcherText.indexOf("iniciador") !== -1, "PT launcher toggle names the launcher in Portuguese");

    const chordAlt = String(StudioText.chord("Mod+Shift+Q", "Alt") || "");
    const chordSuper = String(StudioText.chord("Mod+Shift+Q", "Super") || "");
    root.check(chordAlt.toLowerCase().indexOf("alt") !== -1 && !/\bmod\b/i.test(chordAlt), "Mod chord renders physical Alt when configured as Alt");
    root.check(chordSuper.toLowerCase().indexOf("super") !== -1 && !/\bmod\b/i.test(chordSuper), "Mod chord renders physical Super when configured as Super");
  }

  function run() {
    root.testNewShortcutSwap();
    root.testValidSwapWithHistory();
    root.testReplacePreservesPartnerChord();
    root.testBlockedSwaps();
    root.testPortugueseLabels();
    console.log("SUMMARY: " + root.passed + " passed, " + root.failed + " failed");
    Qt.quit();
  }

  Component.onCompleted: Qt.callLater(root.run)
}
