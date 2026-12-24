#!/usr/bin/env python3
"""Read-only real system inventory maps for the private Hydra vault.

Only the Python standard library is used. All probes are read-only and
offline-safe: no network calls, no package-manager writes, no shell, and no
shell/Git history or secret files are read. Generated Markdown lives in the
vault `docs/` directory inside one managed marker section per map; text outside
the markers is preserved.
"""
from __future__ import annotations

import hashlib
import os
import re
import shutil
import stat
import tempfile
from pathlib import Path

MAPS = (
    ("system", "System", "OS, kernel, CPU, memory, GPU and displays"),
    ("packages", "Packages", "Package manager, installed versions and counts"),
    ("services", "Services", "Systemd units, timers and desktop processes"),
    ("desktop", "Desktop", "Hydra/Umbriel session, portals, configs and ownership"),
    ("ownership", "Ownership", "Config, state, source and vault ownership/modes"),
    ("logs", "Logs", "Log locations, diagnosis and recovery"),
    ("sources", "Sources", "Installed/development revisions, digests and active state"),
)
MAP_KEYS = tuple(key for key, _, _ in MAPS)
MAP_INFO = {key: (title, description) for key, title, description in MAPS}

EXCLUDED_DIRS = {
    ".git", ".prowl", ".beads", ".ssh", ".gnupg", ".aws", "node_modules",
    "__pycache__", ".direnv", "prowl-source",
}
SENSITIVE_NAMES = re.compile(
    r"(^|/)(\.env($|\.)|id_rsa($|\.)|id_ed25519($|\.)|known_hosts$|"
    r"authorized_keys$|.*\.(pem|key|p12|pfx|db|sqlite|sqlite3)$|"
    r"(secrets?|credentials?|passwords?)($|\.)|"
    r"\.?(?:ba|z|k|fi)?sh_history$|fish_history$|\.python_history$|"
    r"\.lesshst$|\.viminfo$|.*_history$)",
    re.IGNORECASE,
)
ENV_WHITELIST = (
    "XDG_CURRENT_DESKTOP", "XDG_SESSION_DESKTOP", "XDG_SESSION_TYPE",
    "WAYLAND_DISPLAY", "DISPLAY", "HYPRLAND_INSTANCE_SIGNATURE",
    "NIRI_SOCKET", "QS_CONFIG_NAME", "HYDRA_LANG",
)
SECRET_ENV_HINT = re.compile(r"(SECRET|TOKEN|PASSWORD|CREDENTIAL|KEY|AUTH)", re.I)


class InventoryError(RuntimeError):
    pass


def _env(env=None):
    return dict(os.environ if env is None else env)


def _home(env):
    return Path(env.get("HOME") or Path.home())


def _xdg_data(env):
    return Path(env.get("XDG_DATA_HOME") or _home(env) / ".local/share")


def _xdg_config(env):
    return Path(env.get("XDG_CONFIG_HOME") or _home(env) / ".config")


def _xdg_state(env):
    return Path(env.get("XDG_STATE_HOME") or _home(env) / ".local/state")


def _xdg_cache(env):
    return Path(env.get("XDG_CACHE_HOME") or _home(env) / ".cache")


def _sysroot(env, root=None):
    chosen = root if root is not None else env.get("HYDRA_INVENTORY_SYSROOT") or "/"
    return Path(chosen)


def _root_path(root: Path, absolute: str) -> Path:
    return root / absolute.lstrip("/")


def _is_real_root(root: Path) -> bool:
    try:
        return root.resolve() == Path("/")
    except OSError:
        return False


def _within_root(root: Path, path: Path) -> bool:
    try:
        resolved_root = root.resolve()
        resolved = path.resolve(strict=True)
    except OSError:
        return False
    return resolved == resolved_root or resolved_root in resolved.parents


def _read(path: Path, limit: int = 131072) -> str:
    try:
        if path.is_symlink() or not path.is_file():
            return ""
        with open(path, "r", encoding="utf-8", errors="replace", newline="") as handle:
            return handle.read(limit)
    except OSError:
        return ""


def _read_bytes(path: Path, limit: int = 1024 * 1024) -> bytes:
    try:
        if path.is_symlink() or not path.is_file():
            return b""
        with open(path, "rb") as handle:
            return handle.read(limit)
    except OSError:
        return b""


def _safe_name(name: str) -> bool:
    return not SENSITIVE_NAMES.search(name)


def _skip_relative(relative: Path) -> bool:
    return any(part in EXCLUDED_DIRS for part in relative.parts) or not _safe_name(relative.name)


def _file_digest(path: Path, limit: int = 8 * 1024 * 1024):
    try:
        if path.is_symlink() or not path.is_file():
            return None
        digest = hashlib.sha256()
        remaining = limit
        with open(path, "rb") as handle:
            while remaining > 0:
                chunk = handle.read(min(65536, remaining))
                if not chunk:
                    break
                digest.update(chunk)
                remaining -= len(chunk)
        return digest.hexdigest()
    except OSError:
        return None


def _owner_name(uid: int, gid: int):
    user = str(uid)
    group = str(gid)
    try:
        import pwd
        user = pwd.getpwuid(uid).pw_name
    except (ImportError, KeyError, OSError):
        pass
    try:
        import grp
        group = grp.getgrgid(gid).gr_name
    except (ImportError, KeyError, OSError):
        pass
    return user, group


def _describe_path(path: Path, env=None, include_digest=False):
    try:
        info = path.lstat()
    except OSError:
        return {"path": str(path), "kind": "missing"}
    kind = "symlink" if stat.S_ISLNK(info.st_mode) else (
        "directory" if stat.S_ISDIR(info.st_mode) else "file" if stat.S_ISREG(info.st_mode) else "other")
    owner, group = _owner_name(info.st_uid, info.st_gid)
    result = {
        "path": str(path),
        "kind": kind,
        "mode": oct(stat.S_IMODE(info.st_mode)),
        "uid": info.st_uid,
        "gid": info.st_gid,
        "owner": owner,
        "group": group,
        "size": info.st_size,
    }
    current_uid = os.getuid() if hasattr(os, "getuid") else None
    if current_uid is not None:
        result["owned_by_current_user"] = info.st_uid == current_uid
    if kind == "symlink":
        try:
            result["target"] = os.readlink(path)
            result["resolved"] = str(path.resolve(strict=False))
        except OSError:
            pass
    if include_digest and kind == "file" and _safe_name(path.name):
        digest = _file_digest(path)
        if digest:
            result["sha256"] = digest
    return result


