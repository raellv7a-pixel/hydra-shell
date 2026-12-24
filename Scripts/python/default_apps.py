#!/usr/bin/env python3
"""List and change system default applications through GIO."""
from __future__ import annotations

import json
import os
import sys
from pathlib import Path

import gi

gi.require_version("Gio", "2.0")
gi.require_version("GioUnix", "2.0")
from gi.repository import Gio, GLib, GioUnix


ROLE_TYPES = (
    (
        "browser",
        (
            "x-scheme-handler/http",
            "x-scheme-handler/https",
            "text/html",
        ),
    ),
    ("files", ("inode/directory",)),
    ("mail", ("x-scheme-handler/mailto",)),
    (
        "text",
        (
            "text/plain",
            "text/markdown",
            "text/x-markdown",
            "text/csv",
        ),
    ),
    ("pdf", ("application/pdf",)),
    (
        "image",
        (
            "image/jpeg",
            "image/png",
            "image/gif",
            "image/webp",
            "image/svg+xml",
            "image/bmp",
            "image/tiff",
            "image/avif",
            "image/heic",
            "image/heif",
        ),
    ),
    (
        "audio",
        (
            "audio/mpeg",
            "audio/mp4",
            "audio/x-m4a",
            "audio/aac",
            "audio/flac",
            "audio/ogg",
            "audio/opus",
            "audio/wav",
            "audio/x-wav",
            "audio/webm",
        ),
    ),
    (
        "video",
        (
            "video/mp4",
            "video/mpeg",
            "video/ogg",
            "video/webm",
            "video/quicktime",
            "video/x-matroska",
            "video/x-msvideo",
            "video/3gpp",
        ),
    ),
)
ROLES = dict(ROLE_TYPES)
_MISSING = object()


class DefaultAppsError(Exception):
    """A user-facing failure that can be returned as JSON."""


def _safe_id(app):
    try:
        value = app.get_id()
    except (AttributeError, GLib.Error, TypeError):
        return None
    if not isinstance(value, str):
        return None
    value = value.strip()
    if (
        not value
        or not value.endswith(".desktop")
        or value.startswith(".")
        or "/" in value
        or "\\" in value
        or "\x00" in value
    ):
        return None
    return value


def _safe_name(app):
    try:
        value = app.get_name()
    except (AttributeError, GLib.Error, TypeError):
        return None
    if not isinstance(value, str):
        return None
    value = value.strip()
    return value or None


def _app_is_visible(app):
    try:
        if app.get_is_hidden():
            return False
    except (AttributeError, GLib.Error, TypeError):
        pass
    try:
        return bool(app.should_show())
    except (AttributeError, GLib.Error, TypeError):
        return False


def _app_types(app):
    try:
        raw_types = app.get_supported_types() or ()
    except (AttributeError, GLib.Error, TypeError):
        return set()
    result = set()
    for value in raw_types:
        if isinstance(value, str) and value.strip():
            result.add(value.strip().lower())
    return result


def _visible_apps():
    try:
        raw_apps = GioUnix.DesktopAppInfo.get_all() or ()
    except (GLib.Error, TypeError) as exc:
        raise DefaultAppsError(f"Could not read installed applications: {exc}") from exc

    records = {}
    for app in raw_apps:
        app_id = _safe_id(app)
        name = _safe_name(app)
        if app_id is None or name is None or not _app_is_visible(app):
            continue
        types = _app_types(app)
        current = records.get(app_id)
        if current is None:
            records[app_id] = {
                "app": app,
                "id": app_id,
                "name": name,
                "types": types,
            }
        else:
            current["types"].update(types)
    return list(records.values())


def _supported_types(app_types, role_types):
    # An HTML editor isn't a web browser. Never assign media that the
    # selected application does not advertise (e.g. HEIC to Firefox).
    if role_types == ROLES["browser"] and not {"x-scheme-handler/http", "x-scheme-handler/https"} <= app_types:
        return ()
    return tuple(t for t in role_types if t in app_types or t.split("/", 1)[0] + "/*" in app_types)


def _default_id(type_name):
    try:
        if type_name.startswith("x-scheme-handler/"):
            scheme = type_name.split("/", 1)[1]
            app = Gio.AppInfo.get_default_for_uri_scheme(scheme)
        else:
            app = Gio.AppInfo.get_default_for_type(type_name, False)
    except (GLib.Error, TypeError) as exc:
        raise DefaultAppsError(f"Could not read the default for {type_name}: {exc}") from exc
    if app is None:
        return None
    return _safe_id(app)


def _recommended_rank(types, allowed_ids):
    rank = {}
    for type_name in types:
        try:
            recommended = Gio.AppInfo.get_recommended_for_type(type_name) or ()
        except (GLib.Error, TypeError):
            continue
        for app in recommended:
            app_id = _safe_id(app)
            if app_id in allowed_ids and app_id not in rank:
                rank[app_id] = len(rank)
    return rank


