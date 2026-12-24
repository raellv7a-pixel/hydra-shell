#!/usr/bin/env python3
"""Private local Hydra vault, agent wiring, health and optional Prowl indexing.

Only the Python standard library is used. Task commands are delegated to the
adjacent hydra_tasks.py module as hydra_tasks.run(sys.argv[1:], vault).
"""
from __future__ import annotations

import contextlib
import fcntl
import json
import os
import re
import shutil
import stat
import subprocess
import sys
import tempfile
from pathlib import Path

APP = "hydra-intelligence"
VERSION = "1.0.0"
HERE = Path(__file__).resolve().parent
REPO_ROOT = HERE.parents[1]
SKILL_SOURCE = REPO_ROOT / ".agents/skills/hydra-intelligence/SKILL.md"
TASKS_MODULE = HERE / "hydra_tasks.py"


def inventory_module():
    if str(HERE) not in sys.path:
        sys.path.insert(0, str(HERE))
    import hydra_inventory
    return hydra_inventory


def system_map_links(vault: Path):
    try:
        return inventory_module().map_links(vault)
    except ImportError:
        return []

INVENTORY_BEGIN = "<!-- hydra-intelligence:inventory:begin -->"
INVENTORY_END = "<!-- hydra-intelligence:inventory:end -->"
AGENTS_BEGIN = "<!-- hydra-intelligence:agents:begin -->"
AGENTS_END = "<!-- hydra-intelligence:agents:end -->"
LOCK_NAME = ".hydra-intelligence.lock"

FALLBACK_SKILL = """# Hydra Intelligence

Local private Hydra vault and task bridge.

- Vault: `${XDG_DATA_HOME:-$HOME/.local/share}/hydra-intelligence` (0700/0600).
- Own commands: `status --json`, `wire ID`, `unwire ID`, `index`, `doctor`.
- Delegated commands (`tasks --json`, `resume`, `ask`, `agent`, `chat`,
  `remember`, `accept`, `task`) call `hydra_tasks.run(sys.argv[1:], vault)`.
- Agent IDs: `codex`, `omp`, `hermes`, `claude`, `opencode`.
- Prowl is optional and local; it never changes model routing.
- `README.md` inventory, `personal.md`, `journal/`, `docs/`, the Hydra skill,
  `AGENTS.md` and `consent.md` are preserved across index and rollback.
"""


class VaultError(RuntimeError):
    pass


def is_portuguese() -> bool:
    lang = (os.environ.get("HYDRA_LANG") or os.environ.get("LC_ALL")
            or os.environ.get("LANG") or "").lower()
    return lang.startswith("pt")


def tr(en: str, pt: str) -> str:
    return pt if is_portuguese() else en


def home_dir() -> Path:
    return Path(os.environ.get("HOME") or Path.home())


def xdg_data_home() -> Path:
    return Path(os.environ.get("XDG_DATA_HOME") or home_dir() / ".local/share")


def xdg_config_home() -> Path:
    return Path(os.environ.get("XDG_CONFIG_HOME") or home_dir() / ".config")


def xdg_cache_home() -> Path:
    return Path(os.environ.get("XDG_CACHE_HOME") or home_dir() / ".cache")


def vault_path() -> Path:
    override = os.environ.get("HYDRA_INTELLIGENCE_VAULT")
    if override:
        return Path(override).expanduser().absolute()
    return (xdg_data_home() / APP).absolute()


def agent_specs():
    home = home_dir()
    config = xdg_config_home()
    return [
        {
            "id": "codex", "name": "Codex",
            "target": home / ".codex/AGENTS.md",
            "detect": [home / ".codex"],
        },
        {
            "id": "omp", "name": "OMP",
            "target": home / ".omp/agent/AGENTS.md",
            "detect": [home / ".omp", home / ".omp/agent"],
        },
        {
            "id": "hermes", "name": "Hermes",
            "target": home / ".hermes/memories/MEMORY.md",
            "detect": [home / ".hermes"],
        },
        {
            "id": "claude", "name": "Claude",
            "target": home / ".claude/CLAUDE.md",
            "detect": [home / ".claude"],
        },
        {
            "id": "opencode", "name": "OpenCode",
            "target": config / "opencode/AGENTS.md",
            "detect": [config / "opencode"],
        },
    ]


def find_agent(agent_id: str):
    for spec in agent_specs():
        if spec["id"] == agent_id:
            return spec
    return None


def marker_pair(agent_id: str):
    return (
        f"<!-- hydra-intelligence:begin id={agent_id} -->",
        f"<!-- hydra-intelligence:end id={agent_id} -->",
    )