def _rows(lines, items, empty="none"):
    if not items:
        lines.append(f"- {empty}")
        return
    lines.extend(items)


def _format_kib(value):
    return f"{value / (1024 * 1024):.2f} GiB"


def _parse_os_release(text):
    values = {}
    for line in text.splitlines():
        if not line or line.lstrip().startswith("#") or "=" not in line:
            continue
        key, _, value = line.partition("=")
        value = value.strip()
        if len(value) >= 2 and value[0] == value[-1] and value[0] in ("'", '"'):
            value = value[1:-1]
        values[key.strip()] = value
    return values


def collect_system(root: Path, env):
    real = _is_real_root(root)
    os_text = _read(_root_path(root, "/etc/os-release")) or _read(_root_path(root, "/usr/lib/os-release"))
    os_release = _parse_os_release(os_text)
    kernel_release = _read(_root_path(root, "/proc/sys/kernel/osrelease")).strip()
    kernel_version = _read(_root_path(root, "/proc/version")).strip()
    if not kernel_release and real:
        try:
            kernel_release = os.uname().release
            kernel_version = kernel_version or os.uname().version
        except OSError:
            pass

    cpuinfo = _read(_root_path(root, "/proc/cpuinfo"))
    cpu_name = cpu_vendor = cpu_cache = ""
    logical = physical = 0
    mhz = None
    for line in cpuinfo.splitlines():
        key, separator, value = line.partition(":")
        if not separator:
            continue
        key, value = key.strip().lower(), value.strip()
        if key in ("model name", "hardware", "processor") and not cpu_name:
            if key != "processor" or not value.isdigit():
                cpu_name = value
        elif key == "vendor_id" and not cpu_vendor:
            cpu_vendor = value
        elif key == "cpu cores":
            try:
                physical = max(physical, int(value))
            except ValueError:
                pass
        elif key == "cache size" and not cpu_cache:
            cpu_cache = value
        elif key == "cpu mhz" and mhz is None:
            try:
                mhz = float(value)
            except ValueError:
                pass
        if key == "processor":
            logical += 1
    if not logical and real:
        logical = os.cpu_count() or 0
    cpu_online = _read(_root_path(root, "/sys/devices/system/cpu/online")).strip()

    memory = {}
    for line in _read(_root_path(root, "/proc/meminfo")).splitlines():
        key, separator, value = line.partition(":")
        if not separator:
            continue
        parts = value.strip().split()
        if parts and parts[0].isdigit():
            memory[key.strip()] = int(parts[0])
    uptime = None
    uptime_text = _read(_root_path(root, "/proc/uptime")).split()
    if uptime_text:
        try:
            uptime = float(uptime_text[0])
        except ValueError:
            pass

    gpus = _collect_gpus(root)
    displays = _collect_displays(root)
    return {
        "os_release": os_release,
        "kernel_release": kernel_release or "unknown",
        "kernel_version": kernel_version or "unknown",
        "cpu": {
            "name": cpu_name or "unknown", "vendor": cpu_vendor or None,
            "logical": logical, "physical": physical or None,
            "online": cpu_online or None, "cache": cpu_cache or None,
            "mhz": mhz,
        },
        "memory_kib": memory,
        "uptime_seconds": uptime,
        "gpus": gpus,
        "displays": displays,
    }


def _pci_ids_name(root: Path, vendor: str, device: str):
    wanted_vendor = vendor.removeprefix("0x").lower()
    wanted_device = device.removeprefix("0x").lower()
    if not wanted_vendor or not wanted_device:
        return None
    for path in (
        _root_path(root, "/usr/share/hwdata/pci.ids"),
        _root_path(root, "/usr/share/misc/pci.ids"),
        _root_path(root, "/usr/share/pci.ids"),
    ):
        if not path.is_file():
            continue
        in_vendor = False
        try:
            with open(path, "r", encoding="utf-8", errors="replace") as handle:
                for line in handle:
                    if line.startswith("#") or not line.strip():
                        continue
                    if not line.startswith("\t"):
                        if in_vendor:
                            break
                        in_vendor = line[:4].lower() == wanted_vendor
                    elif in_vendor and not line.startswith("\t\t") and line[1:5].lower() == wanted_device:
                        return line[5:].strip()
        except OSError:
            continue
    return None


def _collect_gpus(root: Path):
    drm = _root_path(root, "/sys/class/drm")
    cards = []
    try:
        candidates = sorted(drm.iterdir(), key=lambda item: item.name) if drm.is_dir() else []
    except OSError:
        candidates = []
    for entry in candidates:
        if not re.fullmatch(r"card\d+", entry.name):
            continue
        device = entry / "device"
        base = device if device.is_dir() and _within_root(root, device) else entry
        vendor = _read(base / "vendor").strip()
        product_id = _read(base / "device").strip()
        name = (_read(base / "product_name").strip()
                or _read(base / "marketing_name").strip()
                or _pci_ids_name(root, vendor, product_id) or "")
        driver = ""
        try:
            link = device / "driver"
            if link.is_symlink():
                driver = link.resolve(strict=True).name
        except OSError:
            pass
        if not driver:
            uevent = _read(base / "uevent")
            for line in uevent.splitlines():
                if line.startswith("DRIVER="):
                    driver = line.partition("=")[2].strip()
                    break
        vram_total = _read(base / "mem_info_vram_total").strip()
        vram_used = _read(base / "mem_info_vram_used").strip()
        cards.append({
            "name": name or (f"{vendor}:{product_id}" if vendor or product_id else entry.name),
            "vendor": vendor or None, "device": product_id or None,
            "driver": driver or None,
            "vram_total_bytes": int(vram_total) if vram_total.isdigit() else None,
            "vram_used_bytes": int(vram_used) if vram_used.isdigit() else None,
            "sysfs": str(entry),
        })
    if cards:
        return cards
    bus = _root_path(root, "/sys/bus/pci/devices")
    try:
        entries = sorted(bus.iterdir(), key=lambda item: item.name) if bus.is_dir() else []
    except OSError:
        entries = []
    for entry in entries:
        class_code = _read(entry / "class").strip().lower()
        if not class_code.startswith("0x03"):
            continue
        vendor = _read(entry / "vendor").strip()
        product_id = _read(entry / "device").strip()
        name = _read(entry / "product_name").strip() or _pci_ids_name(root, vendor, product_id)
        cards.append({
            "name": name or f"{vendor}:{product_id}".strip(":") or entry.name,
            "vendor": vendor or None, "device": product_id or None,
            "driver": None, "vram_total_bytes": None,
            "vram_used_bytes": None, "sysfs": str(entry),
        })
    return cards


