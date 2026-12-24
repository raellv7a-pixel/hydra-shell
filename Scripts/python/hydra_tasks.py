#!/usr/bin/env python3
"""Durable local tasks, facts, journal and supervised agent transfers.

This module is the task/continuity half of Hydra Intelligence.  The main
``hydra_intelligence.py`` CLI owns status/wire/doctor/index and dispatches
``tasks``, ``task``, ``resume``, ``remember``, ``accept``, ``list``,
``journal``, ``ask``, ``agent`` and ``verify`` to :func:`run`.

Storage is private to the user (directories 0700, files 0600), written
atomically and protected by a lock so several agents can share one vault.
Every mutation is also appended to a hash-chained event trail and journal
entries are hash-chained as well; :func:`verify_events` detects tampering.
Only Python's standard library is used.
"""
from __future__ import annotations

import contextlib
import datetime
import fcntl
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import unicodedata
from pathlib import Path

AGENT_IDS = ("omp", "codex", "hermes", "claude", "opencode")
AGENT_NAMES = {
    "omp": "OMP",
    "codex": "Codex",
    "hermes": "Hermes",
    "claude": "Claude",
    "opencode": "OpenCode",
}
AGENT_ALIASES = {
    "omp": "omp",
    "oh-my-pi": "omp",
    "codex": "codex",
    "codex-cli": "codex",
    "hermes": "hermes",
    "hermes-agent": "hermes",
    "claude": "claude",
    "claude-code": "claude",
    "opencode": "opencode",
    "open-code": "opencode",
    "open_code": "opencode",
}
TASK_STATES = ("open", "in_progress", "done", "interrupted")
_STATE_ALIASES = {
    "open": "open", "pending": "open", "aberta": "open", "aberto": "open", "pendente": "open",
    "in_progress": "in_progress", "in-progress": "in_progress", "active": "in_progress",
    "ativa": "in_progress", "ativo": "in_progress", "andamento": "in_progress",
    "em_andamento": "in_progress",
    "done": "done", "finished": "done", "complete": "done", "completed": "done",
    "concluida": "done", "concluida": "done", "finalizada": "done", "finalizado": "done",
    "interrupted": "interrupted", "interrompida": "interrupted", "interrompido": "interrupted",
    "paused": "interrupted", "pausada": "interrupted",
}
TASK_LIST_FIELDS = ("evidence", "changes", "results", "constraints", "next_steps")
CONTINUITY_FIELDS = ("objective",) + TASK_LIST_FIELDS
ZERO_HASH = "0" * 64
MAX_CONTEXT_CHARS = 8000
MAX_SCAN_FILES = 200
MAX_PREVIEW_CHARS = 800

_SECRET_PAIR_RE = re.compile(
    r"(?i)\b([A-Za-z0-9_.-]*(?:pass(?:word|wd)?|senha|secret|segredo|token|"
    r"api[_-]?key|apikey|access[_-]?key|private[_-]?key|credential|credencial|"
    r"authorization)[A-Za-z0-9_.-]*)\b"
    r"(\s*[:=]\s*)"
    r"(\"[^\"]*\"|'[^']*'|[^\s,;]+)"
)
_SECRET_BEARER_RE = re.compile(r"(?i)\b(Bearer)\s+[A-Za-z0-9._~+/=-]+")
_SECRET_KEY_BLOCK_RE = re.compile(
    r"-----BEGIN [A-Z ]*PRIVATE KEY-----.*?-----END [A-Z ]*PRIVATE KEY-----",
    re.DOTALL,
)
_SECRET_TOKEN_RE = re.compile(
    r"(?i)\b(?:sk|ghp|gho|ghu|ghs|github_pat|xox[baprs]|AKIA|ASIA)[A-Za-z0-9_\-]{8,}\b"
)
_SECRET_JWT_RE = re.compile(r"\beyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\b")


def _redact_secrets(text: str) -> str:
    """Remove obvious secret values from text before it is indexed or shown."""
    if not text:
        return ""
    cleaned = _SECRET_KEY_BLOCK_RE.sub("[redacted private key]", text)
    cleaned = _SECRET_PAIR_RE.sub(lambda m: f"{m.group(1)}{m.group(2)}[redacted]", cleaned)
    cleaned = _SECRET_BEARER_RE.sub(lambda m: f"{m.group(1)} [redacted]", cleaned)
    cleaned = _SECRET_TOKEN_RE.sub("[redacted token]", cleaned)
    cleaned = _SECRET_JWT_RE.sub("[redacted token]", cleaned)
    return cleaned

# ---------------------------------------------------------------------------
# Small utilities: language, errors, canonical JSON, hashing, permissions
# ---------------------------------------------------------------------------

class UsageError(Exception):
    """Invalid command line."""


class StoreError(Exception):
    """Invalid or unavailable vault data."""


_MESSAGES = {
    "missing_value": ("Opção --{option} exige um valor.", "Option --{option} requires a value."),
    "unknown_option": ("Opção desconhecida: --{option}", "Unknown option: --{option}"),
    "missing_vault": ("Vault ausente ou inválido.", "Missing or invalid vault."),
    "bad_data": ("Arquivo do vault inválido: {detail}", "Invalid vault file: {detail}"),
    "not_found": ("{kind} não encontrado: {value}", "{kind} not found: {value}"),
    "ambiguous": ("{kind} ambíguo: {value}", "Ambiguous {kind}: {value}"),
    "corrupt_trail": ("Trilha de eventos corrompida: {detail}", "Corrupt event trail: {detail}"),
    "corrupt_journal": ("Diário corrompido: {detail}", "Corrupt journal: {detail}"),
    "needs_text": ("Texto obrigatório.", "Text is required."),
    "needs_title": ("Título obrigatório.", "Title is required."),
    "bad_state": ("Estado inválido: {value}", "Invalid state: {value}"),
    "unknown_agent": ("Agente desconhecido: {value} (use omp, codex, hermes, claude ou opencode).",
                      "Unknown agent: {value} (use omp, codex, hermes, claude or opencode)."),
    "agent_required": ("Escolha explicitamente o agente com --agent (omp, codex, hermes, claude ou opencode).",
                       "Explicitly choose the agent with --agent (omp, codex, hermes, claude or opencode)."),
    "agent_missing": ("Executável do agente não encontrado: {value}", "Agent executable not found: {value}"),
    "confirm_prompt": ("Confirmar transferência de dados para {name}? [s/N] ",
                       "Confirm data transfer to {name}? [y/N] "),
    "confirm_denied": ("Transferência não confirmada; nada foi enviado.", "Transfer not confirmed; nothing was sent."),
    "no_matches": ("Nenhuma correspondência local encontrada.", "No local matches found."),
    "unexpected": ("Argumento inesperado: {value}", "Unexpected argument: {value}"),
    "agent_select_header": ("Escolha o agente:", "Choose the agent:"),
    "agent_select_prompt": ("Número ou id do agente: ", "Agent number or id: "),
    "agent_select_invalid": ("Escolha inválida.", "Invalid choice."),
    "no_tasks": ("Nenhuma tarefa.", "No tasks."),
    "preview_agent": ("Prévia do contexto de transferência:", "Transfer context preview:"),
    "preview_chat": ("Prévia do chat:", "Chat preview:"),
    "preview_agent_label": ("Agente", "Agent"),
    "preview_model_label": ("Modelo", "Model"),
    "preview_task_label": ("Tarefa", "Task"),
    "preview_context_label": ("Contexto", "Context"),
    "confirm_chat_prompt": ("Confirmar chat com {name}? [s/N] ", "Confirm chat with {name}? [y/N] "),
    "chat_denied": ("Chat não confirmado; nada foi enviado.", "Chat not confirmed; nothing was sent."),
    "ask_header": ("Consulta local (somente leitura): {query}", "Local query (read-only): {query}"),
    "sources_label": ("Fontes", "Sources"),
}


