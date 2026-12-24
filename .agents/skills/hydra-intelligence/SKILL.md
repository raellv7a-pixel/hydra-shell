---
name: hydra-intelligence
description: Local private Hydra vault, agent wiring, health checks, optional Prowl indexing and the delegation contract for task commands. Use when operating or extending hydra-intelligence, hydra-intelligence.sh, or its QML/Python integration.
---

# Hydra Intelligence

Hydra Intelligence is a local, user-owned memory layer for Hydra Shell. It uses
only the Python standard library, keeps memory in a private XDG Markdown vault,
wires agents through reversible managed blocks, and delegates task execution to
the adjacent `hydra_tasks.py` module.

## Files and commands

- Implementation: `Scripts/python/hydra_intelligence.py`
- Install/rollback script: `Scripts/bash/hydra-intelligence.sh`
- Installed CLI: `~/.local/bin/hydra-intelligence` (wrapper around the checkout)
- QML invocation: `python3 <Quickshell.shellDir>/Scripts/python/hydra_intelligence.py`
- Delegated task module (separate owner): `Scripts/python/hydra_tasks.py`
- Vault: `${XDG_DATA_HOME:-$HOME/.local/share}/hydra-intelligence`
  (override for isolated tests with `HYDRA_INTELLIGENCE_VAULT`)

The vault is private: directories are `0700`, files are `0600`. Its layout is:

- `README.md` — contains the generated inventory between
  `<!-- hydra-intelligence:inventory:begin -->` and
  `<!-- hydra-intelligence:inventory:end -->`; text outside the markers is
  preserved.
- `personal.md` — personal notes, never rewritten.
- `journal/` — diary entries, never rewritten.
- `docs/` — documents, never rewritten.
- `skills/hydra-intelligence/SKILL.md` — copy of this contract, preserved if
  the user edits it.
- `AGENTS.md` — instructions with one managed marker section; text outside is
  preserved.
- `consent.md` — local-only consent terms, preserved if edited.

`index` regenerates only the managed inventory and AGENTS instruction sections,
creates missing defaults, restores private permissions, and regenerates the
optional local Prowl index. It never overwrites personal, journal, docs, skill,
consent, or user text outside managed markers. Rollback removes installed CLI
and user units while leaving the vault intact.

## CLI contract

All own-command output is JSON on stdout (the `--json` flag is accepted):

```text
hydra-intelligence status --json
  -> {"ready": bool,
      "agents": [{"id", "name", "present", "wired"}],
      "vault": string,
      "health": [{"name", "ok", "detail"}],
      "prowl": bool}
hydra-intelligence wire ID
hydra-intelligence unwire ID
hydra-intelligence index [--quiet]
hydra-intelligence doctor
hydra-intelligence ask TEXTO
hydra-intelligence agent TEXTO
hydra-intelligence tasks --json
hydra-intelligence resume ID
```

Agent IDs and instruction targets:

| ID | Name | Target |
|---|---|---|
| `codex` | Codex | `~/.codex/AGENTS.md` |
| `omp` | OMP | `~/.omp/agent/AGENTS.md` |
| `hermes` | Hermes | `~/.hermes/memories/MEMORY.md` |
| `claude` | Claude | `~/.claude/CLAUDE.md` |
| `opencode` | OpenCode | `${XDG_CONFIG_HOME:-~/.config}/opencode/AGENTS.md` |

`present` is detected dynamically from the agent config directory or target
file, so agents installed after setup appear without reinstalling. `wire` is
idempotent and inserts or replaces only this block:

```markdown
<!-- hydra-intelligence:begin id=<id> -->
...
<!-- hydra-intelligence:end id=<id> -->
```

`unwire` removes only that block, preserving the rest of the file byte for byte.
Malformed or duplicate markers are reported instead of overwritten.

### Delegation to `hydra_tasks.py`

Every command other than `status`, `wire`, `unwire`, `index`, `doctor`, and
internal `init` is delegated exactly as:

```python
import hydra_tasks
code = hydra_tasks.run(sys.argv[1:], vault_path)  # vault_path is pathlib.Path
```

This includes `tasks --json`, `resume`, `ask`, `agent`, `chat`, `remember`,
`accept`, `task`, and future task commands. `ask` is read-only and `agent` is
supervised by the task module; this module does not intercept their output.
Exit codes from `hydra_tasks.run` are returned unchanged.

