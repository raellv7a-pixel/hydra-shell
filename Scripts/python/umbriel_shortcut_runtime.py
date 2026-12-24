#!/usr/bin/env python3
"""Shortcut Studio candidate builder and Umbriel activation helpers."""
import copy
import datetime
import json
import math
import os
from pathlib import Path
import re
import subprocess
import tempfile
import tomllib

from umbriel_actions import ACTION_RE
from umbriel_keybinds import (
    IPC, chord, compact_blockers, validate_release, validate_submap,
)

ROW_FIELDS = {
    "id", "label", "category", "chord", "type", "action", "enabled", "source",
    "custom", "favorite", "repeat", "release", "submap", "allow_when_locked",
    "allow_when_inhibited", "cooldown_ms", "compact", "issue", "conversion", "review",
}
BOOL_FIELDS = (
    "enabled", "custom", "favorite", "repeat", "allow_when_locked",
    "allow_when_inhibited", "compact",
)
SAFE_LOCKED_HYDRA = {"volume", "brightness", "media", "lockScreen"}
SAFE_LOCKED_UMBRIEL = {"lock", "lock-screen", "screen-lock"}
GENERATED_INCLUDE = Path("hydra") / "shortcut-studio.toml"


def _is_str(value):
    return isinstance(value, str)


def _has_control(value):
    return any(ord(char) < 32 or ord(char) == 127 for char in value)


def _validate_action(row):
    kind, action = row.get("type"), row.get("action")
    if kind == "hydra":
        parts = action.split(" ") if _is_str(action) else []
        if len(parts) != 2 or parts[0] not in IPC or parts[1] not in IPC[parts[0]]:
            raise ValueError("IPC Hydra desconhecido: " + str(action))
    elif kind == "command":
        if (not _is_str(action) or not action.strip()
                or "\n" in action or "\r" in action or _has_control(action)):
            raise ValueError("Comando vazio ou com caracteres de controle")
    elif kind == "umbriel":
        if not _is_str(action) or _has_control(action) or not ACTION_RE.fullmatch(action):
            raise ValueError("Ação Umbriel inválida: " + str(action))
    else:
        raise ValueError("Tipo de ação inválido: " + str(kind))


def _safe_when_locked(row):
    kind, action = row["type"], row["action"]
    if kind == "hydra":
        return action.split(" ")[0] in SAFE_LOCKED_HYDRA
    if kind == "umbriel":
        return action.split(" ")[0] in SAFE_LOCKED_UMBRIEL
    return False


def _mod_key(value):
    return "Alt" if isinstance(value, str) and value.strip().lower() == "alt" else "Super"


def _effective_chord(normalized, mod_key):
    parts = normalized.split("+")
    key, mods = parts[-1], set()
    for part in parts[:-1]:
        if part == "Mod":
            mods.add("Alt" if mod_key == "Alt" else "Super")
        else:
            mods.add(part)
    return "+".join([mod for mod in ("Super", "Ctrl", "Alt", "Shift") if mod in mods] + [key])


def _mod_from_toml(data):
    for section, names in (("input", ("mod", "mod_key", "mod-key")),
                           ("general", ("mod", "mod_key"))):
        table = data.get(section)
        if isinstance(table, dict):
            for name in names:
                if name in table:
                    return _mod_key(table[name])
    return None