def _lang() -> str:
    value = os.environ.get("HYDRA_LANG") or os.environ.get("LC_ALL") or os.environ.get("LC_MESSAGES") or os.environ.get("LANG") or ""
    return "pt" if value.lower().startswith("pt") else "en"


def _t(key: str, **values) -> str:
    pt, en = _MESSAGES[key]
    template = pt if _lang() == "pt" else en
    return template.format(**values)


def _err(message: str) -> None:
    print(f"hydra-intelligence: {message}", file=sys.stderr)


def _now() -> str:
    return datetime.datetime.now(datetime.timezone.utc).replace(microsecond=0).isoformat().replace("+00:00", "Z")


def _canonical(value) -> str:
    return json.dumps(value, ensure_ascii=False, sort_keys=True, separators=(",", ":"))


def _digest(value) -> str:
    return hashlib.sha256(_canonical(value).encode("utf-8")).hexdigest()


def _fold(value: str) -> str:
    decomposed = unicodedata.normalize("NFKD", value or "")
    return "".join(ch for ch in decomposed if not unicodedata.combining(ch)).lower()


def _emit(value) -> None:
    print(json.dumps(value, ensure_ascii=False, sort_keys=False), flush=True)


def _no_follow() -> int:
    return getattr(os, "O_NOFOLLOW", 0)


def _ensure_dir(path: Path) -> None:
    if path.is_symlink():
        raise StoreError(_t("missing_vault"))
    path.mkdir(parents=True, exist_ok=True, mode=0o700)
    if not path.is_dir() or path.is_symlink():
        raise StoreError(_t("missing_vault"))
    os.chmod(path, 0o700)


def _check_private_file(path: Path) -> None:
    if path.is_symlink():
        raise StoreError(_t("bad_data", detail=str(path)))


def _read_json(path: Path, default):
    if not path.exists() and not path.is_symlink():
        return default()
    _check_private_file(path)
    if not path.is_file():
        raise StoreError(_t("bad_data", detail=str(path)))
    try:
        with path.open("r", encoding="utf-8") as handle:
            data = json.load(handle)
    except (OSError, UnicodeError, json.JSONDecodeError) as error:
        raise StoreError(_t("bad_data", detail=f"{path.name}: {error}")) from error
    if not isinstance(data, dict):
        raise StoreError(_t("bad_data", detail=path.name))
    return data


def _write_json(path: Path, data) -> None:
    _check_private_file(path)
    if path.parent.is_symlink():
        raise StoreError(_t("bad_data", detail=str(path.parent)))
    fd, tmp_name = tempfile.mkstemp(dir=str(path.parent), prefix=f".{path.name}.", suffix=".tmp")
    try:
        os.fchmod(fd, 0o600)
        with os.fdopen(fd, "w", encoding="utf-8") as handle:
            json.dump(data, handle, ensure_ascii=False, sort_keys=True)
            handle.write("\n")
            handle.flush()
            os.fsync(handle.fileno())
        os.replace(tmp_name, path)
        os.chmod(path, 0o600)
    except BaseException:
        with contextlib.suppress(OSError):
            os.unlink(tmp_name)
        raise


def _read_jsonl(path: Path) -> list[dict]:
    if not path.exists() and not path.is_symlink():
        return []
    _check_private_file(path)
    if not path.is_file():
        raise StoreError(_t("bad_data", detail=str(path)))
    entries = []
    try:
        with path.open("r", encoding="utf-8") as handle:
            for line in handle:
                line = line.strip()
                if not line:
                    continue
                item = json.loads(line)
                if not isinstance(item, dict):
                    raise ValueError("line is not an object")
                entries.append(item)
    except (OSError, UnicodeError, json.JSONDecodeError, ValueError) as error:
        raise StoreError(_t("corrupt_trail", detail=f"{path.name}: {error}")) from error
    return entries


def _append_jsonl(path: Path, item: dict) -> None:
    _check_private_file(path)
    if path.parent.is_symlink():
        raise StoreError(_t("bad_data", detail=str(path.parent)))
    payload = (_canonical(item) + "\n").encode("utf-8")
    flags = os.O_WRONLY | os.O_CREAT | os.O_APPEND | _no_follow()
    fd = os.open(str(path), flags, 0o600)
    try:
        os.fchmod(fd, 0o600)
        os.write(fd, payload)
        os.fsync(fd)
    finally:
        os.close(fd)


@contextlib.contextmanager
def _locked(vault: Path):
    _ensure_dir(vault)
    lock_path = vault / ".lock"
    _check_private_file(lock_path)
    fd = os.open(str(lock_path), os.O_CREAT | os.O_RDWR | _no_follow(), 0o600)
    try:
        os.fchmod(fd, 0o600)
        fcntl.flock(fd, fcntl.LOCK_EX)
        yield
    finally:
        with contextlib.suppress(OSError):
            fcntl.flock(fd, fcntl.LOCK_UN)
        os.close(fd)


# ---------------------------------------------------------------------------
# Event trail (hash chained, private) and journal (hash chained, private)
# ---------------------------------------------------------------------------

def _events_path(vault: Path) -> Path:
    return vault / "events.jsonl"


def _journal_path(vault: Path) -> Path:
    return vault / "journal.json"


def _load_events(vault: Path, *, verify: bool = True) -> tuple[list[dict], list[str]]:
    events = _read_jsonl(_events_path(vault))
    errors: list[str] = []
    previous = ZERO_HASH
    expected_seq = 1
    for event in events:
        stored_hash = event.get("hash")
        body = {key: value for key, value in event.items() if key != "hash"}
        if verify:
            if event.get("seq") != expected_seq:
                errors.append(f"event {expected_seq}: unexpected seq {event.get('seq')}")
            if event.get("prev") != previous:
                errors.append(f"event {expected_seq}: broken prev link")
            if stored_hash != _digest(body):
                errors.append(f"event {expected_seq}: hash mismatch")
        previous = stored_hash if isinstance(stored_hash, str) else ""
        expected_seq += 1
    return events, errors


def _append_event(vault: Path, kind: str, data: dict | None = None) -> dict:
    path = _events_path(vault)
    events, errors = _load_events(vault, verify=True)
    if errors:
        raise StoreError(_t("corrupt_trail", detail=errors[0]))
    previous = events[-1]["hash"] if events else ZERO_HASH
    event = {
        "seq": len(events) + 1,
        "ts": _now(),
        "kind": kind,
        "data": data or {},
        "prev": previous,
    }
    event["hash"] = _digest(event)
    _append_jsonl(path, event)
    return event


def verify_events(vault: Path) -> dict:
    """Verify the private event trail without modifying it."""
    vault = Path(vault)
    if not vault.is_dir():
        return {"ok": True, "events": 0, "head": ZERO_HASH, "errors": []}
    try:
        events, errors = _load_events(vault, verify=True)
    except StoreError as error:
        return {"ok": False, "events": 0, "head": ZERO_HASH, "errors": [str(error)]}
    return {
        "ok": not errors,
        "events": len(events),
        "head": events[-1]["hash"] if events else ZERO_HASH,
        "errors": errors,
    }


def _journal_entry_body(entry: dict) -> dict:
    return {key: value for key, value in entry.items() if key != "hash"}


def _load_journal(vault: Path, *, verify: bool = True) -> tuple[dict, list[str]]:
    data = _read_json(_journal_path(vault), lambda: {"version": 1, "counter": 0, "entries": []})
    entries = data.get("entries")
    if not isinstance(entries, list) or not isinstance(data.get("counter"), int):
        raise StoreError(_t("corrupt_journal", detail="shape"))
    errors: list[str] = []
    previous = ZERO_HASH
    for index, entry in enumerate(entries, start=1):
        if not isinstance(entry, dict):
            raise StoreError(_t("corrupt_journal", detail=f"entry {index}"))
        if verify:
            if entry.get("seq") != index:
                errors.append(f"journal {index}: unexpected seq {entry.get('seq')}")
            if entry.get("prev") != previous:
                errors.append(f"journal {index}: broken prev link")
            body = _journal_entry_body(entry)
            if entry.get("hash") != _digest(body):
                errors.append(f"journal {index}: hash mismatch")
        previous = entry.get("hash") if isinstance(entry.get("hash"), str) else ""
    return data, errors