def _collect_displays(root: Path):
    drm = _root_path(root, "/sys/class/drm")
    displays = []
    try:
        entries = sorted(drm.iterdir(), key=lambda item: item.name) if drm.is_dir() else []
    except OSError:
        entries = []
    for entry in entries:
        if not re.fullmatch(r"card\d+-.+", entry.name):
            continue
        status = _read(entry / "status").strip() or "unknown"
        enabled = _read(entry / "enabled").strip() or None
        modes = _read(entry / "modes").splitlines()
        edid = entry / "edid"
        displays.append({
            "name": entry.name.split("-", 1)[1],
            "connector": entry.name,
            "status": status,
            "enabled": enabled,
            "preferred_mode": modes[0].strip() if modes else None,
            "edid": edid.is_file() and not edid.is_symlink(),
        })
    return displays


def collect_packages(root: Path):
    packages = []
    manager = None

    pacman = _root_path(root, "/var/lib/pacman/local")
    if pacman.is_dir():
        manager = "pacman"
        try:
            entries = sorted(pacman.iterdir(), key=lambda item: item.name)
        except OSError:
            entries = []
        for entry in entries:
            if not entry.is_dir() or not _safe_name(entry.name):
                continue
            name = version = ""
            desc = _read(entry / "desc")
            if desc:
                lines = [line.strip() for line in desc.splitlines()]
                for index, line in enumerate(lines):
                    if line == "%NAME%" and index + 1 < len(lines):
                        name = lines[index + 1]
                    elif line == "%VERSION%" and index + 1 < len(lines):
                        version = lines[index + 1]
            if not name or not version:
                parts = entry.name.rsplit("-", 2)
                if len(parts) == 3:
                    name, version = parts[0], f"{parts[1]}-{parts[2]}"
            if name and version:
                packages.append((name, version))
            if len(packages) >= 5000:
                break
    if not packages:
        status = _read(_root_path(root, "/var/lib/dpkg/status"), limit=4 * 1024 * 1024)
        if status:
            manager = "dpkg"
            name = version = ""
            for line in status.splitlines():
                if not line.strip():
                    if name and version:
                        packages.append((name, version))
                    name = version = ""
                elif line.startswith("Package:"):
                    name = line.partition(":")[2].strip()
                elif line.startswith("Version:"):
                    version = line.partition(":")[2].strip()
            if name and version:
                packages.append((name, version))
    if not packages:
        apk = _read(_root_path(root, "/lib/apk/db/installed"), limit=4 * 1024 * 1024)
        if apk:
            manager = "apk"
            name = version = ""
            for line in apk.splitlines():
                if not line.startswith(("P:", "V:")):
                    continue
                if line.startswith("P:"):
                    name = line[2:].strip()
                else:
                    version = line[2:].strip()
                    if name and version:
                        packages.append((name, version))
                    name = version = ""
    packages = sorted(set(packages), key=lambda row: (row[0].lower(), row[1]))
    return {"manager": manager or "unknown", "packages": packages}


def collect_services(root: Path, env, proc_root=None):
    config = _xdg_config(env)
    unit_dirs = [
        ("user", config / "systemd/user", False),
        ("user", _root_path(root, "/etc/systemd/user"), False),
        ("user", _root_path(root, "/usr/lib/systemd/user"), False),
        ("system", _root_path(root, "/etc/systemd/system"), False),
        ("system", _root_path(root, "/usr/lib/systemd/system"), False),
    ]
    suffixes = (".service", ".socket", ".timer", ".target", ".path", ".mount", ".automount", ".slice")
    units = {}
    for scope, directory, _ in unit_dirs:
        try:
            entries = sorted(directory.iterdir(), key=lambda item: item.name) if directory.is_dir() else []
        except OSError:
            entries = []
        for entry in entries:
            if entry.name.endswith(".wants") or entry.name.endswith(".requires"):
                continue
            if not entry.name.endswith(suffixes):
                continue
            key = (scope, entry.name)
            row = units.setdefault(key, {"scope": scope, "name": entry.name, "paths": [], "enabled_by": []})
            row["paths"].append(str(entry))
        for wants in entries:
            if not (wants.name.endswith(".wants") or wants.name.endswith(".requires")):
                continue
            try:
                linked = sorted(item.name for item in wants.iterdir())
            except OSError:
                continue
            for name in linked:
                key = (scope, name)
                row = units.setdefault(key, {"scope": scope, "name": name, "paths": [], "enabled_by": []})
                row["enabled_by"].append(wants.name)
    proc = proc_root if proc_root is not None else _root_path(root, "/proc")
    process_names = {}
    try:
        entries = proc.iterdir() if proc.is_dir() else []
    except OSError:
        entries = []
    for entry in entries:
        if not entry.name.isdecimal():
            continue
        comm = _read(entry / "comm").strip()
        if comm:
            process_names[comm] = process_names.get(comm, 0) + 1
    interesting = re.compile(r"(hydra|umbriel|quickshell|^qs$|hyprland|^niri$|xdg-desktop-portal)", re.I)
    processes = [{"name": name, "count": count}
                 for name, count in sorted(process_names.items())
                 if interesting.search(name)]
    return {
        "units": [units[key] for key in sorted(units)],
        "processes": processes,
        "timer_files": {
            name: (config / "systemd/user" / name).is_file()
            for name in ("hydra-intelligence.service", "hydra-intelligence.timer")
        },
    }