def list_roles():
    records = _visible_apps()
    roles = []
    for role_id, types in ROLE_TYPES:
        candidates = [
            record for record in records if _supported_types(record["types"], types)
        ]
        by_id = {record["id"]: record for record in candidates}
        recommended = _recommended_rank(types, set(by_id))
        candidates.sort(
            key=lambda record: (
                0 if record["id"] in recommended else 1,
                recommended.get(record["id"], 0),
                record["name"].casefold(),
                record["name"],
                record["id"],
            )
        )
        configured = {
            value for value in (_default_id(type_name) for type_name in types)
            if value is not None
        }
        if len(configured) == 1:
            current = next(iter(configured))
            if current not in by_id:
                current = None
        else:
            current = None
        roles.append(
            {
                "id": role_id,
                "current": current,
                "options": [
                    {"id": record["id"], "name": record["name"]}
                    for record in candidates
                ],
                "types": list(types),
            }
        )
    return roles


def _config_home():
    configured = os.environ.get("XDG_CONFIG_HOME", "")
    if configured and os.path.isabs(configured):
        return Path(configured)
    home = os.environ.get("HOME")
    if home:
        return Path(home) / ".config"
    return Path.home() / ".config"


def _desktop_mimeapps_names():
    names = []
    for item in os.environ.get("XDG_CURRENT_DESKTOP", "").split(":"):
        desktop = item.strip().lower()
        if (
            not desktop
            or desktop.startswith(".")
            or "/" in desktop
            or "\\" in desktop
            or "\x00" in desktop
        ):
            continue
        name = f"{desktop}-mimeapps.list"
        if name not in names:
            names.append(name)
    return names


def _config_mimeapps_paths():
    config_home = _config_home()
    paths = [config_home / "mimeapps.list"]
    for name in _desktop_mimeapps_names():
        path = config_home / name
        if path.is_file():
            paths.append(path)
    return paths


def _snapshot_files(paths):
    snapshot = {}
    for path in paths:
        try:
            if path.exists():
                snapshot[path] = path.read_bytes()
            else:
                snapshot[path] = _MISSING
        except OSError as exc:
            raise DefaultAppsError(f"Could not preserve {path}: {exc}") from exc
    return snapshot


def _restore_files(snapshot):
    for path, contents in snapshot.items():
        if contents is _MISSING:
            try:
                path.unlink()
            except OSError:
                pass
        else:
            try:
                path.write_bytes(contents)
            except OSError:
                pass


def _harmonize_desktop_overrides(types, desktop_id):
    config_home = _config_home()
    for name in _desktop_mimeapps_names():
        path = config_home / name
        if not path.is_file():
            continue
        keyfile = GLib.KeyFile.new()
        try:
            keyfile.load_from_file(str(path), GLib.KeyFileFlags.KEEP_COMMENTS | GLib.KeyFileFlags.KEEP_TRANSLATIONS)
        except GLib.Error:
            continue
        changed = False
        for type_name in types:
            try:
                value = keyfile.get_string("Default Applications", type_name)
            except GLib.Error:
                continue
            if value.strip() != desktop_id:
                keyfile.set_string("Default Applications", type_name, desktop_id)
                changed = True
        if not changed:
            continue
        try:
            saved = keyfile.save_to_file(str(path))
        except GLib.Error as exc:
            raise DefaultAppsError(f"Could not update {path}: {exc}") from exc
        if not saved:
            raise DefaultAppsError(f"Could not update {path}")


def set_default(role_id, desktop_id):
    if role_id not in ROLES:
        raise DefaultAppsError(f"Unknown role: {role_id}")
    if (
        not isinstance(desktop_id, str)
        or not desktop_id
        or desktop_id != desktop_id.strip()
        or "/" in desktop_id
        or "\\" in desktop_id
        or "\x00" in desktop_id
    ):
        raise DefaultAppsError("Invalid desktop application id")

    types = ROLES[role_id]
    records = _visible_apps()
    target = next((record for record in records if record["id"] == desktop_id), None)
    types = _supported_types(target["types"], types) if target else ()
    if not types:
        raise DefaultAppsError(
            f"Application {desktop_id!r} is not available for role {role_id!r}"
        )

    snapshot = _snapshot_files(_config_mimeapps_paths())
    try:
        for type_name in types:
            try:
                changed = target["app"].set_as_default_for_type(type_name)
            except GLib.Error as exc:
                raise DefaultAppsError(
                    f"Could not set the default for {type_name}: {exc}"
                ) from exc
            if not changed:
                raise DefaultAppsError(
                    f"Could not set the default for {type_name}"
                )

        _harmonize_desktop_overrides(types, desktop_id)

        for type_name in types:
            actual = _default_id(type_name)
            if actual != desktop_id:
                raise DefaultAppsError(
                    f"Default for {type_name} was not written "
                    f"(got {actual or 'none'})"
                )
    except Exception:
        _restore_files(snapshot)
        raise

    return list_roles()


def _emit(payload):
    sys.stdout.write(json.dumps(payload, separators=(",", ":")) + "\n")
    sys.stdout.flush()


def main(argv=None):
    arguments = list(sys.argv[1:] if argv is None else argv)
    try:
        if arguments == ["list"]:
            roles = list_roles()
        elif len(arguments) == 3 and arguments[0] == "set":
            roles = set_default(arguments[1], arguments[2])
        else:
            raise DefaultAppsError("usage: default_apps.py list | set ROLE DESKTOP_ID")
    except DefaultAppsError as exc:
        _emit({"ok": False, "error": str(exc)})
        return 1
    except Exception as exc:  # GIO can surface errors from platform backends.
        _emit({"ok": False, "error": str(exc) or type(exc).__name__})
        return 1
    _emit({"ok": True, "roles": roles})
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