def _append_journal_entry(vault: Path, text: str, *, task: str | None = None, agent: str | None = None) -> dict:
    data, errors = _load_journal(vault, verify=True)
    if errors:
        raise StoreError(_t("corrupt_journal", detail=errors[0]))
    entries = data["entries"]
    previous = entries[-1]["hash"] if entries else ZERO_HASH
    counter = int(data["counter"]) + 1
    entry = {
        "id": f"J-{counter:04d}",
        "seq": counter,
        "ts": _now(),
        "text": text,
        "task": task or None,
        "agent": agent or None,
        "prev": previous,
    }
    entry["hash"] = _digest(entry)
    entries.append(entry)
    data["counter"] = counter
    _write_json(_journal_path(vault), data)
    _append_event(vault, "journal.add", {"id": entry["id"], "task": entry["task"]})
    return entry


# ---------------------------------------------------------------------------
# Option parsing
# ---------------------------------------------------------------------------

_BOOL_OPTIONS = {
    "json", "yes", "confirm", "help", "all", "accepted", "pending", "invalidated",
    "verify", "events", "active", "quiet", "force", "save-chat", "transcript",
}
_OPTION_FIELDS = {
    "title": "title", "titulo": "title",
    "objective": "objective", "objetivo": "objective",
    "evidence": "evidence", "evidencia": "evidence", "evidencias": "evidence",
    "change": "changes", "changes": "changes", "alteracao": "changes", "alteracoes": "changes",
    "result": "results", "results": "results", "resultado": "results", "resultados": "results",
    "constraint": "constraints", "constraints": "constraints",
    "restricao": "constraints", "restricoes": "constraints",
    "next": "next_steps", "next-step": "next_steps", "next-steps": "next_steps",
    "next_step": "next_steps", "next_steps": "next_steps",
    "proximo-passo": "next_steps", "proximos-passos": "next_steps",
    "proximo_passo": "next_steps", "proximos_passos": "next_steps",
    "state": "state", "status": "state", "estado": "state",
    "key": "key", "chave": "key",
    "source": "source", "fonte": "source",
    "agent": "agent", "agente": "agent",
    "model": "model", "modelo": "model",
    "reason": "reason", "motivo": "reason",
    "task": "task", "tarefa": "task",
    "limit": "limit", "limite": "limit",
    "bin": "bin", "binary": "bin", "executavel": "bin",
    "text": "text", "texto": "text",
    "supersede": "supersedes", "supersedes": "supersedes", "replace": "supersedes",
    "substitui": "supersedes",
    "by": "by",
}
_LIST_FIELDS = {"evidence", "changes", "results", "constraints", "next_steps"}
_TRUTHY = {"1", "true", "yes", "y", "sim", "s", "on"}
_FALSY = {"0", "false", "no", "n", "nao", "off"}


def _norm_option(name: str) -> str:
    return _fold(name).strip().replace("_", "-")


def _parse(tokens: list[str]) -> tuple[dict, list[str]]:
    opts: dict = {}
    positionals: list[str] = []
    index = 0
    while index < len(tokens):
        token = tokens[index]
        if token == "--":
            positionals.extend(tokens[index + 1:])
            break
        if token.startswith("--") and len(token) > 2:
            raw = token[2:]
            name, equals, value = raw.partition("=")
            normalized = _norm_option(name)
            if normalized in _BOOL_OPTIONS:
                key = normalized
                if equals:
                    lowered = _fold(value)
                    if lowered in _TRUTHY:
                        opts[key] = True
                    elif lowered in _FALSY:
                        opts[key] = False
                    else:
                        raise UsageError(_t("unknown_option", option=name))
                else:
                    opts[key] = True
            elif normalized in _OPTION_FIELDS:
                key = _OPTION_FIELDS[normalized]
                if not equals:
                    if index + 1 >= len(tokens):
                        raise UsageError(_t("missing_value", option=name))
                    next_token = tokens[index + 1]
                    if next_token.startswith("--") and _norm_option(next_token[2:].partition("=")[0]) in (_OPTION_FIELDS | _BOOL_OPTIONS):
                        raise UsageError(_t("missing_value", option=name))
                    index += 1
                    value = next_token
                if key in _LIST_FIELDS:
                    opts.setdefault(key, []).append(value)
                elif key == "text" and "text" in opts:
                    opts["text"] = opts["text"] + " " + value
                else:
                    opts[key] = value
            else:
                raise UsageError(_t("unknown_option", option=name))
            index += 1
            continue
        if token in ("-y",):
            opts["yes"] = True
            index += 1
            continue
        if token in ("-h",):
            opts["help"] = True
            index += 1
            continue
        if token == "-m" and index + 1 < len(tokens):
            opts["model"] = tokens[index + 1]
            index += 2
            continue
        positionals.append(token)
        index += 1
    return opts, positionals


def _apply_key_value(opts: dict, token: str) -> bool:
    if "=" not in token:
        return False
    raw_key, value = token.split("=", 1)
    normalized = _norm_option(raw_key)
    if normalized not in _OPTION_FIELDS:
        return False
    field = _OPTION_FIELDS[normalized]
    if field in _LIST_FIELDS:
        opts.setdefault(field, []).append(value)
    else:
        opts[field] = value
    return True


def _normalize_state(value: str) -> str:
    folded = _fold(value).strip().replace(" ", "_")
    state = _STATE_ALIASES.get(folded)
    if not state:
        raise UsageError(_t("bad_state", value=value))
    return state


# ---------------------------------------------------------------------------
# Tasks
# ---------------------------------------------------------------------------

def _tasks_path(vault: Path) -> Path:
    return vault / "tasks.json"


def _default_tasks() -> dict:
    return {"version": 1, "counter": 0, "tasks": {}}


def _load_tasks(vault: Path) -> dict:
    data = _read_json(_tasks_path(vault), _default_tasks)
    if not isinstance(data.get("tasks"), dict) or not isinstance(data.get("counter"), int):
        raise StoreError(_t("bad_data", detail="tasks.json shape"))
    return data


def _find_task(tasks: dict, query: str) -> dict:
    query = query.strip()
    if not query:
        raise UsageError(_t("unexpected", value="ID"))
    exact = tasks.get(query)
    if exact:
        return exact
    lowered = query.lower()
    matches = [task for task_id, task in tasks.items() if task_id.lower() == lowered]
    if len(matches) == 1:
        return matches[0]
    matches = [task for task_id, task in tasks.items() if task_id.lower().startswith(lowered)]
    if len(matches) == 1:
        return matches[0]
    if len(matches) > 1:
        raise UsageError(_t("ambiguous", kind="task", value=query))
    raise UsageError(_t("not_found", kind="task", value=query))


def _new_task(task_id: str, title: str, opts: dict) -> dict:
    state = _normalize_state(opts.get("state", "open"))
    now = _now()
    task = {
        "id": task_id,
        "title": title,
        "state": state,
        "objective": str(opts.get("objective", "") or ""),
        "evidence": list(opts.get("evidence", [])),
        "changes": list(opts.get("changes", [])),
        "results": list(opts.get("results", [])),
        "constraints": list(opts.get("constraints", [])),
        "next_steps": list(opts.get("next_steps", [])),
        "agent": opts.get("agent") or None,
        "created_at": now,
        "updated_at": now,
        "resumed_at": None,
        "resume_count": 0,
        "finished_at": None,
        "interruption_reason": None,
        "history": [{"ts": now, "event": "create", "state": state}],
    }
    return task