def _session_environment(env):
    result = {}
    for key, value in sorted(env.items()):
        if key in ENV_WHITELIST or (key.startswith("UMBRIEL_") and not SECRET_ENV_HINT.search(key)):
            if value and "\n" not in value and "\r" not in value and len(value) <= 300:
                result[key] = value
    return result


def _portal_binaries(root: Path, env):
    names = set()
    for directory in (
        _root_path(root, "/usr/libexec"),
        _root_path(root, "/usr/lib/xdg-desktop-portal"),
        _root_path(root, "/usr/lib/hyprland"),
        _root_path(root, "/usr/lib/niri"),
    ):
        try:
            entries = directory.iterdir() if directory.is_dir() else []
        except OSError:
            entries = []
        for entry in entries:
            if entry.name.startswith("xdg-desktop-portal"):
                names.add(entry.name)
    path_env = env.get("PATH", "")
    for binary in ("xdg-desktop-portal", "xdg-desktop-portal-umbriel", "xdg-desktop-portal-gtk",
                   "xdg-desktop-portal-hyprland", "xdg-desktop-portal-gnome"):
        found = shutil.which(binary, path=path_env) if path_env else None
        if found:
            names.add(binary)
    return sorted(names)


def _portal_configs(root: Path, env):
    config = _xdg_config(env)
    paths = []
    for directory in (config / "xdg-desktop-portal", config / "xdg-desktop-portal-umbriel",
                      _root_path(root, "/etc/xdg-desktop-portal"),
                      _root_path(root, "/usr/share/xdg-desktop-portal")):
        try:
            entries = sorted(directory.iterdir(), key=lambda item: item.name) if directory.is_dir() else []
        except OSError:
            entries = []
        for entry in entries:
            if not _safe_name(entry.name):
                continue
            if entry.name.endswith((".conf", ".toml")) or directory.name == "portals":
                paths.append(entry)
    return paths


def _relevant_config_paths(root: Path, env):
    home = _home(env)
    config = _xdg_config(env)
    state = _xdg_state(env)
    return [
        config / "quickshell/hydra-shell",
        config / "hydra",
        config / "umbriel",
        config / "hypr",
        config / "niri",
        config / "xdg-desktop-portal",
        config / "xdg-desktop-portal-umbriel",
        config / "systemd/user",
        state / "hydra",
        state / "hydra-shell-lab",
        state / "xdg-desktop-portal-umbriel",
        home / ".local/bin/hydra-intelligence",
        _root_path(root, "/etc/xdg"),
        _root_path(root, "/etc/xdg-desktop-portal"),
        _root_path(root, "/usr/share/xdg-desktop-portal"),
    ]


def _log_locations(root: Path, env):
    state = _xdg_state(env)
    cache = _xdg_cache(env)
    config = _xdg_config(env)
    journal = _root_path(root, "/var/log/journal")
    roots = [
        state / "hydra",
        state / "hydra-shell-lab",
        state / "quickshell",
        state / "xdg-desktop-portal-umbriel",
        cache / "quickshell",
    ]
    entries = []
    if journal.exists():
        entries.append(_describe_path(journal, env))
    else:
        entries.append({"path": str(journal), "kind": "missing"})
    for base in roots:
        if not base.exists():
            entries.append({"path": str(base), "kind": "missing"})
            continue
        if base.is_symlink() or not base.is_dir():
            entries.append(_describe_path(base, env))
            continue
        stack = [(base, 0)]
        seen = 0
        while stack and seen < 80:
            directory, depth = stack.pop()
            try:
                children = sorted(directory.iterdir(), key=lambda item: item.name)
            except OSError:
                continue
            for child in children:
                if seen >= 80:
                    break
                try:
                    relative = child.relative_to(base)
                except ValueError:
                    continue
                if _skip_relative(relative):
                    continue
                info = _describe_path(child, env)
                if info.get("kind") == "missing":
                    continue
                entries.append(info)
                seen += 1
                if info["kind"] == "directory" and depth < 2:
                    stack.append((child, depth + 1))
    backups = []
    hypr = config / "hypr"
    try:
        if hypr.is_dir():
            backups = [str(path) for path in sorted(hypr.glob("hydra-shell-backup-*"))[:20]
                       if not path.is_symlink()]
    except OSError:
        backups = []
    return {"entries": entries, "backups": backups, "journal_dir": str(_root_path(root, "/var/log/journal"))}


def collect_desktop(root: Path, env):
    paths = _relevant_config_paths(root, env)
    configs = [_describe_path(path, env, include_digest=path.is_file()) for path in paths]
    # Include immediate safe config files (for example umbriel/config.toml)
    # without walking the large read-only /etc/xdg trees.
    seen = {str(row["path"]) for row in configs}
    for path in paths[:11]:
        if path.is_symlink() or not path.is_dir():
            continue
        try:
            children = sorted(path.iterdir(), key=lambda item: item.name)[:40]
        except OSError:
            continue
        for child in children:
            if not _safe_name(child.name) or child.name in EXCLUDED_DIRS:
                continue
            key = str(child)
            if key in seen:
                continue
            seen.add(key)
            configs.append(_describe_path(child, env, include_digest=child.is_file()))
    portals = [_describe_path(path, env, include_digest=True) for path in _portal_configs(root, env)]
    session_env = _session_environment(env)
    active_shell = configs[0]
    return {
        "session_env": session_env,
        "configs": configs,
        "portals": portals,
        "portal_binaries": _portal_binaries(root, env),
        "active_shell": active_shell,
    }