def validate_rows(rows, mod_key="Super"):
    """Validate the full row set before generating any keybinds candidate."""
    if not isinstance(rows, list):
        raise ValueError("Lista de atalhos inválida")
    mod_key = _mod_key(mod_key)
    seen_ids = set()
    used = {}
    for raw in rows:
        if not isinstance(raw, dict):
            raise ValueError("Atalho inválido")
        unknown = set(raw) - ROW_FIELDS
        if unknown:
            raise ValueError("Campo de atalho inválido: " + ", ".join(sorted(unknown)))
        row = raw
        rid = row.get("id")
        if not _is_str(rid) or not rid.strip():
            raise ValueError("ID de atalho inválido")
        if rid in seen_ids:
            raise ValueError("ID de atalho duplicado: " + rid)
        seen_ids.add(rid)
        if _has_control(rid):
            raise ValueError("ID de atalho inválido")
        for field in ("label", "category", "source"):
            if field in row and (not _is_str(row[field]) or _has_control(row[field])):
                raise ValueError("Campo de atalho inválido: " + field)
        for field in ("issue", "conversion"):
            if field in row and row[field] is not None:
                if not _is_str(row[field]) or _has_control(row[field]):
                    raise ValueError("Campo de atalho inválido: " + field)
        for field in BOOL_FIELDS:
            if field in row and type(row[field]) is not bool:
                raise ValueError("Opção inválida: " + field)
        if "review" in row and type(row["review"]) is not bool:
            raise ValueError("Opção inválida: review")
        enabled = row.get("enabled", True)
        if row.get("review", False) and enabled:
            raise ValueError("Atalho marcado para revisão não pode ser ativado: " + rid)
        chord_value = row.get("chord", "")
        if not _is_str(chord_value):
            raise ValueError("Atalho inválido: " + rid)
        if chord_value == "":
            if enabled:
                raise ValueError("Atalho vazio só é permitido desativado: " + rid)
            normalized = ""
        else:
            normalized = chord(chord_value)
        _validate_action(row)
        submap = validate_submap(row.get("submap", ""))
        release = row.get("release", "")
        if not _is_str(release):
            raise ValueError("Ação de soltura inválida: " + repr(release))
        if release:
            if _has_control(release):
                raise ValueError("Ação de soltura inválida: " + repr(release))
            if not normalized:
                raise ValueError("Ação de soltura exige um atalho: " + rid)
            validate_release(release, normalized)
            if (row.get("allow_when_locked", False)
                    and release.split(" ")[0] not in SAFE_LOCKED_UMBRIEL):
                raise ValueError("Ação de soltura insegura durante bloqueio: " + rid)
        cooldown = row.get("cooldown_ms", 0)
        if type(cooldown) is not int or not 0 <= cooldown <= 3600000:
            raise ValueError("cooldown_ms fora do intervalo")
        if row.get("compact", False):
            blockers = compact_blockers(row)
            if blockers:
                raise ValueError("Forma compacta não pode representar: " + ", ".join(blockers))
        if row.get("allow_when_locked", False) and not _safe_when_locked(row):
            raise ValueError("Ação insegura permitida durante bloqueio: " + rid)
        if enabled and normalized:
            scoped = (submap, _effective_chord(normalized, mod_key))
            if scoped in used:
                raise ValueError(
                    "Conflito em " + (f"submap[{submap}],{normalized}" if submap else normalized)
                    + ": " + used[scoped] + " / " + row.get("label", "sem descrição"))
            used[scoped] = row.get("label", "sem descrição")


def _generate_keybinds(rows):
    lines = ["[keybinds]"]
    for row in rows:
        if not row.get("enabled", True):
            continue
        kind = row["type"]
        if kind == "umbriel":
            action = row["action"]
        elif kind == "hydra":
            action = "spawn qs -c hydra-shell ipc call " + row["action"]
        else:
            action = "spawn " + row["action"]
        key = chord(row["chord"])
        submap = validate_submap(row.get("submap", ""))
        if submap:
            key = f"submap[{submap}],{key}"
        encoded_key = json.dumps(key, ensure_ascii=False)
        if row.get("compact", False):
            lines.append(encoded_key + " = " + json.dumps(action, ensure_ascii=False))
            continue
        values = ["action = " + json.dumps(action, ensure_ascii=False)]
        release = row.get("release", "") or ""
        if release:
            values.append("release = " + json.dumps(release, ensure_ascii=False))
        values.append("repeat = " + str(bool(row.get("repeat", False))).lower())
        for field in ("allow_when_locked", "allow_when_inhibited"):
            if row.get(field, False):
                values.append(field + " = true")
        if row.get("cooldown_ms", 0):
            values.append("cooldown_ms = " + str(row["cooldown_ms"]))
        if submap:
            values.append("submap = " + json.dumps(submap, ensure_ascii=False))
        lines.append(encoded_key + " = { " + ", ".join(values) + " }")
    return "\n".join(lines) + "\n"


_BARE_KEY = re.compile(r"^[A-Za-z0-9_-]+$")


def _toml_key(key):
    if not _is_str(key):
        raise ValueError("Chave TOML inválida")
    return key if _BARE_KEY.fullmatch(key) else json.dumps(key, ensure_ascii=False)