def _update_task_fields(task: dict, opts: dict) -> list[str]:
    changed: list[str] = []
    if "title" in opts:
        title = str(opts["title"]).strip()
        if not title:
            raise UsageError(_t("needs_title"))
        if task.get("title") != title:
            task["title"] = title
            changed.append("title")
    if "objective" in opts:
        objective = str(opts["objective"])
        if task.get("objective") != objective:
            task["objective"] = objective
            changed.append("objective")
    for field in TASK_LIST_FIELDS:
        values = opts.get(field)
        if values:
            items = task.setdefault(field, [])
            if not isinstance(items, list):
                items = []
                task[field] = items
            items.extend(str(item) for item in values)
            changed.append(field)
    if "state" in opts:
        state = _normalize_state(str(opts["state"]))
        if task.get("state") != state:
            task["state"] = state
            changed.append("state")
            if state == "done":
                task["finished_at"] = _now()
    if "agent" in opts and opts["agent"]:
        if task.get("agent") != opts["agent"]:
            task["agent"] = opts["agent"]
            changed.append("agent")
    if "reason" in opts and opts["reason"]:
        task["interruption_reason"] = str(opts["reason"])
        changed.append("interruption_reason")
    return changed


def _task_summary(task: dict) -> dict:
    return {"id": task["id"], "title": task["title"], "state": task["state"]}


def _handoff_payload(task: dict) -> dict:
    payload = {"objective": task.get("objective", "")}
    for field in TASK_LIST_FIELDS:
        payload[field] = list(task.get(field, []))
    if task.get("resume_text"):
        payload["resume_text"] = str(task["resume_text"])
    return payload


def _handoff_text(task: dict) -> str:
    lines = [f"[hydra task {task['id']}: {task['title']} | state: {task['state']}]"]
    if task.get("objective"):
        lines.append(f"objective: {task['objective']}")
    for field in TASK_LIST_FIELDS:
        items = task.get(field) or []
        if items:
            lines.append(f"{field}: " + "; ".join(str(item) for item in items))
    if task.get("resume_text"):
        lines.append(f"resume_text: {task['resume_text']}")
    if task.get("interruption_reason"):
        lines.append(f"interruption_reason: {task['interruption_reason']}")
    return "\n".join(lines)


def _cmd_tasks(vault: Path, opts: dict, positionals: list[str]) -> int:
    data = _load_tasks(vault)
    tasks = list(data["tasks"].values())
    tasks.sort(key=lambda task: _task_order(task))
    if "state" in opts:
        wanted = _normalize_state(str(opts["state"]))
        tasks = [task for task in tasks if task.get("state") == wanted]
    summaries = [_task_summary(task) for task in tasks]
    if opts.get("json"):
        _emit(summaries)
        return 0
    if not summaries:
        print(_t("no_tasks"))
        return 0
    for summary in summaries:
        print(f"{summary['id']} [{summary['state']}] {summary['title']}")
    return 0


def _task_order(task: dict) -> tuple:
    match = re.search(r"(\d+)$", str(task.get("id", "")))
    return (int(match.group(1)) if match else 10 ** 9, str(task.get("id", "")))


def _cmd_task(vault: Path, opts: dict, positionals: list[str]) -> int:
    if not positionals:
        raise UsageError(_t("needs_title"))
    action = _fold(positionals[0])
    rest = positionals[1:]
    aliases = {
        "create": "create", "new": "create", "add": "create", "criar": "create", "nova": "create", "novo": "create",
        "update": "update", "edit": "update", "set": "update", "atualizar": "update", "editar": "update",
        "finish": "finish", "done": "finish", "complete": "finish", "concluir": "finish",
        "finalizar": "finish", "encerrar": "finish",
        "interromper": "interrupt", "interrupt": "interrupt", "stop": "interrupt", "pause": "interrupt",
        "pausar": "interrupt",
        "resume": "resume", "retomar": "resume", "continuar": "resume",
        "list": "list", "ls": "list", "listar": "list",
    }
    action = aliases.get(action)
    if not action:
        raise UsageError(_t("unexpected", value=positionals[0]))
    opts = dict(opts)
    # Allow `task create --title X` and `task update ID key=value`.
    converted: list[str] = []
    for token in rest:
        if _apply_key_value(opts, token):
            continue
        converted.append(token)
    rest = converted

    with _locked(vault):
        data = _load_tasks(vault)
        tasks = data["tasks"]
        if action == "list":
            tasks_list = sorted(tasks.values(), key=_task_order)
            _emit([_task_summary(task) for task in tasks_list])
            return 0
        if action == "create":
            title = opts.get("title")
            if title is None:
                title = " ".join(rest).strip()
            title = str(title).strip()
            if not title:
                raise UsageError(_t("needs_title"))
            counter = int(data["counter"]) + 1
            task_id = f"T-{counter:04d}"
            task = _new_task(task_id, title, opts)
            tasks[task_id] = task
            data["counter"] = counter
            _write_json(_tasks_path(vault), data)
            _append_event(vault, "task.create", {"id": task_id, "title": title, "state": task["state"]})
            _emit(task)
            return 0

        if not rest:
            raise UsageError(_t("unexpected", value="ID"))
        task = _find_task(tasks, rest[0])
        extra = rest[1:]
        if action == "update":
            for token in extra:
                if not _apply_key_value(opts, token):
                    raise UsageError(_t("unexpected", value=token))
            changed = _update_task_fields(task, opts)
            if not changed:
                _emit(task)
                return 0
            task["updated_at"] = _now()
            task.setdefault("history", []).append({"ts": task["updated_at"], "event": "update", "fields": changed})
            _write_json(_tasks_path(vault), data)
            _append_event(vault, "task.update", {"id": task["id"], "fields": changed})
            _emit(task)
            return 0

        if action == "finish":
            opts_results = list(opts.get("results", []))
            if extra:
                opts_results.append(" ".join(extra))
            if opts.get("text"):
                opts_results.append(str(opts["text"]))
            if opts_results:
                task.setdefault("results", []).extend(str(item) for item in opts_results)
            task["state"] = "done"
            task["finished_at"] = _now()
            task["updated_at"] = task["finished_at"]
            task.setdefault("history", []).append({"ts": task["updated_at"], "event": "finish"})
            _write_json(_tasks_path(vault), data)
            _append_event(vault, "task.finish", {"id": task["id"], "results": len(opts_results)})
            _emit(task)
            return 0

        if action == "interrupt":
            reason = opts.get("reason") or (opts.get("text") if opts.get("text") else None)
            if extra:
                reason = " ".join(extra) if not reason else reason
            if reason:
                task["interruption_reason"] = str(reason)
            task["state"] = "interrupted"
            task["updated_at"] = _now()
            task.setdefault("history", []).append({"ts": task["updated_at"], "event": "interrupt",
                                                   "reason": task.get("interruption_reason")})
            _write_json(_tasks_path(vault), data)
            _append_event(vault, "task.interrupt", {"id": task["id"], "reason": task.get("interruption_reason")})
            _emit(task)
            return 0

        if action == "resume":
            return _resume_locked(vault, data, task)
    return 1


def _resume_locked(vault: Path, data: dict, task: dict | None = None, note: str | None = None) -> int:
    tasks = data["tasks"]
    if task is None:
        candidates = [item for item in tasks.values() if item.get("state") in ("interrupted", "open")]
        if not candidates:
            raise UsageError(_t("not_found", kind="task", value="retomável"))
        candidates.sort(key=_task_order)
        task = candidates[-1]
    previous_state = task.get("state")
    now = _now()
    task["state"] = "in_progress"
    task["resumed_at"] = now
    task["updated_at"] = now
    task["resume_count"] = int(task.get("resume_count", 0)) + 1
    history_entry = {"ts": now, "event": "resume", "from": previous_state}
    if note:
        task["resume_text"] = note
        history_entry["note"] = note
    task.setdefault("history", []).append(history_entry)
    _write_json(_tasks_path(vault), data)
    event = {"id": task["id"], "from": previous_state}
    if note:
        event["has_note"] = True
    _append_event(vault, "task.resume", event)
    output = dict(task)
    output["resumed"] = True
    output["resumed_from"] = previous_state
    output["handoff"] = _handoff_payload(task)
    output["continuity"] = _handoff_payload(task)
    _emit(output)
    return 0