def _ownership_tree(path: Path, limit=40):
    rows = []
    if not path.exists():
        return [_describe_path(path)]
    rows.append(_describe_path(path))
    if path.is_dir() and not path.is_symlink():
        try:
            children = sorted(path.iterdir(), key=lambda item: item.name)
        except OSError:
            children = []
        for child in children[:limit]:
            if not _safe_name(child.name) or child.name in EXCLUDED_DIRS:
                continue
            rows.append(_describe_path(child, include_digest=False))
    return rows


def collect_ownership(root: Path, env, repo_root: Path, vault: Path):
    paths = _relevant_config_paths(root, env) + [_xdg_state(env) / "hydra",
                                                 repo_root]
    rows = []
    seen = set()
    for path in paths:
        key = str(path)
        if key in seen:
            continue
        seen.add(key)
        rows.extend(_ownership_tree(path))
    rows.append(_describe_path(vault))
    return rows


def _default_repo_root(env):
    return Path(env.get("HYDRA_INTELLIGENCE_REPO") or Path(__file__).resolve().parents[2])


def _safe_source_files(repo: Path, limit: int = 12000):
    files = []
    if not repo.is_dir():
        return files
    for current, directories, names in os.walk(repo, followlinks=False):
        base = Path(current)
        directories[:] = sorted(
            name for name in directories
            if name not in EXCLUDED_DIRS and not (base / name).is_symlink()
            and _safe_name(name)
        )
        for name in sorted(names):
            path = base / name
            if path.is_symlink() or not path.is_file():
                continue
            relative = path.relative_to(repo)
            if _skip_relative(relative):
                continue
            files.append(relative.as_posix())
            if len(files) >= limit:
                return sorted(files)
    return sorted(files)


def _manifest_digest(root: Path, files=None, limit: int = 12000):
    base = Path(root)
    selected = list(files) if files is not None else _safe_source_files(base, limit)
    digest = hashlib.sha256()
    total_bytes = 0
    for relative in sorted(selected):
        if _skip_relative(Path(relative)):
            continue
        path = base / relative
        if path.is_symlink() or not path.is_file():
            continue
        try:
            size = path.stat().st_size
            total_bytes += size
            digest.update(relative.encode("utf-8", "surrogateescape"))
            digest.update(b"\0")
            with open(path, "rb") as handle:
                while True:
                    chunk = handle.read(65536)
                    if not chunk:
                        break
                    digest.update(chunk)
            digest.update(b"\0")
        except OSError:
            continue
    return {
        "sha256": digest.hexdigest(),
        "files": len(selected),
        "bytes": total_bytes,
        "manifest": "safe public/private source tree (no .git/.prowl/.beads/secrets/history)",
    }


def _git_revision(repo: Path):
    gitdir = repo / ".git"
    if gitdir.is_file():
        text = _read(gitdir).strip()
        if text.startswith("gitdir:"):
            candidate = Path(text.partition(":")[2].strip())
            gitdir = candidate if candidate.is_absolute() else (repo / candidate)
    if not gitdir.is_dir():
        return {"revision": None, "branch": None}
    head = _read(gitdir / "HEAD").strip()
    if not head:
        return {"revision": None, "branch": None}
    if head.startswith("ref:"):
        ref = head.partition(":")[2].strip()
        rev = _read(gitdir / ref).strip()
        if not rev:
            for line in _read(gitdir / "packed-refs").splitlines():
                parts = line.strip().split()
                if len(parts) == 2 and parts[1] == ref:
                    rev = parts[0]
                    break
        branch = ref.removeprefix("refs/heads/")
        return {"revision": rev or None, "branch": branch or None}
    return {"revision": head, "branch": None}


def _installed_cli(env):
    path = _home(env) / ".local/bin/hydra-intelligence"
    info = _describe_path(path, include_digest=True)
    if info.get("kind") != "file":
        info["target"] = None
        return info
    text = _read(path)
    match = re.search(r"([^\s\"']*hydra_intelligence\.py)", text)
    if match:
        target = match.group(1)
        info["target"] = str(Path(target).resolve(strict=False)) if target.startswith("/") else target
    else:
        info["target"] = None
    return info


def collect_sources(repo_root: Path, env, vault: Path, source_files=None):
    repo = Path(repo_root)
    config = _xdg_config(env)
    git = _git_revision(repo)
    manifest = _manifest_digest(repo, source_files)
    installed = _installed_cli(env)
    active_path = config / "quickshell/hydra-shell"
    active = _describe_path(active_path, env)
    active_target = active.get("resolved") or (str(active_path.resolve(strict=False)) if active_path.exists() else None)
    repo_resolved = str(repo.resolve(strict=False))
    if active.get("kind") == "missing":
        active_relation = "missing (development checkout only)"
    elif active_target == repo_resolved:
        active_relation = "development checkout is the active shell"
    else:
        active_relation = "active shell differs from development checkout"
    active_is_dir = bool(active_target) and Path(active_target).is_dir()
    if active_is_dir and active_target == repo_resolved:
        active_manifest = {"reused": True, **manifest}
    elif active_is_dir:
        active_manifest = _manifest_digest(Path(active_target))
    else:
        active_manifest = None
    cli_target = installed.get("target")
    cli_relation = "not installed"
    if cli_target:
        if cli_target == str((repo / "Scripts/python/hydra_intelligence.py").resolve(strict=False)) or cli_target == str(repo / "Scripts/python/hydra_intelligence.py"):
            cli_relation = "installed CLI points to this checkout"
        else:
            cli_relation = "installed CLI points to another checkout"
    key_files = []
    for relative in (
        "Scripts/python/hydra_intelligence.py",
        "Scripts/python/hydra_inventory.py",
        ".agents/skills/hydra-intelligence/SKILL.md",
        "Scripts/bash/hydra-intelligence.sh",
        "shell.qml",
    ):
        path = repo / relative
        if path.is_file() and not path.is_symlink():
            key_files.append({"path": relative, "sha256": _file_digest(path), "size": path.stat().st_size})
    for path in sorted((repo / "Scripts/python").glob("hydra_*.py")) if (repo / "Scripts/python").is_dir() else []:
        relative = path.relative_to(repo).as_posix()
        if any(row["path"] == relative for row in key_files) or path.is_symlink():
            continue
        if path.is_file() and _safe_name(path.name):
            key_files.append({"path": relative, "sha256": _file_digest(path), "size": path.stat().st_size})
    skill = vault / "skills/hydra-intelligence/SKILL.md"
    vault_skill = {"path": str(skill), "sha256": _file_digest(skill)}
    return {
        "repo": str(repo),
        "repo_resolved": repo_resolved,
        "revision": git["revision"],
        "branch": git["branch"],
        "manifest": manifest,
        "installed_cli": installed,
        "cli_relation": cli_relation,
        "active": active,
        "active_target": active_target,
        "active_relation": active_relation,
        "active_manifest": active_manifest,
        "key_files": key_files,
        "vault_skill": vault_skill,
    }