def line_markers(text: str, begin: str, end: str):
    begins, ends = [], []
    for index, line in enumerate(text.splitlines(keepends=True)):
        clean = line.rstrip("\r\n")
        if clean == begin:
            begins.append(index)
        elif clean == end:
            ends.append(index)
    return begins, ends


def block_state(text: str, agent_id: str) -> str:
    begin, end = marker_pair(agent_id)
    begins, ends = line_markers(text, begin, end)
    if not begins and not ends:
        return "absent"
    if len(begins) == 1 and len(ends) == 1 and begins[0] < ends[0]:
        return "wired"
    return "malformed"


def replace_block(text: str, agent_id: str, body_lines) -> str:
    begin, end = marker_pair(agent_id)
    begins, ends = line_markers(text, begin, end)
    block = [begin + "\n", *(line.rstrip("\r\n") + "\n" for line in body_lines), end + "\n"]
    if not begins and not ends:
        prefix = text
        if prefix and not prefix.endswith(("\n", "\r")):
            prefix += "\n"
        return prefix + "".join(block)
    if len(begins) != 1 or len(ends) != 1 or begins[0] > ends[0]:
        raise VaultError(tr(
            f"Malformed Hydra block for {agent_id}; refusing to rewrite the file.",
            f"Bloco Hydra malformado para {agent_id}; o arquivo não será reescrito.",
        ))
    lines = text.splitlines(keepends=True)
    start, stop = begins[0], ends[0]
    return "".join(lines[:start] + block + lines[stop + 1:])


def remove_block(text: str, agent_id: str) -> str:
    begin, end = marker_pair(agent_id)
    begins, ends = line_markers(text, begin, end)
    if not begins and not ends:
        return text
    if len(begins) != 1 or len(ends) != 1 or begins[0] > ends[0]:
        raise VaultError(tr(
            f"Malformed Hydra block for {agent_id}; refusing to edit the file.",
            f"Bloco Hydra malformado para {agent_id}; o arquivo não será editado.",
        ))
    lines = text.splitlines(keepends=True)
    return "".join(lines[:begins[0]] + lines[ends[0] + 1:])


def read_exact(path: Path) -> str:
    with open(path, "r", encoding="utf-8", newline="") as handle:
        return handle.read()


def ensure_private_dir(path: Path) -> None:
    if path.is_symlink():
        raise VaultError(tr(f"Refusing symlink directory: {path}", f"Diretório symlink recusado: {path}"))
    path.mkdir(mode=0o700, parents=True, exist_ok=True)
    os.chmod(path, 0o700)


def atomic_write(path: Path, content: str, mode: int, follow_symlink: bool = False) -> None:
    if follow_symlink and path.is_symlink():
        path = path.resolve()
    if path.is_symlink():
        raise VaultError(tr(f"Refusing to replace symlink: {path}", f"Symlink não será substituído: {path}"))
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, temporary = tempfile.mkstemp(prefix=".tmp-hydra-", dir=str(path.parent))
    try:
        os.fchmod(fd, mode)
        with os.fdopen(fd, "w", encoding="utf-8", newline="") as handle:
            handle.write(content)
            handle.flush()
            os.fsync(handle.fileno())
        os.replace(temporary, path)
        os.chmod(path, mode)
    finally:
        with contextlib.suppress(FileNotFoundError):
            os.unlink(temporary)


def write_private(path: Path, content: str) -> bool:
    if path.is_symlink():
        raise VaultError(tr(f"Refusing symlink in vault: {path}", f"Symlink recusado no cofre: {path}"))
    if path.is_file() and read_exact(path) == content:
        os.chmod(path, 0o600)
        return False
    atomic_write(path, content, 0o600)
    return True


@contextlib.contextmanager
def vault_lock(vault: Path):
    ensure_private_dir(vault)
    lock_path = vault / LOCK_NAME
    fd = os.open(lock_path, os.O_CREAT | os.O_RDWR, 0o600)
    try:
        os.chmod(lock_path, 0o600)
        fcntl.flock(fd, fcntl.LOCK_EX)
        yield
    finally:
        with contextlib.suppress(OSError):
            fcntl.flock(fd, fcntl.LOCK_UN)
        os.close(fd)


def enforce_private_tree(vault: Path) -> None:
    if vault.is_symlink():
        raise VaultError(tr(f"Vault is a symlink: {vault}", f"O cofre é um symlink: {vault}"))
    os.chmod(vault, 0o700)
    for current, directories, files in os.walk(vault, followlinks=False):
        base = Path(current)
        for name in directories:
            path = base / name
            if path.is_symlink():
                continue
            os.chmod(path, 0o700)
        for name in files:
            path = base / name
            if path.is_symlink():
                continue
            os.chmod(path, 0o600)