def _cmd_resume(vault: Path, opts: dict, positionals: list[str]) -> int:
    query = opts.get("task") or (positionals[0] if positionals else "")
    note = " ".join(positionals[1:]).strip() or str(opts.get("text", "")).strip() or None
    with _locked(vault):
        data = _load_tasks(vault)
        task = _find_task(data["tasks"], query) if query else None
        return _resume_locked(vault, data, task, note)


# ---------------------------------------------------------------------------
# Facts / remember / accept / list / invalidate
# ---------------------------------------------------------------------------

def _facts_path(vault: Path) -> Path:
    return vault / "facts.json"


def _default_facts() -> dict:
    return {"version": 1, "counter": 0, "facts": {}}


def _load_facts(vault: Path) -> dict:
    data = _read_json(_facts_path(vault), _default_facts)
    if not isinstance(data.get("facts"), dict) or not isinstance(data.get("counter"), int):
        raise StoreError(_t("bad_data", detail="facts.json shape"))
    return data


def _find_fact(facts: dict, query: str) -> dict:
    query = query.strip()
    if query in facts:
        return facts[query]
    lowered = query.lower()
    matches = [fact for fact_id, fact in facts.items() if fact_id.lower() == lowered]
    if len(matches) == 1:
        return matches[0]
    matches = [fact for fact_id, fact in facts.items() if fact_id.lower().startswith(lowered)]
    if len(matches) == 1:
        return matches[0]
    if len(matches) > 1:
        raise UsageError(_t("ambiguous", kind="fact", value=query))
    raise UsageError(_t("not_found", kind="fact", value=query))


def _fact_order(fact: dict) -> tuple:
    match = re.search(r"(\d+)$", str(fact.get("id", "")))
    return (int(match.group(1)) if match else 10 ** 9, str(fact.get("id", "")))


def _invalidate_fact(fact: dict, by_id: str | None, now: str) -> None:
    fact["status"] = "invalidated"
    fact["invalidated_at"] = now
    fact["invalidated_by"] = by_id
    fact["updated_at"] = now


def _cmd_remember(vault: Path, opts: dict, positionals: list[str]) -> int:
    text = " ".join(positionals).strip() or str(opts.get("text", "")).strip()
    if not text:
        raise UsageError(_t("needs_text"))
    key = str(opts.get("key", "")).strip() or None
    source = str(opts.get("source", "")).strip() or None
    agent = str(opts.get("agent", "")).strip() or None
    supersedes_query = str(opts.get("supersedes", "")).strip() or None

    with _locked(vault):
        data = _load_facts(vault)
        facts = data["facts"]
        supersedes = None
        version = 1
        if supersedes_query:
            supersedes = _find_fact(facts, supersedes_query)
            if key is None:
                key = supersedes.get("key")
            version = int(supersedes.get("version", 1)) + 1
        elif key:
            same_key = [fact for fact in facts.values() if fact.get("key") == key]
            if same_key:
                latest = max(same_key, key=lambda fact: (int(fact.get("version", 1)), _fact_order(fact)))
                supersedes = latest
                version = int(latest.get("version", 1)) + 1

        counter = int(data["counter"]) + 1
        fact_id = f"F-{counter:04d}"
        now = _now()
        fact = {
            "id": fact_id,
            "key": key,
            "text": text,
            "version": version,
            "status": "pending",
            "supersedes": supersedes.get("id") if supersedes else None,
            "invalidated_by": None,
            "invalidated_at": None,
            "source": source,
            "agent": agent,
            "created_at": now,
            "updated_at": now,
            "accepted_at": None,
        }
        if supersedes and supersedes.get("status") == "pending":
            _invalidate_fact(supersedes, fact_id, now)
            fact["supersedes_status"] = "pending"
        facts[fact_id] = fact
        data["counter"] = counter
        _write_json(_facts_path(vault), data)
        _append_event(vault, "fact.remember", {
            "id": fact_id, "key": key, "version": version,
            "supersedes": fact["supersedes"],
        })
        _emit(fact)
        return 0


def _accept_one(vault: Path, data: dict, query: str) -> tuple[dict, list[str]]:
    facts = data["facts"]
    fact = _find_fact(facts, query)
    if fact.get("status") == "invalidated":
        if not fact.get("invalidated_by") and query:
            pass
        raise UsageError(_t("not_found", kind="fact ativo", value=query))
    now = _now()
    invalidated: list[str] = []
    if fact.get("status") != "accepted":
        fact["status"] = "accepted"
        fact["accepted_at"] = now
        fact["updated_at"] = now
        key = fact.get("key")
        for other_id, other in facts.items():
            if other_id == fact["id"]:
                continue
            same_key = bool(key) and other.get("key") == key
            explicit = fact.get("supersedes") == other_id
            older_pending = same_key and other.get("status") == "pending" and int(other.get("version", 1)) < int(fact.get("version", 1))
            if (same_key and other.get("status") == "accepted") or explicit or older_pending:
                _invalidate_fact(other, fact["id"], now)
                invalidated.append(other_id)
        _write_json(_facts_path(vault), data)
        _append_event(vault, "fact.accept", {"id": fact["id"], "invalidated": invalidated})
    return fact, invalidated


def _cmd_accept(vault: Path, opts: dict, positionals: list[str]) -> int:
    if not positionals:
        raise UsageError(_t("unexpected", value="ID"))
    with _locked(vault):
        data = _load_facts(vault)
        outputs = []
        for query in positionals:
            fact, invalidated = _accept_one(vault, data, query)
            item = dict(fact)
            item["invalidated"] = invalidated
            outputs.append(item)
        _emit(outputs[0] if len(outputs) == 1 else outputs)
        return 0


def _cmd_invalidate(vault: Path, opts: dict, positionals: list[str]) -> int:
    if not positionals:
        raise UsageError(_t("unexpected", value="ID"))
    with _locked(vault):
        data = _load_facts(vault)
        facts = data["facts"]
        by_id = opts.get("by") or None
        outputs = []
        now = _now()
        for query in positionals:
            fact = _find_fact(facts, query)
            if by_id:
                replacement = _find_fact(facts, str(by_id))
                by_id = replacement["id"]
            if fact.get("status") != "invalidated":
                _invalidate_fact(fact, str(by_id) if by_id else None, now)
                _append_event(vault, "fact.invalidate", {"id": fact["id"], "by": by_id})
            outputs.append(fact)
        _write_json(_facts_path(vault), data)
        _emit(outputs[0] if len(outputs) == 1 else outputs)
        return 0


def _cmd_list_facts(vault: Path, opts: dict, positionals: list[str]) -> int:
    data = _load_facts(vault)
    facts = sorted(data["facts"].values(), key=_fact_order)
    if opts.get("accepted"):
        facts = [fact for fact in facts if fact.get("status") == "accepted"]
    elif opts.get("pending"):
        facts = [fact for fact in facts if fact.get("status") == "pending"]
    elif opts.get("invalidated"):
        facts = [fact for fact in facts if fact.get("status") == "invalidated"]
    elif opts.get("active"):
        facts = [fact for fact in facts if fact.get("status") == "accepted"]
    if positionals and not opts.get("all"):
        terms = {_fold(term) for term in positionals if term}
        facts = [fact for fact in facts if any(term in _fold(f"{fact.get('key', '')} {fact.get('text', '')}") for term in terms)]
    _emit(facts)
    return 0


# ---------------------------------------------------------------------------
# Journal
# ---------------------------------------------------------------------------

def _journal_list(vault: Path, *, verify: bool = False) -> int:
    data, errors = _load_journal(vault, verify=True)
    if verify:
        event_report = verify_events(vault)
        ok = not errors and event_report["ok"]
        _emit({
            "ok": ok,
            "journal": len(data["entries"]),
            "events": event_report["events"],
            "errors": errors + event_report["errors"],
            "head": data["entries"][-1]["hash"] if data["entries"] else ZERO_HASH,
        })
        return 0 if ok else 1
    _emit(data["entries"])
    return 0


