#!/usr/bin/env python3
"""Safely edit Hydra-provisioned [general].autostart in master config.toml."""
import copy
import fcntl
import hashlib
import json
import re
import subprocess
import sys
import tomllib

import umbriel_config
import umbriel_includes
from umbriel_keybinds import atomic, is_hydra_autostart, hydra_autostart_command


HYDRA_MATCH = 'qs -c hydra-shell'
CONTROL = re.compile(r'[\x00-\x08\x0a-\x1f\x7f]')
MAX_COMMANDS = 512
MAX_COMMAND_LENGTH = 4096


def _revision(text, exists, sources):
    payload = json.dumps({
        'master': text,
        'exists': exists,
        'includes': [
            (str(path), hashlib.sha256(content.encode('utf-8')).hexdigest())
            for path, content in sorted(sources.items())
        ],
    }, ensure_ascii=False, sort_keys=True)
    return hashlib.sha256(payload.encode('utf-8')).hexdigest()


def _scan(text):
    """Find the exact general.autostart assignment span without rewriting TOML."""
    section = ()
    assignment = None
    for start, end, statement in umbriel_config.statements(text):
        stripped = statement.strip()
        if not stripped or stripped.startswith('#'):
            continue
        if stripped.startswith('['):
            path = umbriel_includes._header_path(statement)
            if path is None:
                section = ('<invalid>',)
                continue
            section = path
            continue
        info = umbriel_includes._assignment_info(text, start, end, statement, section)
        if info is None or info['path'] != ('general', 'autostart'):
            continue
        assignment = info
    return assignment


def _ownership_snapshot(directory, text):
    import umbriel_studio
    try:
        _, info, sources = umbriel_studio.studio_ownership(text, directory, owned=None)
    except (ValueError, OSError):
        return 'unverified include ownership', {}
    sources.pop((directory / 'config.toml').resolve(), None)
    label = info['leaves'].get(('general', 'autostart'), '')
    return label.removeprefix('config.toml, ') if label != 'config.toml' else '', sources


def _read_state(directory, master):
    umbriel_includes._refuse_symlink(master)
    exists = master.exists()
    text = umbriel_includes._read_preserved(master) if exists else ''
    data = umbriel_includes._parse(text)
    general = data.get('general')
    commands = []
    provisioned = False
    unsupported = ''
    if isinstance(general, dict) and 'autostart' in general:
        raw = general['autostart']
        if isinstance(raw, list) and all(isinstance(item, str) for item in raw):
            commands = list(raw)
            provisioned = any(is_hydra_autostart(item) for item in commands)
        else:
            unsupported = '[general].autostart must be a string array'
    elif 'general' in data and not isinstance(general, dict):
        unsupported = '[general] must be a table'
    protected = [item for item in commands if is_hydra_autostart(item)]
    assignment = _scan(text)
    external, sources = _ownership_snapshot(directory, text)
    if provisioned:
        if assignment is None or not assignment['is_array']:
            unsupported = 'general.autostart'
        elif external:
            unsupported = 'general.autostart is also defined by ' + external
        else:
            try:
                _check_commands(commands)
            except ValueError as error:
                unsupported = str(error)
    editable = provisioned and unsupported == ''
    revision = _revision(text, exists, sources)
    state = {
        'revision': revision,
        'configDir': str(directory),
        'masterFile': str(master),
        'commands': list(commands),
        'protected': list(protected),
        'provisioned': provisioned,
        'editable': editable,
        'unsupportedReason': unsupported,
    }
    context = {
        'text': text,
        'exists': exists,
        'data': data,
        'assignment': assignment,
        'commands': commands,
        'protected': protected,
        'provisioned': provisioned,
        'editable': editable,
        'unsupportedReason': unsupported,
        'revision': revision,
    }
    return state, context


def current():
    directory = umbriel_config.config_dir()
    return _read_state(directory, directory / 'config.toml')[0]


def _check_commands(commands):
    if not isinstance(commands, list) or any(not isinstance(item, str) for item in commands):
        raise ValueError('[general].autostart must be a string array')
    if len(commands) > MAX_COMMANDS:
        raise ValueError('Too many autostart commands (limit ' + str(MAX_COMMANDS) + ')')
    seen = set()
    for raw in commands:
        if raw == '':
            raise ValueError('Autostart command must not be empty')
        if raw != raw.strip():
            raise ValueError('Autostart command must not start or end with whitespace')
        if len(raw) > MAX_COMMAND_LENGTH:
            raise ValueError('Autostart command is too long')
        if CONTROL.search(raw):
            raise ValueError('Autostart command contains line breaks or control characters')
        if raw in seen:
            raise ValueError('Duplicate autostart command: ' + raw)
        seen.add(raw)