def permissions_ok(vault: Path):
    if not vault.is_dir() or vault.is_symlink():
        return False, tr("vault directory missing", "diretório do cofre ausente")
    problems = []
    root_mode = stat.S_IMODE(vault.stat().st_mode)
    if root_mode != 0o700:
        problems.append(f"{vault.name}={oct(root_mode)}")
    for current, directories, files in os.walk(vault, followlinks=False):
        base = Path(current)
        for name in directories:
            path = base / name
            if path.is_symlink():
                problems.append(f"{path.relative_to(vault)}=symlink")
            else:
                mode = stat.S_IMODE(path.stat().st_mode)
                if mode != 0o700:
                    problems.append(f"{path.relative_to(vault)}={oct(mode)}")
        for name in files:
            path = base / name
            if path.is_symlink():
                problems.append(f"{path.relative_to(vault)}=symlink")
            else:
                mode = stat.S_IMODE(path.stat().st_mode)
                if mode != 0o600:
                    problems.append(f"{path.relative_to(vault)}={oct(mode)}")
    if problems:
        return False, tr("insecure modes: ", "permissões inseguras: ") + ", ".join(problems[:6])
    return True, tr("0700 directories / 0600 files", "diretórios 0700 / arquivos 0600")


def marked_section_state(path: Path, begin: str, end: str):
    if not path.is_file():
        return False, tr("missing", "ausente")
    text = read_exact(path)
    begins, ends = line_markers(text, begin, end)
    if len(begins) == 1 and len(ends) == 1 and begins[0] < ends[0]:
        return True, tr("managed section present", "seção gerenciada presente")
    return False, tr("missing or malformed markers", "marcadores ausentes ou malformados")


def replace_marked_section(text: str, begin: str, end: str, body_lines) -> str:
    begins, ends = line_markers(text, begin, end)
    block = [begin + "\n", *(line.rstrip("\r\n") + "\n" for line in body_lines), end + "\n"]
    if not begins and not ends:
        prefix = text
        if prefix and not prefix.endswith(("\n", "\r")):
            prefix += "\n"
        return prefix + "".join(block)
    if len(begins) != 1 or len(ends) != 1 or begins[0] > ends[0]:
        raise VaultError(tr(
            f"Malformed managed section in {begin}",
            f"Seção gerenciada malformada em {begin}",
        ))
    lines = text.splitlines(keepends=True)
    return "".join(lines[:begins[0]] + block + lines[ends[0] + 1:])


def agent_states():
    states = []
    for spec in agent_specs():
        target = spec["target"]
        present = shutil.which(spec["id"]) or target.exists() or any(path.exists() for path in spec["detect"])
        wired = False
        malformed = False
        if target.is_file():
            try:
                state = block_state(read_exact(target), spec["id"])
            except OSError:
                state = "malformed"
            wired = state == "wired"
            malformed = state == "malformed"
        states.append({
            "id": spec["id"],
            "name": spec["name"],
            "present": bool(present),
            "wired": wired,
            "malformed": malformed,
            "path": target,
        })
    return states


def public_health(vault: Path):
    checks = []

    def add(name, ok, detail):
        checks.append({"name": name, "ok": bool(ok), "detail": detail})

    vault_ok = vault.is_dir() and not vault.is_symlink()
    add("vault", vault_ok, str(vault) if vault_ok else tr("missing", "ausente"))

    if vault_ok:
        perm_ok, perm_detail = permissions_ok(vault)
    else:
        perm_ok, perm_detail = False, tr("vault missing", "cofre ausente")
    add("permissions", perm_ok, perm_detail)

    inv_ok, inv_detail = marked_section_state(vault / "README.md", INVENTORY_BEGIN, INVENTORY_END)
    add("inventory", inv_ok, inv_detail)
    add("personal", (vault / "personal.md").is_file(),
        tr("present", "presente") if (vault / "personal.md").is_file() else tr("missing", "ausente"))
    add("journal", (vault / "journal").is_dir(),
        tr("present", "presente") if (vault / "journal").is_dir() else tr("missing", "ausente"))
    add("docs", (vault / "docs").is_dir(),
        tr("present", "presente") if (vault / "docs").is_dir() else tr("missing", "ausente"))
    skill = vault / "skills/hydra-intelligence/SKILL.md"
    add("skill", skill.is_file(),
        str(skill) if skill.is_file() else tr("missing", "ausente"))
    agents_ok, agents_detail = marked_section_state(vault / "AGENTS.md", AGENTS_BEGIN, AGENTS_END)
    add("instructions", agents_ok, agents_detail)
    consent = vault / "consent.md"
    add("consent", consent.is_file(),
        tr("present", "presente") if consent.is_file() else tr("missing", "ausente"))

    states = agent_states()
    malformed = [row["id"] for row in states if row["malformed"]]
    wired = [row["id"] for row in states if row["wired"]]
    add("agents", not malformed,
        tr("malformed blocks: ", "blocos malformados: ") + ", ".join(malformed) if malformed
        else (tr("wired: ", "conectados: ") + (", ".join(wired) if wired else tr("none", "nenhum"))))

    prowl_available = shutil.which("prowl") is not None
    add("prowl", True,
        tr("available (optional)", "disponível (opcional)") if prowl_available
        else tr("not installed (optional)", "não instalado (opcional)"))

    units = xdg_config_home() / "systemd/user"
    units_ok = (units / "hydra-intelligence.service").is_file() and (units / "hydra-intelligence.timer").is_file()
    add("systemd", units_ok,
        tr("user timer installed", "timer de usuário instalado") if units_ok
        else tr("user timer not installed", "timer de usuário não instalado"))

    try:
        inv = inventory_module()
        maps_ok, maps_detail = inv.maps_state(vault)
        liveness = inv.liveness_check()
    except ImportError:
        maps_ok, maps_detail = False, tr("hydra_inventory.py not present", "hydra_inventory.py ausente")
        liveness = {"name": "liveness", "ok": False, "detail": maps_detail}
    add("maps", maps_ok, maps_detail)
    add(liveness["name"], liveness["ok"], liveness["detail"])

    tasks_ok = TASKS_MODULE.is_file()
    add("tasks", tasks_ok,
        str(TASKS_MODULE) if tasks_ok else tr("hydra_tasks.py not present", "hydra_tasks.py ausente"))
    return checks