def _toml_scalar(value):
    if isinstance(value, bool):
        return "true" if value else "false"
    if isinstance(value, int):
        return str(value)
    if isinstance(value, float):
        if math.isnan(value):
            return "nan"
        if math.isinf(value):
            return "inf" if value > 0 else "-inf"
        return repr(value)
    if isinstance(value, str):
        return json.dumps(value, ensure_ascii=False)
    if isinstance(value, (datetime.datetime, datetime.date, datetime.time)):
        return value.isoformat()
    raise ValueError("Tipo TOML não suportado: " + type(value).__name__)


def _toml_value(value):
    if isinstance(value, dict):
        if not value:
            return "{}"
        return "{ " + ", ".join(
            _toml_key(key) + " = " + _toml_value(item) for key, item in value.items()
        ) + " }"
    if isinstance(value, list):
        return "[" + ", ".join(_toml_value(item) for item in value) + "]"
    return _toml_scalar(value)


def dumps_toml(data):
    """Serialize parsed TOML data without dropping values, tables or arrays."""
    if not isinstance(data, dict):
        raise ValueError("Documento TOML deve ser uma tabela")
    lines = []
    sections = []
    for key, value in data.items():
        if isinstance(value, dict):
            sections.append((key, value))
        else:
            lines.append(_toml_key(key) + " = " + _toml_value(value))
    if lines and sections:
        lines.append("")
    for index, (key, table) in enumerate(sections):
        if index:
            lines.append("")
        lines.append("[" + _toml_key(key) + "]")
        for sub_key, value in table.items():
            lines.append(_toml_key(sub_key) + " = " + _toml_value(value))
    return "\n".join(lines) + ("\n" if lines else "")


def _safe_write(dest_root, target, text):
    target = Path(target)
    try:
        rel = target.relative_to(dest_root)
    except ValueError as error:
        raise ValueError("Caminho de saída fora da árvore candidata") from error
    if not rel.parts or any(part in ("", ".", "..") for part in rel.parts):
        raise ValueError("Caminho de saída inválido")
    if dest_root.is_symlink():
        raise ValueError("Recusando gravar por link simbólico: " + str(dest_root))
    if dest_root.exists() and not dest_root.is_dir():
        raise ValueError("Destino candidato não é um diretório: " + str(dest_root))
    dest_root.mkdir(parents=True, exist_ok=True)
    current = dest_root
    for part in rel.parts[:-1]:
        current = current / part
        if current.is_symlink():
            raise ValueError("Recusando gravar por link simbólico: " + str(current))
        if current.exists() and not current.is_dir():
            raise ValueError("Caminho de saída inválido: " + str(current))
        if not current.exists():
            current.mkdir()
    if target.is_symlink():
        raise ValueError("Recusando substituir link simbólico: " + str(target))
    if target.exists() and not target.is_file():
        raise ValueError("Caminho de saída inválido: " + str(target))
    fd, temp_name = tempfile.mkstemp(dir=target.parent, prefix=".shortcut-", suffix=".tmp")
    temp = Path(temp_name)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as stream:
            stream.write(text)
            stream.flush()
            os.fsync(stream.fileno())
        os.replace(temp, target)
    finally:
        temp.unlink(missing_ok=True)