def _cmd_journal(vault: Path, opts: dict, positionals: list[str]) -> int:
    if opts.get("verify") or opts.get("events"):
        return _journal_list(vault, verify=True)
    if positionals:
        action = _fold(positionals[0])
        if action in ("add", "append", "new", "nova", "novo", "adicionar"):
            positionals = positionals[1:]
            action = "add"
        elif action in ("list", "ls", "listar", "show"):
            positionals = positionals[1:]
            action = "list"
        else:
            action = "add"
    else:
        action = "list"
    if action == "list":
        return _journal_list(vault, verify=False)
    text = " ".join(positionals).strip() or str(opts.get("text", "")).strip()
    if not text:
        raise UsageError(_t("needs_text"))
    with _locked(vault):
        entry = _append_journal_entry(vault, text, task=opts.get("task"), agent=opts.get("agent"))
        _emit(entry)
        return 0


# ---------------------------------------------------------------------------
# Read-only local ask
# ---------------------------------------------------------------------------

_WORD_RE = re.compile(r"[\w-]+", re.UNICODE)


def _tokens(text: str) -> list[str]:
    seen = []
    for token in _WORD_RE.findall(_fold(text)):
        if len(token) >= 2 or token.isdigit():
            if token not in seen:
                seen.append(token)
    if not seen:
        folded = _fold(text).strip()
        if folded:
            seen.append(folded)
    return seen


def _score_text(text: str, terms: list[str], phrase: str) -> int:
    lowered = _fold(text)
    # Repeated package names and paths should not outrank an exact decision.
    matched = sum(term in lowered for term in terms)
    return 4 * matched + (8 if phrase and phrase in lowered else 0)


def _select_context(vault: Path, query: str) -> list[dict]:
    terms = _tokens(query)
    stop = {"de", "da", "do", "das", "dos", "em", "the", "of", "is", "and", "que", "para"}
    terms = [word for word in terms if word not in stop] or terms
    phrase = _fold(query).strip()
    candidates: list[dict] = []

    def add_candidate(source: str, item_id: str, text: str, priority: int, extra: dict | None = None) -> None:
        if not text:
            return
        cleaned = _redact_secrets(text)
        if not cleaned.strip():
            return
        if source == "files":
            # Show matching lines, not a long map's unrelated first 2 kB.
            ranked = sorted(
                ((_score_text(line, terms, phrase), line) for line in cleaned.splitlines()
                 if not line.startswith("<!--")),
                key=lambda row: -row[0],
            )
            if not ranked or not ranked[0][0]:
                return
            score = ranked[0][0]
            cleaned = "\n".join(line[:400] for weight, line in ranked[:4] if weight == score)
        else:
            score = _score_text(cleaned, terms, phrase)
            if score <= 0:
                return
        payload = {"source": source, "id": item_id, "score": score + priority, "text": cleaned}
        if extra:
            payload.update(extra)
        candidates.append(payload)

    # Structured vault records (missing files simply contribute nothing).
    try:
        facts = _load_facts(vault)["facts"]
        for fact in facts.values():
            if fact.get("status") != "accepted":
                continue
            add_candidate("facts", str(fact.get("id")), str(fact.get("text", "")), 3,
                          {"status": "accepted", "key": fact.get("key")})
    except (StoreError, OSError, ValueError):
        pass
    try:
        tasks = _load_tasks(vault)["tasks"]
        for task in tasks.values():
            parts = [str(task.get("title", "")), str(task.get("objective", ""))]
            for field in TASK_LIST_FIELDS:
                parts.extend(str(item) for item in task.get(field, []) or [])
            if task.get("resume_text"):
                parts.append(str(task["resume_text"]))
            if task.get("interruption_reason"):
                parts.append(str(task["interruption_reason"]))
            add_candidate("tasks", str(task.get("id")), "\n".join(part for part in parts if part), 2,
                          {"state": task.get("state")})
    except (StoreError, OSError, ValueError):
        pass
    try:
        journal, _ = _load_journal(vault, verify=False)
        for entry in journal["entries"]:
            add_candidate("journal", str(entry.get("id")), str(entry.get("text", "")), 1)
    except (StoreError, OSError, ValueError):
        pass

    # Bounded scan of human-readable files inside the vault. Never follow links.
    # Vault docs/*.md (listed in the generated inventory) are searched first.
    known = {_tasks_path(vault), _facts_path(vault), _journal_path(vault), _events_path(vault)}
    scanned = 0
    if vault.is_dir() and not vault.is_symlink():
        docs_root = vault / "docs"
        doc_paths: list[Path] = []
        other_paths: list[Path] = []
        if docs_root.is_dir() and not docs_root.is_symlink():
            try:
                doc_paths = sorted(path for path in docs_root.rglob("*.md")
                                   if not path.is_symlink() and path.is_file())
            except OSError:
                doc_paths = []
        try:
            for path in sorted(vault.rglob("*")):
                if path in doc_paths:
                    continue
                other_paths.append(path)
        except OSError:
            other_paths = []
        for path in doc_paths + other_paths:
            if scanned >= MAX_SCAN_FILES:
                break
            try:
                if path in known or path.is_symlink() or not path.is_file():
                    continue
                relative = path.relative_to(vault)
                if any(part.startswith(".") for part in relative.parts):
                    continue
                if relative.parts and relative.parts[0] in ("agents",):
                    continue
                if path.suffix.lower() not in (".md", ".txt", ".rst"):
                    continue
                if path.stat().st_size > 131072:
                    continue
                text = path.read_text(encoding="utf-8", errors="replace")
            except (OSError, ValueError):
                continue
            scanned += 1
            in_docs = bool(relative.parts) and relative.parts[0] == "docs"
            add_candidate("files", str(relative), text.strip(), 1 if in_docs else 0)
    # When the whole phrase is available, omit unrelated partial map hits
    # (e.g. “teste” in `/home/tester` for “monitor de teste”).
    if len(terms) > 1 and any(phrase in _fold(item["text"]) for item in candidates):
        candidates = [item for item in candidates
                      if item["source"] != "files" or phrase in _fold(item["text"])]
    candidates.sort(key=lambda item: (-item["score"], item["source"], item["id"]))
    selected = []
    used = 0
    for item in candidates[:12]:
        excerpt = item["text"]
        if len(excerpt) > 2000:
            excerpt = excerpt[:2000].rstrip() + "…"
        if used + len(excerpt) > MAX_CONTEXT_CHARS and selected:
            continue
        selected.append({**item, "text": excerpt})
        used += len(excerpt)
    return selected


def _ask_payload(vault: Path, query: str) -> dict:
    matches = _select_context(Path(vault), query)
    if matches:
        answer = "\n".join(f"[{item['source']}:{item['id']}] {item['text']}" for item in matches)
    else:
        answer = _t("no_matches")
    sources = []
    for item in matches:
        if item["source"] not in sources:
            sources.append(item["source"])
    return {
        "query": query,
        "read_only": True,
        "local_only": True,
        "matches": matches,
        "context": matches,
        "sources": sources,
        "answer": answer,
    }


def _cmd_ask(vault: Path, opts: dict, positionals: list[str]) -> int:
    query = " ".join(positionals).strip() or str(opts.get("text", "")).strip()
    if not query:
        raise UsageError(_t("needs_text"))
    # Strictly read-only: no lock file, no mkdir, no chmod, no event append.
    payload = _ask_payload(vault, query)
    if opts.get("json"):
        _emit(payload)
        return 0
    lines = [_t("ask_header", query=query), "", payload["answer"]]
    if payload["sources"]:
        lines.append("")
        lines.append(f"{_t('sources_label')}: {', '.join(payload['sources'])}")
    print("\n".join(lines), flush=True)
    return 0


# ---------------------------------------------------------------------------
# Supervised agent transfer
# ---------------------------------------------------------------------------