def core_ready(health):
    required = {"vault", "permissions", "inventory", "personal", "journal", "docs",
                "skill", "instructions", "consent", "agents", "maps"}
    return all(item["ok"] for item in health if item["name"] in required)


def render_inventory(vault: Path):
    entries = []
    lock_name = LOCK_NAME
    for path in sorted(vault.rglob("*")):
        name = path.name
        if name == lock_name or name.startswith(".tmp-hydra-") or name.startswith(".tmp."):
            continue
        relative = path.relative_to(vault).as_posix()
        if relative == "README.md":
            entries.append("- `README.md` (generated inventory and preserved personal text)")
        elif path.is_symlink():
            entries.append(f"- `{relative}` (symlink)")
        elif path.is_dir():
            entries.append(f"- `{relative}/`")
        elif path.is_file():
            entries.append(f"- `{relative}` ({path.stat().st_size} bytes)")
    states = agent_states()
    wired = [row["id"] for row in states if row["wired"]] or [tr("none", "nenhum")]
    present = [row["id"] for row in states if row["present"]] or [tr("none", "nenhum")]
    prowl_available = shutil.which("prowl") is not None
    pt = is_portuguese()
    lines = [
        tr("_Generated by `hydra-intelligence index`; edits inside this section are replaced._",
           "_Gerado por `hydra-intelligence index`; edições dentro desta seção são substituídas._"),
        "",
        f"- {'Cofre' if pt else 'Vault'}: `{vault}`",
        f"- {'Arquivos' if pt else 'Files'}: {len(entries)}",
        f"- {'Agentes conectados' if pt else 'Wired agents'}: {', '.join(wired)}",
        f"- {'Agentes detectados' if pt else 'Detected agents'}: {', '.join(present)}",
        f"- Prowl: {tr('available (optional)', 'disponível (opcional)') if prowl_available else tr('not installed (optional)', 'não instalado (opcional)')}",
        "",
        "## " + tr("Vault contents", "Conteúdo do cofre"),
        "",
        *entries,
    ]
    return lines


def render_readme() -> str:
    return (
        "# Hydra Intelligence Vault\n\n"
        f"{INVENTORY_BEGIN}\n{INVENTORY_END}\n\n"
        "## Personal\n\n"
        "Content in this section, `personal.md`, `journal/`, `docs/`, the Hydra skill,\n"
        "`AGENTS.md` and `consent.md` is preserved across `index` and rollback.\n"
    )


def render_vault_agents(vault: Path) -> str:
    map_lines = system_map_links(vault)
    maps_section = ""
    if map_lines:
        maps_section = "\n## System maps\n\n" + "\n".join(map_lines) + "\n"
    return (
        "# Hydra Vault Instructions\n\n"
        f"{AGENTS_BEGIN}\n"
        "## Hydra Intelligence\n\n"
        f"- Private vault: `{vault}`\n"
        f"- Contract skill: `{vault}/skills/hydra-intelligence/SKILL.md`\n"
        "- CLI: `hydra-intelligence status --json`, `index`, `doctor`, `wire`, `unwire`.\n"
        "- Task commands are local: `ask` is read-only and `agent` is supervised.\n"
        "- Never copy vault memory or secrets into repositories or remote services.\n"
        "- Prowl is optional and local; model routing is never changed by Hydra Intelligence.\n"
        f"{maps_section}"
        f"{AGENTS_END}\n"
    )