def build(master, sources, rows, dest):
    """Build a private candidate config tree under dest and return its master path."""
    if not isinstance(sources, dict):
        raise ValueError("Fontes de configuração inválidas")
    raw_sources = {}
    for source_path, text in sources.items():
        source_path = Path(source_path)
        if not _is_str(text):
            raise ValueError("Conteúdo de configuração inválido: " + str(source_path))
        resolved = source_path.resolve()
        if resolved in raw_sources and raw_sources[resolved] != text:
            raise ValueError("Fontes ambíguas: " + str(resolved))
        raw_sources[resolved] = text
    master_path = Path(master).resolve()
    if master_path not in raw_sources:
        if master_path.is_file():
            raw_sources[master_path] = master_path.read_text(encoding="utf-8")
        elif raw_sources:
            raise ValueError("config.toml mestre ausente: " + str(master_path))
        else:
            # New user without a config.toml: build from a synthetic empty base
            # held only in memory; never create or touch the original path.
            raw_sources[master_path] = ""
    base = master_path.parent
    parsed = {}
    include_cache = {}
    binds_cache = {}
    configured_mod = [None]

    def load(path):
        if path in parsed:
            return parsed[path]
        try:
            data = tomllib.loads(raw_sources[path])
        except tomllib.TOMLDecodeError as error:
            raise ValueError("TOML inválido em " + str(path) + ": " + str(error)) from error
        parsed[path] = data
        if configured_mod[0] is None:
            configured_mod[0] = _mod_from_toml(data)
        return data

    def resolved_includes(path):
        if path in include_cache:
            return include_cache[path]
        data = load(path)
        if "include" not in data:
            include_cache[path] = []
            return []
        include = data["include"]
        if not isinstance(include, dict):
            raise ValueError("Tabela [include] inválida em " + str(path))
        required = include.get("files", [])
        if not isinstance(required, list) or any(not _is_str(item) for item in required):
            raise ValueError("[include].files inválido em " + str(path))
        optional_table = include.get("optional", {})
        if not isinstance(optional_table, dict):
            raise ValueError("[include.optional] inválido em " + str(path))
        optional = optional_table.get("files", [])
        if not isinstance(optional, list) or any(not _is_str(item) for item in optional):
            raise ValueError("[include.optional].files inválido em " + str(path))
        result = []
        seen = set()
        for is_required, entries in ((True, required), (False, optional)):
            for entry in entries:
                if not entry or "\x00" in entry:
                    raise ValueError("Caminho de include inválido: " + repr(entry))
                expanded = Path(os.path.expandvars(os.path.expanduser(entry)))
                target = expanded if expanded.is_absolute() else path.parent / expanded
                target = target.resolve()
                if target in seen:
                    raise ValueError("Include duplicado ou ambíguo: " + entry)
                seen.add(target)
                present = target in raw_sources
                if not present and is_required:
                    raise ValueError("Arquivo include obrigatório ausente: " + str(target))
                result.append((entry, target, is_required, present))
        include_cache[path] = result
        return result

    def has_binds(path, stack=()):
        if path in binds_cache:
            return binds_cache[path]
        if path in stack:
            raise ValueError("Ciclo de includes: " + str(path))
        data = load(path)
        found = "keybinds" in data
        next_stack = stack + (path,)
        for _entry, target, _required, present in resolved_includes(path):
            if present and has_binds(target, next_stack):
                found = True
        binds_cache[path] = found
        return found

    def map_candidate(path):
        if path == master_path:
            return dest_root / master_path.name
        try:
            rel = path.relative_to(base)
        except ValueError as error:
            raise ValueError("Include com atalhos fora do diretório de configuração: " + str(path)) from error
        if not rel.parts or any(part in ("", ".", "..") for part in rel.parts):
            raise ValueError("Caminho de include inválido: " + str(path))
        return dest_root / rel

    dest_root = Path(dest)
    if dest_root.is_symlink():
        raise ValueError("Recusando destino candidato que é link simbólico: " + str(dest_root))
    dest_root = dest_root.resolve()
    generated = dest_root / GENERATED_INCLUDE
    master_candidate = dest_root / master_path.name
    pending = {}
    emitted = {}

    def emit(path, is_master):
        if path in emitted:
            return emitted[path]
        candidate = map_candidate(path)
        if candidate == generated:
            raise ValueError("Colisão com o arquivo gerado de atalhos: " + str(candidate))
        emitted[path] = candidate
        data = load(path)
        updated = copy.deepcopy(data)
        updated.pop("keybinds", None)
        includes = resolved_includes(path)
        if includes:
            include_new = updated.get("include")
            if not isinstance(include_new, dict):
                raise ValueError("[include] inválido em " + str(path))
            original_include = data.get("include")
            required_new = []
            optional_new = []
            for entry, target, is_required, present in includes:
                if not present:
                    new_entry = str(target)
                elif has_binds(target):
                    child = emit(target, False)
                    new_entry = str(child)
                else:
                    new_entry = str(target)
                (required_new if is_required else optional_new).append(new_entry)
            if "files" in original_include:
                include_new["files"] = required_new
            elif required_new:
                include_new["files"] = required_new
            optional_original = original_include.get("optional")
            if isinstance(optional_original, dict) and "files" in optional_original:
                optional_new_table = include_new.get("optional")
                if not isinstance(optional_new_table, dict):
                    raise ValueError("[include.optional] inválido em " + str(path))
                optional_new_table["files"] = optional_new
        if is_master:
            include_new = updated.setdefault("include", {})
            if not isinstance(include_new, dict):
                raise ValueError("[include] inválido no arquivo mestre")
            files = include_new.setdefault("files", [])
            if not isinstance(files, list):
                raise ValueError("[include].files inválido no arquivo mestre")
            generated_name = str(generated)
            if generated_name not in files:
                files.append(generated_name)
        text = dumps_toml(updated)
        try:
            if tomllib.loads(text) != updated:
                raise ValueError("Perda de dados ao serializar " + str(path))
        except tomllib.TOMLDecodeError as error:
            raise ValueError("Falha ao gerar TOML preservado: " + str(error)) from error
        pending[candidate] = text
        return candidate

    emit(master_path, True)
    validate_rows(rows, mod_key=configured_mod[0] or "Super")
    generated_text = _generate_keybinds(rows)
    try:
        generated_data = tomllib.loads(generated_text)
    except tomllib.TOMLDecodeError as error:
        raise ValueError("Falha ao gerar atalhos: " + str(error)) from error
    if not isinstance(generated_data.get("keybinds"), dict):
        raise ValueError("Falha ao gerar tabela de atalhos")
    pending[generated] = generated_text
    source_paths = list(raw_sources)
    for source in source_paths:
        if dest_root == source or dest_root == source.parent:
            raise ValueError("Destino candidato colide com diretório de fonte: " + str(dest_root))
    source_stats = {}
    for source in source_paths:
        if source.exists():
            try:
                info = source.stat()
                source_stats[(info.st_dev, info.st_ino)] = source
            except OSError:
                pass
    for target in pending:
        for source in source_paths:
            if target == source:
                raise ValueError("Candidato colide com caminho de fonte: " + str(source))
        if target.exists() or target.is_symlink():
            try:
                info = target.stat()
            except OSError:
                info = None
            if info is not None:
                collision = source_stats.get((info.st_dev, info.st_ino))
                if collision is not None:
                    raise ValueError("Candidato colide com alias de fonte: " + str(target))
    for target, text in pending.items():
        _safe_write(dest_root, target, text)
    return master_candidate