def _preferences(vault: Path) -> dict:
    try:
        return _read_json(vault / "preferences.json", dict)
    except (StoreError, OSError, ValueError):
        return {}


def _normalize_agent(name: str) -> str:
    key = _fold(name).strip()
    agent = AGENT_ALIASES.get(key)
    if not agent:
        raise UsageError(_t("unknown_agent", value=name))
    return agent


def _resolve_model(vault: Path, agent: str, opts: dict) -> str | None:
    explicit = opts.get("model")
    if explicit:
        return str(explicit).strip() or None
    prefs = _preferences(vault)
    agents_pref = prefs.get("agents")
    if isinstance(agents_pref, dict):
        entry = agents_pref.get(agent)
        if isinstance(entry, dict) and entry.get("model"):
            return str(entry["model"])
        if isinstance(entry, str) and entry:
            return entry
    models_pref = prefs.get("models")
    if isinstance(models_pref, dict) and models_pref.get(agent):
        return str(models_pref[agent])
    if isinstance(prefs.get(agent), dict) and prefs[agent].get("model"):
        return str(prefs[agent]["model"])
    env_specific = os.environ.get(f"HYDRA_AGENT_MODEL_{agent.upper()}")
    if env_specific:
        return env_specific.strip() or None
    env_general = os.environ.get("HYDRA_AGENT_MODEL") or os.environ.get("HYDRA_MODEL")
    if env_general:
        return env_general.strip() or None
    if not models_pref and prefs.get("model"):
        return str(prefs["model"])
    return None


def _agent_command(agent: str, binary: str, prompt: str, model: str | None) -> list[str]:
    """Build a real, non-shell command line for the chosen agent."""
    if agent == "omp":
        command = [binary]
        if model:
            command += ["--model", model]
        command += ["--", prompt]
        return command
    if agent == "codex":
        command = [binary]
        if model:
            command += ["--model", model]
        command += ["--", prompt]
        return command
    if agent == "hermes":
        command = [binary, "chat"]
        if model:
            command += ["-m", model]
        command += ["-q", prompt]
        return command
    if agent == "claude":
        command = [binary]
        if model:
            command += ["--model", model]
        command += ["--", prompt]
        return command
    if agent == "opencode":
        command = [binary]
        if model:
            command += ["--model", model]
        command += ["--prompt", prompt]
        return command
    raise UsageError(_t("unknown_agent", value=agent))


def _confirmed(prompt: str) -> bool:
    sys.stderr.write(prompt)
    sys.stderr.flush()
    try:
        reply = sys.stdin.readline()
    except (OSError, UnicodeError):
        return False
    if not reply:
        return False
    return _fold(reply.strip()) in {"y", "yes", "s", "sim", "confirm", "confirmo", "aceito", "accept", "ok"}


def _append_chat(vault: Path, agent: str, record: dict) -> Path:
    directory = vault / "agents" / agent
    _ensure_dir(vault / "agents")
    _ensure_dir(directory)
    path = directory / "chat.jsonl"
    _check_private_file(path)
    if not path.exists():
        fd = os.open(str(path), os.O_WRONLY | os.O_CREAT | os.O_EXCL | _no_follow(), 0o600)
        os.close(fd)
        os.chmod(path, 0o600)
    _append_jsonl(path, record)
    return path


def _select_agent() -> str:
    """Offer an interactive agent menu when no agent was chosen."""
    lines = [_t("agent_select_header")]
    for index, agent_id in enumerate(AGENT_IDS, start=1):
        lines.append(f"  {index}) {agent_id} — {AGENT_NAMES[agent_id]}")
    sys.stderr.write("\n".join(lines) + "\n")
    sys.stderr.flush()
    for _ in range(3):
        sys.stderr.write(_t("agent_select_prompt"))
        sys.stderr.flush()
        try:
            reply = sys.stdin.readline()
        except (OSError, UnicodeError):
            reply = ""
        if not reply:
            break
        choice = _fold(reply.strip())
        if choice.isdigit():
            number = int(choice)
            if 1 <= number <= len(AGENT_IDS):
                return AGENT_IDS[number - 1]
        if choice in AGENT_ALIASES:
            return AGENT_ALIASES[choice]
        for agent_id in AGENT_IDS:
            if choice in (_fold(agent_id), _fold(AGENT_NAMES[agent_id])):
                return agent_id
        _err(_t("agent_select_invalid"))
    raise UsageError(_t("agent_required"))


def _choose_agent(vault: Path, opts: dict, positionals: list[str]) -> str:
    """Resolve --agent, a leading agent token, preferences, or interactive menu."""
    agent_value = opts.get("agent")
    if not agent_value and positionals:
        candidate = _fold(positionals[0])
        if candidate in AGENT_ALIASES:
            agent_value = positionals.pop(0)
    if not agent_value:
        prefs = _preferences(vault)
        default_agent = prefs.get("default_agent") or os.environ.get("HYDRA_AGENT")
        if default_agent:
            agent_value = str(default_agent)
    if not agent_value:
        return _select_agent()
    return _normalize_agent(str(agent_value))


def _context_preview(agent: str, model: str | None, task: dict | None, prompt: str,
                     *, chat: bool = False) -> str:
    lines = [_t("preview_chat") if chat else _t("preview_agent")]
    lines.append(f"{_t('preview_agent_label')}: {agent} ({AGENT_NAMES[agent]})")
    lines.append(f"{_t('preview_model_label')}: {model or '-'}")
    if not chat:
        lines.append(f"{_t('preview_task_label')}: {task['id'] if task else '-'}")
    excerpt = prompt
    if len(excerpt) > MAX_PREVIEW_CHARS:
        excerpt = excerpt[:MAX_PREVIEW_CHARS].rstrip() + "…"
    lines.append(f"{_t('preview_context_label')}:")
    lines.append(excerpt)
    return "\n".join(lines) + "\n"


def _run_session(vault: Path, agent: str, opts: dict, *, prompt: str, text: str,
                 task: dict | None, chat: bool) -> int:
    model = _resolve_model(vault, agent, opts)
    binary_name = str(opts.get("bin") or agent)
    binary = shutil.which(binary_name)
    if not binary:
        raise UsageError(_t("agent_missing", value=binary_name))

    if not (opts.get("yes") or opts.get("confirm")):
        preview = _context_preview(agent, model, task, prompt, chat=chat)
        sys.stderr.write(preview)
        sys.stderr.flush()
        if chat:
            confirmed = _confirmed(_t("confirm_chat_prompt", name=AGENT_NAMES[agent]))
        else:
            confirmed = _confirmed(_t("confirm_prompt", name=AGENT_NAMES[agent]))
        if not confirmed:
            _err(_t("chat_denied") if chat else _t("confirm_denied"))
            return 1

    save_transcript = bool(opts.get("save-chat") or opts.get("transcript"))
    command = _agent_command(agent, binary, prompt, model)
    started = _now()
    chat_path: Path | None = None
    if not chat:
        with _locked(vault):
            if save_transcript:
                record = {
                    "role": "user",
                    "agent": agent,
                    "ts": started,
                    "text": text,
                    "prompt": prompt,
                    "model": model,
                    "task": task["id"] if task else None,
                }
                chat_path = _append_chat(vault, agent, record)
            _append_event(vault, "agent.transfer.start", {
                "agent": agent,
                "model": model,
                "task": task["id"] if task else None,
                "chars": len(prompt),
                "sha256": hashlib.sha256(prompt.encode("utf-8")).hexdigest(),
            })
    elif save_transcript:
        with _locked(vault):
            record = {
                "role": "user",
                "agent": agent,
                "ts": started,
                "text": text,
                "model": model,
                "mode": "chat",
            }
            chat_path = _append_chat(vault, agent, record)

    try:
        # Inherit the terminal directly so the chosen agent stays interactive.
        completed = subprocess.run(command, shell=False, check=False)
        returncode = int(completed.returncode if completed.returncode is not None else 1)
    except FileNotFoundError:
        returncode = 127
    except OSError:
        returncode = 126

    finished = _now()
    if not chat:
        with _locked(vault):
            if save_transcript:
                chat_path = _append_chat(vault, agent, {
                    "role": "result",
                    "agent": agent,
                    "ts": finished,
                    "exit_code": returncode,
                    "task": task["id"] if task else None,
                })
            _append_event(vault, "agent.transfer.end", {
                "agent": agent,
                "exit_code": returncode,
                "task": task["id"] if task else None,
            })
    elif save_transcript:
        with _locked(vault):
            chat_path = _append_chat(vault, agent, {
                "role": "result",
                "agent": agent,
                "ts": finished,
                "exit_code": returncode,
                "mode": "chat",
            })

    _emit({
        "agent": agent,
        "name": AGENT_NAMES[agent],
        "model": model,
        "sent": True,
        "exit_code": returncode,
        "task": task["id"] if task else None,
        "chat": str(chat_path) if chat_path else None,
        "transcript": bool(chat_path),
    })
    return 0 if returncode == 0 else (returncode if 0 < returncode < 256 else 1)