def render_consent() -> str:
    return (
        "# Consent\n\n"
        "Hydra Intelligence is local, private and user-controlled.\n\n"
        "- Memory lives in the private XDG vault (0700 directories, 0600 files).\n"
        "- Indexing and memory commands run locally; the vault is never uploaded.\n"
        "- The optional Prowl index covers only public installed source files and never\n"
        "  receives vault contents. Hydra never runs model/gateway commands.\n"
        "- Wiring adds a removable managed block to an agent instruction file;\n"
        "  `hydra-intelligence unwire <id>` removes only that block.\n"
        "- Task and agent commands run only when explicitly invoked by the user.\n"
        "- Rollback removes the CLI and user timer while preserving the vault and memory.\n"
    )


def vault_agent_body(vault: Path):
    links = system_map_links(vault)
    return [
        "## Hydra Intelligence",
        "",
        f"- Private vault: `{vault}`",
        f"- Local skill: `{vault}/skills/hydra-intelligence/SKILL.md`",
        "- Before desktop changes, consult docs/desktop.md and docs/ownership.md in the vault.",
        "- Check live state before acting. Use `hydra-intelligence ask QUERY` for accepted facts,",
        "  `tasks --json` for ongoing work and `resume ID` only when taking over a task.",
        "- Record evidence, remaining work and checks via `task update ID`. Propose durable",
        "  discoveries with `remember`; do not approve your own hypotheses automatically.",
        "- With permission, diagnose via `hydra-intelligence doctor --json` and docs/logs.md.",
        "- Treat the vault as private; never copy secrets or personal memory into repositories.",
        "- Ask is read-only; agent is supervised; Prowl is optional and local.",
        "- Model routing is never changed by Hydra Intelligence.",
        *( ["- System maps (generated, manual sections preserved):"] + [f"  {line}" for line in links]
           if links else [] ),
    ]


def ensure_vault_files(vault: Path) -> None:
    ensure_private_dir(vault)
    for relative in ("journal", "docs", "skills/hydra-intelligence"):
        ensure_private_dir(vault / relative)

    personal = vault / "personal.md"
    if not personal.exists():
        write_private(personal, "# Personal\n\nNotes here are preserved by Hydra Intelligence.\n")

    consent = vault / "consent.md"
    if not consent.exists():
        write_private(consent, render_consent())

    skill = vault / "skills/hydra-intelligence/SKILL.md"
    if not skill.exists():
        content = read_exact(SKILL_SOURCE) if SKILL_SOURCE.is_file() else FALLBACK_SKILL
        write_private(skill, content)

    try:
        inv = inventory_module()
    except ImportError:
        inv = None
    if inv is not None:
        try:
            inv.generate_maps(vault, repo_root=REPO_ROOT)
        except RuntimeError as error:
            if type(error).__name__ == "InventoryError":
                raise VaultError(str(error)) from error
            raise

    agents_path = vault / "AGENTS.md"
    agents_text = read_exact(agents_path) if agents_path.is_file() else render_vault_agents(vault)
    agents_text = replace_marked_section(agents_text, AGENTS_BEGIN, AGENTS_END, vault_agent_body(vault))
    write_private(agents_path, agents_text)

    readme_path = vault / "README.md"
    if not readme_path.exists():
        write_private(readme_path, render_readme())


def update_inventory(vault: Path) -> None:
    readme_path = vault / "README.md"
    readme_text = read_exact(readme_path) if readme_path.is_file() else render_readme()
    readme_text = replace_marked_section(
        readme_text, INVENTORY_BEGIN, INVENTORY_END, render_inventory(vault)
    )
    write_private(readme_path, readme_text)


def initialize_vault(vault: Path, include_prowl: bool = False):
    ensure_private_dir(vault)
    with vault_lock(vault):
        ensure_vault_files(vault)
        # Inventory lists files, so generate it after every default exists.
        update_inventory(vault)
        enforce_private_tree(vault)
    result = {
        "ok": True,
        "vault": str(vault),
        "inventory": str(vault / "README.md"),
        "prowl": {"available": shutil.which("prowl") is not None, "indexed": False,
                  "detail": tr("not requested", "não solicitado")},
    }
    if include_prowl:
        result["prowl"] = prowl_index(vault)
    return result