def _check_provisioned(commands, protected):
    if not protected:
        raise ValueError('Master autostart is not Hydra-provisioned; no safe master edit is available')
    for entry in protected:
        if entry not in commands:
            raise ValueError('The Hydra startup entry must be preserved: ' + entry)
    allowed = set(protected)
    for entry in commands:
        if is_hydra_autostart(entry) and entry not in allowed:
            raise ValueError('Hydra startup entries cannot be added or changed here: ' + entry)


def _render_master(text, data, assignment, commands, newline):
    if assignment is None or not assignment['is_array']:
        raise ValueError('Cannot safely edit general.autostart in its current TOML form')
    old_value = text[assignment['value_start']:assignment['value_end']]
    replacement = umbriel_includes._format_array(commands, old_value, newline)
    candidate = text[:assignment['value_start']] + replacement + text[assignment['value_end']:]
    expected = copy.deepcopy(data)
    expected.setdefault('general', {})['autostart'] = list(commands)
    try:
        parsed = tomllib.loads(candidate)
    except tomllib.TOMLDecodeError as error:
        raise ValueError('Generated config.toml is invalid: ' + str(error))
    if parsed != expected:
        raise ValueError('Cannot preserve this Umbriel autostart structure safely')
    return candidate


def _apply_locked(directory, master, commands, expected_revision, reload):
    state, context = _read_state(directory, master)
    if expected_revision is not None and expected_revision != context['revision']:
        raise ValueError('Umbriel configuration changed since it was read; reload and try again')
    if not context['provisioned']:
        raise ValueError('Master autostart is not Hydra-provisioned; no safe master edit is available')
    if not context['editable']:
        raise ValueError('Unsupported autostart syntax in config.toml: ' + context['unsupportedReason'])
    _check_commands(commands)
    _check_provisioned(commands, context['protected'])
    if commands == context['commands']:
        return state
    old_text = context['text']
    old_exists = context['exists']
    newline = '\r\n' if '\r\n' in old_text else '\n'
    candidate = _render_master(old_text, context['data'], context['assignment'], commands, newline)
    if candidate == old_text:
        return state
    umbriel_includes._validate_native(candidate, directory, master)
    latest, _ = _read_state(directory, master)
    if not latest['editable'] or latest['revision'] != context['revision']:
        raise ValueError('Umbriel configuration changed during validation; reload and try again')
    atomic(master, candidate)
    if reload:
        failure = umbriel_includes._reload_config()
        if failure:
            current = umbriel_includes._read_preserved(master) if master.exists() else None
            if current != candidate:
                raise ValueError(failure + '; config.toml changed externally, leaving it untouched')
            try:
                if old_exists:
                    atomic(master, old_text)
                else:
                    master.unlink(missing_ok=True)
            except OSError as error:
                raise ValueError(failure + '; failed to restore previous config.toml: ' + str(error))
            raise ValueError(failure)
    return _read_state(directory, master)[0]


def apply(commands, expected_revision=None, *, reload=True):
    directory = umbriel_config.config_dir()
    master = directory / 'config.toml'
    umbriel_includes._refuse_symlink(master)
    directory.mkdir(parents=True, exist_ok=True)
    hydra = directory / 'hydra'
    umbriel_includes._refuse_symlink(hydra, 'Umbriel hydra directory')
    hydra.mkdir(parents=True, exist_ok=True)
    lock_path = hydra / '.config.lock'
    umbriel_includes._refuse_symlink(lock_path, 'Umbriel lock')
    with lock_path.open('a') as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        return _apply_locked(directory, master, commands, expected_revision, reload)


def main():
    command = sys.argv[1] if len(sys.argv) > 1 else 'state'
    if command == 'state':
        print(json.dumps(current(), ensure_ascii=False))
    elif command == 'apply':
        if len(sys.argv) < 4:
            raise ValueError('Usage: umbriel_autostart.py apply <json|-> <revision>')
        payload = json.loads(sys.stdin.readline() if sys.argv[2] == '-' else sys.argv[2])
        if isinstance(payload, list):
            commands = payload
        elif isinstance(payload, dict):
            unknown = sorted(set(payload) - {'commands'})
            if unknown:
                raise ValueError('Unexpected autostart payload fields: ' + ', '.join(unknown))
            commands = payload.get('commands')
            if commands is None:
                raise ValueError('Autostart payload requires commands')
        else:
            raise ValueError('Autostart payload must be an object')
        result = apply(commands, sys.argv[3])
        print(json.dumps(result, ensure_ascii=False))
    else:
        raise ValueError('Unknown command: ' + command)


if __name__ == '__main__':
    try:
        main()
    except (ValueError, OSError, subprocess.SubprocessError,
            tomllib.TOMLDecodeError, json.JSONDecodeError) as error:
        print(str(error), file=sys.stderr)
        raise SystemExit(1)