def _render_system(snap):
    lines = ["## OS"]
    osr = snap["os_release"]
    lines.append(f"- OS: {osr.get('PRETTY_NAME') or osr.get('NAME') or 'unknown'}")
    if osr.get("ID"):
        variant = f" ({osr['ID']}{' ' + osr.get('VERSION_ID') if osr.get('VERSION_ID') else ''})"
        lines.append(f"- Distribution ID:{variant}")
    if osr.get("VERSION_CODENAME"):
        lines.append(f"- Codename: {osr['VERSION_CODENAME']}")
    lines.append(f"- Kernel release: {snap['kernel_release']}")
    lines.append(f"- Kernel version: {snap['kernel_version']}")
    lines += ["", "## CPU"]
    cpu = snap["cpu"]
    lines.append(f"- Model: {cpu['name']}")
    if cpu.get("vendor"):
        lines.append(f"- Vendor: {cpu['vendor']}")
    lines.append(f"- Logical processors: {cpu['logical']}")
    if cpu.get("physical"):
        lines.append(f"- Physical cores: {cpu['physical']}")
    if cpu.get("online"):
        lines.append(f"- Online CPUs: {cpu['online']}")
    if cpu.get("cache"):
        lines.append(f"- Cache: {cpu['cache']}")
    lines += ["", "## Memory"]
    memory = snap["memory_kib"]
    if memory:
        for key, label in (("MemTotal", "Total"), ("SwapTotal", "Swap total")):
            if key in memory:
                lines.append(f"- {label}: {_format_kib(memory[key])}")
    else:
        lines.append("- Memory information unavailable")
    lines += ["", "## GPU"]
    if snap["gpus"]:
        for gpu in snap["gpus"]:
            parts = [gpu["name"]]
            if gpu.get("driver"):
                parts.append(f"driver={gpu['driver']}")
            if gpu.get("vendor"):
                parts.append(f"vendor={gpu['vendor']}")
            if gpu.get("device"):
                parts.append(f"device={gpu['device']}")
            if gpu.get("vram_total_bytes"):
                parts.append(f"vram={gpu['vram_total_bytes'] / (1024 ** 3):.2f} GiB")
            lines.append(f"- {' · '.join(parts)}")
    else:
        lines.append("- No drm/PCI GPU detected")
    lines += ["", "## Displays"]
    if snap["displays"]:
        for display in snap["displays"]:
            fields = [display["name"], display["status"]]
            if display.get("enabled"):
                fields.append(f"enabled={display['enabled']}")
            if display.get("preferred_mode"):
                fields.append(f"mode={display['preferred_mode']}")
            if display.get("edid"):
                fields.append("edid=yes")
            lines.append(f"- {' · '.join(fields)}")
    else:
        lines.append("- No DRM display connectors detected")
    return lines


def _render_packages(data):
    packages = data["packages"]
    lines = [f"- Package manager: {data['manager']}", f"- Installed packages: {len(packages)}", "", "## Packages"]
    if packages:
        lines.extend(f"- `{name}` `{version}`" for name, version in packages)
    else:
        lines.append("- No package database detected in sysroot")
    return lines


def _render_services(data):
    lines = ["## Systemd units"]
    if data["units"]:
        for unit in data["units"]:
            details = [f"{unit['scope']} {unit['name']}"]
            if unit["enabled_by"]:
                details.append("enabled by " + ", ".join(unit["enabled_by"]))
            if unit["paths"]:
                details.append("path " + unit["paths"][0])
            lines.append(f"- {' · '.join(details)}")
    else:
        lines.append("- No systemd units found")
    lines += ["", "## Hydra Intelligence timer"]
    for name, present in data["timer_files"].items():
        lines.append(f"- {name}: {'present' if present else 'missing'}")
    lines += ["", "## Desktop processes (comm only; no command lines)"]
    if data["processes"]:
        lines.extend(f"- {row['name']}: {row['count']}" for row in data["processes"])
    else:
        lines.append("- No Hydra/Umbriel/Quickshell/portal process detected")
    return lines


def _render_desktop(data):
    lines = ["## Session environment (allowlisted, no secrets)"]
    if data["session_env"]:
        lines.extend(f"- `{key}` = `{value}`" for key, value in data["session_env"].items())
    else:
        lines.append("- No desktop session variables detected")
    lines += ["", "## Hydra/Umbriel and desktop config paths"]
    for row in data["configs"]:
        if row.get("kind") == "missing":
            lines.append(f"- `{row['path']}` — missing")
            continue
        suffix = f" -> `{row['target']}`" if row.get("target") else ""
        digest = f" sha256={row['sha256'][:16]}" if row.get("sha256") else ""
        lines.append(f"- `{row['path']}` — {row['kind']} mode={row['mode']} owner={row['owner']}:{row['group']}{suffix}{digest}")
    lines += ["", "## Portals"]
    if data["portal_binaries"]:
        lines.append("- Portal binaries: " + ", ".join(f"`{name}`" for name in data["portal_binaries"]))
    else:
        lines.append("- No portal binaries detected")
    if data["portals"]:
        for row in data["portals"]:
            if row.get("kind") == "missing":
                continue
            digest = f" sha256={row['sha256'][:16]}" if row.get("sha256") else ""
            lines.append(f"- `{row['path']}` — {row['kind']} mode={row['mode']} owner={row['owner']}{digest}")
    else:
        lines.append("- No portal configuration files detected")
    lines += [
        "",
        "## Diagnosis and recovery",
        "- Session/config ownership is shown per path; see `docs/logs.md` for log locations, backups and recovery steps.",
        "- Read-only checks: `hydra-intelligence doctor --json`, `hydra-intelligence index --quiet`.",
        "- Rollback preserves vault memory: `bash Scripts/bash/hydra-intelligence.sh rollback`.",
    ]
    return lines