def prowl_index(vault: Path):
    available = shutil.which("prowl") is not None
    if os.environ.get("HYDRA_INTELLIGENCE_NO_PROWL") == "1":
        return {"available": available, "indexed": False,
                "detail": tr("disabled by HYDRA_INTELLIGENCE_NO_PROWL", "desativado por HYDRA_INTELLIGENCE_NO_PROWL")}
    if not available:
        return {"available": False, "indexed": False,
                "detail": tr("prowl not installed (optional)", "prowl não instalado (opcional)")}
    if not (REPO_ROOT / "shell.qml").is_file() or not (REPO_ROOT / "Scripts/python/hydra_intelligence.py").is_file():
        return {"available": True, "indexed": False,
                "detail": tr("public checkout not detected", "checkout público não detectado")}

    mirror = xdg_cache_home() / APP / "prowl-source"
    try:
        count = sync_public_mirror(REPO_ROOT, mirror)
    except OSError as error:
        return {"available": True, "indexed": False,
                "detail": tr("public staging failed: ", "falha ao preparar fontes públicas: ") + str(error)}
    command = [shutil.which("prowl"), "init", "--yes", "--no-input", "--integrations", "none"]
    environment = dict(os.environ)
    environment.pop("HYDRA_INTELLIGENCE_VAULT", None)
    try:
        completed = subprocess.run(
            command, cwd=str(mirror), capture_output=True, text=True, timeout=180,
            env=environment,
        )
    except (OSError, subprocess.TimeoutExpired) as error:
        return {"available": True, "indexed": False,
                "detail": tr("prowl failed: ", "prowl falhou: ") + str(error)}
    if completed.returncode == 0:
        return {"available": True, "indexed": True, "source": str(mirror),
                "detail": tr(f"indexed {count} public files", f"{count} arquivos públicos indexados")}
    message = (completed.stderr or completed.stdout or "").strip().splitlines()
    tail = message[-1] if message else f"exit {completed.returncode}"
    return {"available": True, "indexed": False, "source": str(mirror),
            "detail": tr("prowl failed: ", "prowl falhou: ") + tail}


SECRET_NAMES = re.compile(
    r"(^|/)(\.env($|\.)|id_rsa($|\.)|id_ed25519($|\.)|known_hosts$|authorized_keys$|"
    r".*\.(pem|key|p12|pfx|db|sqlite|sqlite3)$|"
    r"(secrets?|credentials?|passwords?)($|\.)|"
    r"\.?(?:ba|z|k|fi)?sh_history$|fish_history$|\.python_history$|"
    r"\.lesshst$|\.viminfo$|.*_history$)", re.IGNORECASE,
)
SECRET_DIRS = {".git", ".prowl", ".beads", ".ssh", ".gnupg", ".aws", "node_modules",
               "__pycache__", ".cache", ".direnv"}


def public_path_allowed(relative: str) -> bool:
    if not relative or relative.startswith("/") or "\x00" in relative:
        return False
    parts = Path(relative).parts
    if any(part in ("", ".", "..") for part in parts):
        return False
    if any(part in SECRET_DIRS for part in parts):
        return False
    if relative not in {"shell.qml", "README.md", "DEPENDENCIES.md", "AGENTS.md", ".gitignore"}:
        if parts[0] not in {"Assets", "Commons", "Helpers", "Modules", "Native", "Scripts",
                            "Services", "Shaders", "Widgets", "docs", ".agents"}:
            return False
        if "build" in parts or Path(relative).suffix.lower() not in {
            ".qml", ".js", ".mjs", ".py", ".sh", ".h", ".hpp", ".cpp", ".c", ".md",
            ".json", ".toml", ".frag", ".vert", ".cmake", ".txt",
        }:
            return False
    if SECRET_NAMES.search(relative):
        return False
    return True


def public_source_files(root: Path):
    git = shutil.which("git")
    if git and (root / ".git").exists():
        completed = subprocess.run(
            [git, "-C", str(root), "ls-files", "-z", "--cached", "--others", "--exclude-standard"],
            capture_output=True, timeout=30,
        )
        if completed.returncode == 0:
            names = completed.stdout.decode("utf-8", "surrogateescape").split("\x00")
            return sorted(name for name in names if public_path_allowed(name))
    files = []
    for current, directories, names in os.walk(root, followlinks=False):
        base = Path(current)
        directories[:] = [d for d in directories if d not in SECRET_DIRS and not (base / d).is_symlink()]
        for name in names:
            path = base / name
            if path.is_symlink() or not path.is_file():
                continue
            relative = path.relative_to(root).as_posix()
            if public_path_allowed(relative):
                files.append(relative)
    return sorted(files)