## Installation, timer and optional Prowl

`Scripts/bash/install.sh` calls, as the user inside the checkout:

```sh
bash Scripts/bash/hydra-intelligence.sh install
```

Installation is idempotent, never uses sudo, initializes the vault without
overwriting existing memory, installs `~/.local/bin/hydra-intelligence`, writes
`hydra-intelligence.service` and `hydra-intelligence.timer` under
`${XDG_CONFIG_HOME:-~/.config}/systemd/user/`, and enables the timer when a
user systemd manager is available. The timer regenerates the vault inventory
and optional Prowl index. Set `HYDRA_INTELLIGENCE_NO_SYSTEMD=1` for isolated
install tests. A failed install restores the previous CLI/unit files and never
deletes the vault. `bash Scripts/bash/hydra-intelligence.sh rollback` disables
the timer, removes the wrapper and unit files, and preserves all vault memory.

Prowl is optional. When the `prowl` executable exists, `index` creates a
private staging mirror under `${XDG_CACHE_HOME:-~/.cache}/hydra-intelligence/prowl-source`
containing only public installed source files: tracked files when the checkout
is a Git repository, otherwise a filtered source walk. Secret-like paths
(`.env*`, private keys, credential/secret files, databases) and the vault are
never included. Prowl runs with `init --yes --no-input --integrations none` in
that mirror; Hydra never runs model/gateway commands or changes model routing.
Set `HYDRA_INTELLIGENCE_NO_PROWL=1` to skip the optional index.

## Isolated tests

```sh
python3 -m unittest Scripts.python.tests.test_hydra_intelligence -v
```

Tests use temporary HOME/XDG directories, never touch the host vault, and cover
permissions, preservation, wire/unwire reversibility, rollback, optional Prowl
staging and the `hydra_tasks.run(argv, vault)` delegation contract.

---

# Hidra Intelligence (pt-BR)

Hydra Intelligence é uma camada de memória local e privada do Hydra Shell.
Usa apenas a biblioteca padrão do Python, guarda memória em um cofre Markdown
XDG privado (`0700` em diretórios e `0600` em arquivos), conecta agentes por
blocos reversíveis e delega tarefas ao módulo adjacente `hydra_tasks.py`.

- Instalação: `bash Scripts/bash/hydra-intelligence.sh install` (usuário, sem
  sudo). O script cria `~/.local/bin/hydra-intelligence`, unidades systemd de
  usuário e o temporizador de regeneração automática.
- Rollback: `bash Scripts/bash/hydra-intelligence.sh rollback` remove CLI e
  unidades, preservando todo o cofre e a memória.
- Cofre: `${XDG_DATA_HOME:-$HOME/.local/share}/hydra-intelligence`, com
  `README.md` (inventário gerado apenas entre os marcadores
  `hydra-intelligence:inventory`), `personal.md`, `journal/`, `docs/`,
  `skills/hydra-intelligence/SKILL.md`, `AGENTS.md` e `consent.md`. Conteúdo
  fora dos marcadores e arquivos pessoais nunca são sobrescritos.
- Comandos JSON: `status --json` retorna `ready`, `agents` (`id`,`name`,
  `present`,`wired`), `vault`, `health` (`name`,`ok`,`detail`) e `prowl`;
  `wire ID`, `unwire ID`, `index`, `doctor`. `tasks --json`, `resume`, `ask`
  (somente leitura) e `agent` (supervisionado) são delegados a
  `hydra_tasks.run(sys.argv[1:], vault)` com `vault` do tipo `pathlib.Path`.
- IDs de agente: `codex`, `omp`, `hermes`, `claude`, `opencode`. A presença é
  detectada depois da instalação; `wire` é idempotente e `unwire` remove apenas
  o bloco `<!-- hydra-intelligence:begin id=... -->` ... `end`, preservando o
  resto do arquivo.
- Prowl é opcional e local. `index` monta um espelho privado apenas com fontes
  públicas instaladas (sem cofre nem caminhos de segredos) e executa
  `prowl init --yes --no-input --integrations none`; nunca troca o modelo.
- Testes isolados: `python3 -m unittest Scripts.python.tests.test_hydra_intelligence -v`.