def activate(path):
    """Validate candidate master and install it with Umbriel config-replace."""
    raw = Path(path)
    if raw.is_symlink():
        raise ValueError("Arquivo candidato inválido: " + str(raw))
    candidate = raw.resolve()
    if not candidate.is_file():
        raise ValueError("Arquivo candidato inválido: " + str(candidate))
    result = subprocess.run(
        ["umbriel", "config", "validate", "-c", str(candidate)],
        capture_output=True, text=True,
    )
    if result.returncode:
        raise ValueError((result.stderr or result.stdout).strip() or "umbriel config validate falhou")
    result = subprocess.run(
        ["umbriel", "config-replace", str(candidate)],
        capture_output=True, text=True,
    )
    if result.returncode:
        raise ValueError((result.stderr or result.stdout).strip() or "umbriel config-replace falhou")


def live_rows():
    """Read the compositor's live keybind table."""
    result = subprocess.run(
        ["umbriel", "config", "get", "keybinds"],
        capture_output=True, text=True,
    )
    if result.returncode:
        raise ValueError((result.stderr or result.stdout).strip() or "umbriel config get keybinds falhou")
    text = (result.stdout or "").strip()
    if not text:
        raise ValueError("Resposta vazia de umbriel config get keybinds")
    try:
        data = json.loads(text)
    except json.JSONDecodeError:
        try:
            data = tomllib.loads(text)
        except tomllib.TOMLDecodeError as error:
            raise ValueError("Resposta inválida de umbriel config get keybinds") from error
    if not isinstance(data, dict):
        raise ValueError("Resposta inválida de umbriel config get keybinds")
    if "keybinds" in data:
        inner = data["keybinds"]
        if isinstance(inner, dict):
            return inner
    return data