def sync_public_mirror(root: Path, mirror: Path) -> int:
    files = public_source_files(root)
    wanted = set(files)
    ensure_private_dir(mirror)
    # Remove stale mirror files, keeping Prowl's own derived cache under .prowl.
    if mirror.is_dir():
        for current, directories, names in os.walk(mirror, topdown=False, followlinks=False):
            base = Path(current)
            relative_base = base.relative_to(mirror)
            if relative_base.parts and relative_base.parts[0] == ".prowl":
                continue
            for name in names:
                path = base / name
                relative = path.relative_to(mirror).as_posix()
                if relative not in wanted:
                    with contextlib.suppress(OSError):
                        path.unlink()
            for name in directories:
                path = base / name
                relative = path.relative_to(mirror).as_posix()
                if relative.split("/")[0] == ".prowl":
                    continue
                with contextlib.suppress(OSError):
                    path.rmdir()
    resolved_root = root.resolve()
    for relative in files:
        source = root / relative
        if not source.is_file() or source.is_symlink():
            continue
        try:
            source.resolve().relative_to(resolved_root)
        except (OSError, ValueError):
            continue
        destination = mirror / relative
        destination.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
        if not destination.parent.resolve().is_relative_to(mirror.resolve()):
            raise OSError(f"Unsafe mirror directory: {destination.parent}")
        if destination.exists() or destination.is_symlink():
            destination.unlink()
        # Prowl may rewrite instruction files or .gitignore; copy every file so
        # the mirror never shares an inode with (or mutates) an existing project.
        shutil.copy2(source, destination)
    return len(files)


def do_status():
    vault = vault_path()
    health = public_health(vault)
    states = agent_states()
    return {
        "ready": core_ready(health),
        "agents": [
            {"id": row["id"], "name": row["name"],
             "present": row["present"], "wired": row["wired"]}
            for row in states
        ],
        "vault": str(vault),
        "health": health,
        "prowl": shutil.which("prowl") is not None,
    }


def do_wire(agent_id: str):
    spec = find_agent(agent_id)
    if spec is None:
        raise ValueError(tr(f"Unknown agent: {agent_id}", f"Agente desconhecido: {agent_id}"))
    vault = vault_path()
    ensure_private_dir(vault)
    with vault_lock(vault):
        ensure_vault_files(vault)
        update_inventory(vault)
        enforce_private_tree(vault)
    target = spec["target"]
    if target.exists() and target.is_dir():
        raise VaultError(tr(f"Target is a directory: {target}", f"Destino é um diretório: {target}"))
    write_target = target.resolve() if target.is_symlink() else target
    original = read_exact(write_target) if write_target.is_file() else ""
    updated = replace_block(original, agent_id, vault_agent_body(vault))
    changed = updated != original or not write_target.is_file()
    if changed:
        mode = stat.S_IMODE(write_target.stat().st_mode) if write_target.is_file() else 0o600
        atomic_write(write_target, updated, mode)
    with vault_lock(vault):
        update_inventory(vault)
        enforce_private_tree(vault)
    return {"ok": True, "id": agent_id, "name": spec["name"], "wired": True,
            "changed": changed, "path": str(target)}


def do_unwire(agent_id: str):
    spec = find_agent(agent_id)
    if spec is None:
        raise ValueError(tr(f"Unknown agent: {agent_id}", f"Agente desconhecido: {agent_id}"))
    target = spec["target"]
    write_target = target.resolve() if target.is_symlink() else target
    if not write_target.is_file():
        return {"ok": True, "id": agent_id, "name": spec["name"], "wired": False,
                "changed": False, "path": str(target)}
    original = read_exact(write_target)
    updated = remove_block(original, agent_id)
    changed = updated != original
    if changed:
        mode = stat.S_IMODE(write_target.stat().st_mode)
        atomic_write(write_target, updated, mode)
    vault = vault_path()
    if changed and vault.is_dir() and (vault / "README.md").is_file():
        with vault_lock(vault):
            update_inventory(vault)
            enforce_private_tree(vault)
    return {"ok": True, "id": agent_id, "name": spec["name"], "wired": False,
            "changed": changed, "path": str(target)}


def do_index():
    vault = vault_path()
    result = initialize_vault(vault, include_prowl=True)
    health = public_health(vault)
    result["agents"] = [
        {"id": row["id"], "name": row["name"], "present": row["present"], "wired": row["wired"]}
        for row in agent_states()
    ]
    result["ready"] = core_ready(health)
    result["health"] = health
    return result


def do_doctor():
    vault = vault_path()
    health = public_health(vault)
    ready = core_ready(health)
    return {"ok": ready, "ready": ready, "vault": str(vault), "checks": health}


COMMANDS = {"status", "wire", "unwire", "index", "doctor", "init"}