def _render_ownership(rows):
    lines = ["## Ownership map"]
    if not rows:
        lines.append("- No paths inspected")
    for row in rows:
        if row.get("kind") == "missing":
            lines.append(f"- `{row['path']}` — missing")
            continue
        suffix = f" -> `{row['target']}`" if row.get("target") else ""
        owner = f"{row['owner']}:{row['group']} ({row['uid']}:{row['gid']})"
        lines.append(f"- `{row['path']}` — {row['kind']} mode={row['mode']} owner={owner}{suffix}")
    return lines


def _render_logs(data):
    lines = ["## Log locations (metadata only, contents never indexed)"]
    if data["entries"]:
        for row in data["entries"][:200]:
            if row.get("kind") == "missing":
                lines.append(f"- `{row['path']}` — missing")
            else:
                lines.append(f"- `{row['path']}` — {row['kind']} mode={row['mode']} owner={row['owner']}")
    else:
        lines.append("- No log locations found")
    lines += ["", "## Backups"]
    if data["backups"]:
        lines.extend(f"- `{path}`" for path in data["backups"])
    else:
        lines.append("- No Hydra desktop backup paths under the config directory")
    lines += ["", "## Diagnosis and recovery"]
    lines += [
        "- Gather state first: `hydra-intelligence status --json` and `hydra-intelligence doctor --json`.",
        "- Regenerate maps and permissions: `hydra-intelligence index --quiet`.",
        "- Vault must stay private (0700 directories, 0600 files) and symlinks are refused.",
        "- Rollback that preserves all vault memory: `bash Scripts/bash/hydra-intelligence.sh rollback`.",
        "- From the installed checkout run `bash Scripts/bash/install.sh --doctor` before repairing.",
        "- For broken compositor configuration, launch `~/.local/bin/start-hydra --safe` from a TTY.",
        "- `bash Scripts/bash/install.sh --rollback` restores the previous checkout, not system packages.",
        "- Shell/Git history and secret files are intentionally excluded from every generated map.",
        f"- Journal directory inspected read-only by metadata: `{data['journal_dir']}`.",
    ]
    return lines


def _render_sources(data):
    manifest = data["manifest"]
    lines = [
        "## Development checkout",
        f"- Path: `{data['repo']}`",
        f"- Revision: `{data['revision'] or 'unknown'}`",
        f"- Branch: `{data['branch'] or 'unknown'}`",
        f"- Manifest digest: `{manifest['sha256']}` ({manifest['files']} files, {manifest['bytes']} bytes)",
        f"- Manifest scope: {manifest['manifest']}",
        "",
        "## Installed sources and review digest",
    ]
    installed = data["installed_cli"]
    if installed.get("kind") == "file":
        lines.append(f"- Installed CLI: `{installed['path']}` mode={installed['mode']} digest=`{installed.get('sha256')}`")
        lines.append(f"- Installed CLI target: `{installed.get('target') or 'unknown'}`")
    else:
        lines.append("- Installed CLI: missing")
    lines.append(f"- Active vs development: {data['active_relation']}")
    lines.append(f"- CLI relation: {data['cli_relation']}")
    active = data["active"]
    if active.get("kind") != "missing":
        lines.append(f"- Active shell path: `{active['path']}` ({active['kind']}; resolved `{data['active_target']}`)")
    else:
        lines.append(f"- Active shell path: `{active['path']}` (missing)")
    if data.get("active_manifest"):
        active_digest = data["active_manifest"]["sha256"]
        lines.append(f"- Active shell digest: `{active_digest}` ({data['active_manifest']['files']} files)")
    lines += ["", "## Key source digests"]
    if data["key_files"]:
        for row in data["key_files"]:
            lines.append(f"- `{row['path']}` — sha256=`{row['sha256'] or 'unreadable'}` size={row['size']}")
    else:
        lines.append("- No key source files found")
    skill = data["vault_skill"]
    lines.append(f"- Vault skill `{skill['path']}` — sha256=`{skill['sha256'] or 'missing'}`")
    return lines


def _ensure_private_dir(path: Path):
    if path.is_symlink():
        raise InventoryError(f"Refusing symlink directory: {path}")
    path.mkdir(mode=0o700, parents=True, exist_ok=True)
    os.chmod(path, 0o700)


def _write_private(path: Path, content: str):
    if path.is_symlink():
        raise InventoryError(f"Refusing symlink in vault: {path}")
    _ensure_private_dir(path.parent)
    if path.is_file():
        try:
            with open(path, "r", encoding="utf-8", newline="") as handle:
                if handle.read() == content:
                    os.chmod(path, 0o600)
                    return
        except OSError:
            pass
    fd, temporary = tempfile.mkstemp(prefix=".tmp-hydra-", dir=str(path.parent))
    try:
        os.fchmod(fd, 0o600)
        with os.fdopen(fd, "w", encoding="utf-8", newline="") as handle:
            handle.write(content)
            handle.flush()
            os.fsync(handle.fileno())
        os.replace(temporary, path)
        os.chmod(path, 0o600)
    finally:
        try:
            os.unlink(temporary)
        except FileNotFoundError:
            pass