def _cmd_agent(vault: Path, opts: dict, positionals: list[str]) -> int:
    positionals = list(positionals)
    agent = _choose_agent(vault, opts, positionals)

    text = " ".join(positionals).strip()
    if not text:
        text = str(opts.get("text", "")).strip()
    if not text:
        raise UsageError(_t("needs_text"))

    task = None
    task_id = opts.get("task")
    if task_id:
        task = _find_task(_load_tasks(vault)["tasks"], str(task_id))
    prompt = text if task is None else f"{text}\n\n{_handoff_text(task)}"
    return _run_session(vault, agent, opts, prompt=prompt, text=text, task=task, chat=False)


def _cmd_chat(vault: Path, opts: dict, positionals: list[str]) -> int:
    positionals = list(positionals)
    agent = _choose_agent(vault, opts, positionals)

    text = " ".join(positionals).strip()
    if not text:
        text = str(opts.get("text", "")).strip()
    if not text:
        raise UsageError(_t("needs_text"))
    # Chat is separate: never include vault memory, docs, journal or task context.
    return _run_session(vault, agent, opts, prompt=text, text=text, task=None, chat=True)


# ---------------------------------------------------------------------------
# Dispatch
# ---------------------------------------------------------------------------

_HELP = """Hydra Intelligence — tarefas, memória e agentes / tasks, memory and agents

  tasks [--json] [--state ESTADO]
  task create TÍTULO [--objective TEXTO] [--evidence TEXTO]... [--state ESTADO]
  task update ID [--title TÍTULO] [--objective TEXTO] [--evidence TEXTO]...
                   [--result TEXTO] [--constraint TEXTO] [--next TEXTO] [--state ESTADO]
  task finish ID [--result TEXTO]
  task interromper ID [--reason TEXTO]
  resume ID
  remember TEXTO [--key CHAVE] [--source FONTE] [--agent AGENTE]
  accept ID...
  list [--accepted|--pending|--invalidated] [--json]
  invalidate ID... [--by NOVO_ID]
  journal [add TEXTO | list | --verify]
  ask TEXTO [--json]        (read-only local context; docs, accepted memory, tasks)
  agent TEXTO [--agent AGENTE] [--model MODELO] [--task ID] [--yes] [--save-chat]
  chat TEXTO [--agent AGENTE] [--model MODELO] [--yes] [--save-chat]
  verify                    (event/journal hash chains)
"""


def _dispatch(argv: list[str], vault: Path) -> int:
    if isinstance(argv, str):
        raise UsageError(_t("unexpected", value=argv))
    tokens = list(argv)
    # Tolerate a leading program name and global flags when dispatched from the main CLI.
    if tokens and os.path.basename(tokens[0]) in ("hydra_intelligence.py", "hydra-intelligence", "hydra_tasks.py"):
        tokens = tokens[1:]
    while tokens and tokens[0].startswith("--"):
        head = tokens[0]
        if head == "--json":
            tokens = tokens[1:]
            continue
        if head in ("--vault", "--store") and len(tokens) >= 2:
            tokens = tokens[2:]
            continue
        break
    if not tokens:
        print(_HELP, end="")
        return 0
    command = _fold(tokens[0]).replace("_", "-")
    opts, positionals = _parse(tokens[1:])
    if opts.get("help") or command in ("help", "ajuda", "-h", "--help"):
        print(_HELP, end="")
        return 0

    command_aliases = {
        "tasks": "tasks", "tarefas": "tasks", "ls-tasks": "tasks",
        "task": "task", "tarefa": "task",
        "resume": "resume", "retomar": "resume", "continuar": "resume",
        "remember": "remember", "lembrar": "remember", "memorizar": "remember",
        "accept": "accept", "aceitar": "accept",
        "list": "list", "listar": "list", "facts": "list", "fatos": "list",
        "invalidate": "invalidate", "invalidar": "invalidate", "forget": "invalidate",
        "esquecer": "invalidate",
        "journal": "journal", "diario": "journal", "diário": "journal",
        "ask": "ask", "perguntar": "ask", "consulta": "ask",
        "agent": "agent", "agente": "agent",
        "chat": "chat", "conversar": "chat", "conversa": "chat",
        "verify": "verify", "verificar": "verify",
        "events": "events", "eventos": "events",
    }
    command = command_aliases.get(command)
    if not command:
        raise UsageError(_t("unknown_option", option=tokens[0]))

    if not isinstance(vault, Path):
        vault = Path(vault)
    if command in ("tasks", "task", "resume", "remember", "accept", "list", "invalidate", "journal"):
        if command == "tasks":
            return _cmd_tasks(vault, opts, positionals)
        if command == "task":
            return _cmd_task(vault, opts, positionals)
        if command == "resume":
            return _cmd_resume(vault, opts, positionals)
        if command == "remember":
            return _cmd_remember(vault, opts, positionals)
        if command == "accept":
            return _cmd_accept(vault, opts, positionals)
        if command == "list":
            return _cmd_list_facts(vault, opts, positionals)
        if command == "invalidate":
            return _cmd_invalidate(vault, opts, positionals)
        if command == "journal":
            return _cmd_journal(vault, opts, positionals)
    if command == "ask":
        return _cmd_ask(vault, opts, positionals)
    if command == "agent":
        return _cmd_agent(vault, opts, positionals)
    if command == "chat":
        return _cmd_chat(vault, opts, positionals)
    if command == "verify":
        report = verify_events(vault)
        journal_data, journal_errors = _load_journal(vault, verify=True) if vault.is_dir() else ({"entries": []}, [])
        report["journal"] = len(journal_data["entries"])
        report["errors"] = list(report.get("errors", [])) + journal_errors
        report["ok"] = bool(report["ok"] and not journal_errors)
        _emit(report)
        return 0 if report["ok"] else 1
    if command == "events":
        events, errors = _load_events(vault, verify=True)
        _emit({"ok": not errors, "events": events, "errors": errors})
        return 0 if not errors else 1
    return 2


def run(argv, vault) -> int:
    """Execute a task/memory/agent command against *vault* (a pathlib.Path)."""
    try:
        return _dispatch(list(argv) if not isinstance(argv, str) else argv, Path(vault))
    except UsageError as error:
        _err(str(error))
        return 2
    except StoreError as error:
        _err(str(error))
        return 1
    except (OSError, ValueError) as error:
        _err(str(error))
        return 1


if __name__ == "__main__":
    arguments = sys.argv[1:]
    default_vault = os.environ.get("HYDRA_VAULT")
    if not default_vault:
        data_home = os.environ.get("XDG_DATA_HOME") or os.path.join(os.path.expanduser("~"), ".local", "share")
        default_vault = os.path.join(data_home, "hydra", "intelligence")
    if arguments[:1] == ["--vault"] and len(arguments) >= 2:
        default_vault = arguments[1]
        arguments = arguments[2:]
    raise SystemExit(run(arguments, Path(default_vault)))