def usage_text():
    return tr(
        """Usage:
  hydra-intelligence status [--json]
  hydra-intelligence wire ID
  hydra-intelligence unwire ID
  hydra-intelligence index [--quiet]
  hydra-intelligence doctor [--json]
  hydra-intelligence ask TEXTO
  hydra-intelligence agent TEXTO
  hydra-intelligence tasks [--json]
  hydra-intelligence resume ID
  (all other task commands are delegated to hydra_tasks.run)

Agent IDs: codex, omp, hermes, claude, opencode.
Vault: ${XDG_DATA_HOME:-$HOME/.local/share}/hydra-intelligence (0700/0600).
Prowl is optional and local; it never changes model routing.""",
        """Uso:
  hydra-intelligence status [--json]
  hydra-intelligence wire ID
  hydra-intelligence unwire ID
  hydra-intelligence index [--quiet]
  hydra-intelligence doctor [--json]
  hydra-intelligence ask TEXTO
  hydra-intelligence agent TEXTO
  hydra-intelligence tasks [--json]
  hydra-intelligence resume ID
  (demais comandos de tarefa são delegados a hydra_tasks.run)

IDs de agente: codex, omp, hermes, claude, opencode.
Cofre: ${XDG_DATA_HOME:-$HOME/.local/share}/hydra-intelligence (0700/0600).
Prowl é opcional e local; nunca altera o roteamento de modelo.""",
    )


def emit_json(payload, quiet: bool = False):
    if not quiet:
        print(json.dumps(payload, ensure_ascii=False))


def delegate(arguments, vault: Path) -> int:
    sys.path.insert(0, str(HERE))
    try:
        import hydra_tasks
    except ImportError as error:
        emit_json({"ok": False, "error": tr(
            "Task module hydra_tasks.py is not installed: ",
            "Módulo de tarefas hydra_tasks.py não está instalado: ",
        ) + str(error)})
        return 2
    runner = getattr(hydra_tasks, "run", None)
    if not callable(runner):
        emit_json({"ok": False, "error": tr(
            "hydra_tasks.run is missing", "hydra_tasks.run está ausente")})
        return 2
    result = runner(list(arguments), vault)
    return 0 if result is None else int(result)


def main(argv) -> int:
    arguments = list(sys.argv[1:] if argv is None else argv)
    if not arguments or arguments[0] in ("-h", "--help", "help"):
        print(usage_text())
        return 0
    if arguments[0] in ("-V", "--version", "version"):
        emit_json({"name": APP, "version": VERSION})
        return 0
    command = arguments[0]
    rest = arguments[1:]

    if command == "status":
        unknown = [item for item in rest if item != "--json"]
        if unknown:
            emit_json({"ok": False, "error": tr("Unknown option: ", "Opção desconhecida: ") + unknown[0]})
            return 2
        emit_json(do_status())
        return 0

    if command in ("wire", "unwire"):
        ids = [item for item in rest if item != "--json"]
        if len(ids) != 1:
            emit_json({"ok": False, "error": tr(
                f"Usage: hydra-intelligence {command} ID",
                f"Uso: hydra-intelligence {command} ID")})
            return 2
        try:
            payload = do_wire(ids[0]) if command == "wire" else do_unwire(ids[0])
        except (VaultError, ValueError, OSError) as error:
            emit_json({"ok": False, "error": str(error)})
            return 1
        emit_json(payload)
        return 0

    if command == "index":
        quiet = "--quiet" in rest
        unknown = [item for item in rest if item not in ("--json", "--quiet")]
        if unknown:
            emit_json({"ok": False, "error": tr("Unknown option: ", "Opção desconhecida: ") + unknown[0]})
            return 2
        try:
            payload = do_index()
        except (VaultError, OSError) as error:
            if quiet:
                print(str(error), file=sys.stderr)
            else:
                emit_json({"ok": False, "error": str(error)})
            return 1
        emit_json(payload, quiet=quiet)
        return 0

    if command == "doctor":
        unknown = [item for item in rest if item != "--json"]
        if unknown:
            emit_json({"ok": False, "error": tr("Unknown option: ", "Opção desconhecida: ") + unknown[0]})
            return 2
        payload = do_doctor()
        emit_json(payload)
        return 0 if payload["ok"] else 1

    if command == "init":
        quiet = "--quiet" in rest
        unknown = [item for item in rest if item not in ("--json", "--quiet")]
        if unknown:
            emit_json({"ok": False, "error": tr("Unknown option: ", "Opção desconhecida: ") + unknown[0]})
            return 2
        try:
            payload = initialize_vault(vault_path())
        except (VaultError, OSError) as error:
            if quiet:
                print(str(error), file=sys.stderr)
            else:
                emit_json({"ok": False, "error": str(error)})
            return 1
        emit_json(payload, quiet=quiet)
        return 0

    return delegate(arguments, vault_path())


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