def map_markers(key: str):
    return (f"<!-- hydra-intelligence:{key}:begin -->",
            f"<!-- hydra-intelligence:{key}:end -->")


def _line_markers(text: str, begin: str, end: str):
    begins, ends = [], []
    for index, line in enumerate(text.splitlines(keepends=True)):
        clean = line.rstrip("\r\n")
        if clean == begin:
            begins.append(index)
        elif clean == end:
            ends.append(index)
    return begins, ends


def _replace_section(text: str, begin: str, end: str, body):
    lines = text.splitlines(keepends=True)
    begins, ends = _line_markers(text, begin, end)
    block = [begin + "\n", *(str(row).rstrip("\r\n") + "\n" for row in body), end + "\n"]
    if not begins and not ends:
        prefix = text
        if prefix and not prefix.endswith(("\n", "\r")):
            prefix += "\n"
        return prefix + "".join(block)
    if len(begins) != 1 or len(ends) != 1 or begins[0] > ends[0]:
        raise InventoryError(f"Malformed managed section for {begin}")
    return "".join(lines[:begins[0]] + block + lines[ends[0] + 1:])


def _update_map(path: Path, key: str, title: str, body):
    begin, end = map_markers(key)
    if path.exists() or path.is_symlink():
        if path.is_symlink():
            raise InventoryError(f"Refusing symlink map: {path}")
        if not path.is_file():
            raise InventoryError(f"Map path is not a file: {path}")
        with open(path, "r", encoding="utf-8", newline="") as handle:
            text = handle.read()
        updated = _replace_section(text, begin, end, body)
    else:
        updated = (
            f"# Hydra {title} Map\n\n"
            f"{begin}\n"
            + "".join(str(row).rstrip("\r\n") + "\n" for row in body)
            + f"{end}\n\n"
            "## Manual\n\n"
            "_Manual notes in this section and anywhere outside the managed markers are preserved._\n"
        )
    _write_private(path, updated)
    return path


def collect_inventory(vault: Path, repo_root=None, env=None, root=None, source_files=None):
    env = _env(env)
    root = _sysroot(env, root)
    repo = Path(repo_root) if repo_root is not None else _default_repo_root(env)
    vault = Path(vault)
    system = collect_system(root, env)
    packages = collect_packages(root)
    services = collect_services(root, env)
    desktop = collect_desktop(root, env)
    ownership = collect_ownership(root, env, repo, vault)
    logs = _log_locations(root, env)
    sources = collect_sources(repo, env, vault, source_files=source_files)
    return {
        "system": system,
        "packages": packages,
        "services": services,
        "desktop": desktop,
        "ownership": ownership,
        "logs": logs,
        "sources": sources,
    }


def generate_maps(vault: Path, repo_root=None, env=None, root=None, source_files=None):
    vault = Path(vault)
    docs = vault / "docs"
    _ensure_private_dir(vault)
    _ensure_private_dir(docs)
    snapshots = collect_inventory(vault, repo_root=repo_root, env=env, root=root, source_files=source_files)
    bodies = {
        "system": _render_system(snapshots["system"]),
        "packages": _render_packages(snapshots["packages"]),
        "services": _render_services(snapshots["services"]),
        "desktop": _render_desktop(snapshots["desktop"]),
        "ownership": _render_ownership(snapshots["ownership"]),
        "logs": _render_logs(snapshots["logs"]),
        "sources": _render_sources(snapshots["sources"]),
    }
    generated = {}
    for key, title, _ in MAPS:
        generated[key] = str(_update_map(docs / f"{key}.md", key, title, bodies[key]))
    return generated


def generate_system_maps(vault: Path, repo_root=None, env=None, root=None, source_files=None):
    return generate_maps(vault, repo_root=repo_root, env=env, root=root, source_files=source_files)


def map_files(vault: Path):
    docs = Path(vault) / "docs"
    return [docs / f"{key}.md" for key, _, _ in MAPS]


def maps_state(vault: Path):
    docs = Path(vault) / "docs"
    problems = []
    for key, _, _ in MAPS:
        path = docs / f"{key}.md"
        if not path.is_file() or path.is_symlink():
            problems.append(f"{key}=missing")
            continue
        try:
            with open(path, "r", encoding="utf-8", newline="") as handle:
                text = handle.read()
        except OSError:
            problems.append(f"{key}=unreadable")
            continue
        begin, end = map_markers(key)
        begins, ends = _line_markers(text, begin, end)
        if not (len(begins) == 1 and len(ends) == 1 and begins[0] < ends[0]):
            problems.append(f"{key}=malformed")
    if problems:
        return False, "system maps: " + ", ".join(problems)
    return True, f"{len(MAPS)} system maps generated ({', '.join(MAP_KEYS)})"


def map_links(vault: Path):
    base = Path(vault)
    links = []
    for key, title, description in MAPS:
        path = base / "docs" / f"{key}.md"
        if path.is_file():
            links.append(f"- `{path}` — {description}")
    return links


def liveness_check():
    # TTY and disconnected sessions can still use the vault. Report actual
    # processes rather than inferring availability from installed packages.
    running = set()
    try:
        for proc in Path("/proc").iterdir():
            if not proc.name.isdecimal():
                continue
            try:
                if proc.stat().st_uid != os.getuid():
                    continue
            except FileNotFoundError:
                continue  # Process exited between listing /proc and stat.
            name = _read(proc / "comm").strip()
            if name in {"umbriel", "quickshell", "qs", "pipewire", "wireplumber"}:
                running.add(name)
    except OSError as error:
        return {"name": "liveness", "ok": False, "detail": str(error)}
    desktop = "umbriel" in running and bool({"qs", "quickshell"} & running)
    return {
        "name": "liveness",
        "ok": desktop or not os.environ.get("WAYLAND_DISPLAY"),
        "detail": "Local (offline): " + (", ".join(sorted(running)) or "TTY"),
    }


def health_check(vault: Path):
    ok, detail = maps_state(vault)
    return {"name": "maps", "ok": ok, "detail": detail}
