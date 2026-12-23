#!/usr/bin/env python3
"""Safely edit Umbriel master include lists without rewriting unrelated config."""
import copy
import fcntl
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import tomllib

import umbriel_config
from umbriel_keybinds import atomic


TARGETS = (('include', 'files'), ('include', 'optional', 'files'))
MAX_ENTRIES = 512
MAX_PATH_LENGTH = 4096
VALIDATE_TIMEOUT = 20
RELOAD_TIMEOUT = 15


def _refuse_symlink(path, label='Umbriel configuration'):
    if path.is_symlink():
        raise ValueError('Refusing to edit a symlinked ' + label)


def _read_preserved(path):
    with path.open('r', encoding='utf-8', newline='') as stream:
        return stream.read()


def _parse(text):
    try:
        data = tomllib.loads(text)
    except tomllib.TOMLDecodeError as error:
        raise ValueError('Umbriel config.toml is not valid TOML: ' + str(error))
    if not isinstance(data, dict):
        raise ValueError('Umbriel config.toml must be a table')
    return data


def _include_state(data):
    include = data.get('include', {})
    if not isinstance(include, dict):
        raise ValueError('Umbriel include must be a table')
    required_present = 'files' in include
    required = include.get('files', [])
    if not isinstance(required, list) or any(not isinstance(item, str) for item in required):
        raise ValueError('Umbriel include.files must be a string array')
    optional_table = include.get('optional', {})
    if not isinstance(optional_table, dict):
        raise ValueError('Umbriel include.optional must be a table')
    optional_present = 'files' in optional_table
    optional = optional_table.get('files', [])
    if not isinstance(optional, list) or any(not isinstance(item, str) for item in optional):
        raise ValueError('Umbriel include.optional.files must be a string array')
    return {
        'required': list(required),
        'optional': list(optional),
        'requiredPresent': required_present,
        'optionalPresent': optional_present,
        'includePresent': 'include' in data,
        'optionalTablePresent': 'optional' in include,
    }


def _include_path(entry, directory):
    return directory / os.path.expandvars(os.path.expanduser(entry))


def _resolved(entry, directory):
    target = _include_path(entry, directory)
    try:
        return target.resolve(strict=False)
    except OSError:
        return Path(os.path.abspath(str(target)))


def _is_managed(entry, directory, target=None):
    # Protect both Hydra's include names and aliases to Hydra-owned files.
    root = directory / 'hydra'
    lexical = Path(os.path.abspath(_include_path(entry, directory)))
    if lexical.is_relative_to(root):
        return True
    return (target or _resolved(entry, directory)).is_relative_to(root.resolve())


def _header_path(statement):
    try:
        probe = tomllib.loads(statement + '\n__hydra_probe__ = 0\n')
    except tomllib.TOMLDecodeError:
        return None
    path = []
    node = probe
    while isinstance(node, dict) and '__hydra_probe__' not in node:
        key = next(iter(node))
        path.append(str(key))
        node = node[key]
    return tuple(path) if path else None


def _find_key_equals(statement):
    i = 0
    size = len(statement)
    quote = None
    while i < size:
        char = statement[i]
        if quote:
            if quote == '"' and char == '\\':
                i += 2
                continue
            if char == quote:
                quote = None
            i += 1
            continue
        if char in ('"', "'"):
            quote = char
            i += 1
            continue
        if char == '#':
            return -1
        if char == '=':
            return i
        if char in '\r\n':
            return -1
        i += 1
    return -1


def _parse_key_path(key_text, section):
    try:
        parsed = tomllib.loads(key_text.strip() + ' = 0')
    except tomllib.TOMLDecodeError:
        return None
    parts = []
    node = parsed
    while isinstance(node, dict) and len(node) == 1:
        key = next(iter(node))
        parts.append(str(key))
        node = node[key]
    if not isinstance(node, int):
        return None
    return section + tuple(parts)


def _scan_array_end(text, start):
    i = start
    size = len(text)
    depth = 0
    while i < size:
        if text.startswith('"""', i) or text.startswith("'''", i):
            delimiter = text[i:i + 3]
            i += 3
            while i < size:
                if delimiter == '"""' and text[i] == '\\':
                    i += 2
                    continue
                if text.startswith(delimiter, i):
                    i += 3
                    break
                i += 1
            continue
        char = text[i]
        if char in ('"', "'"):
            quote = char
            i += 1
            while i < size:
                if quote == '"' and text[i] == '\\':
                    i += 2
                    continue
                if text[i] == quote:
                    i += 1
                    break
                i += 1
            continue
        if char == '#':
            end = text.find('\n', i)
            i = size if end < 0 else end
            continue
        if char == '[':
            depth += 1
        elif char == ']':
            depth -= 1
            if depth == 0:
                return i + 1
        i += 1
    return None


def _scan_scalar_end(statement, start):
    i = start
    size = len(statement)
    if statement.startswith('"""', i) or statement.startswith("'''", i):
        delimiter = statement[i:i + 3]
        i += 3
        while i < size:
            if delimiter == '"""' and statement[i] == '\\':
                i += 2
                continue
            if statement.startswith(delimiter, i):
                return i + 3
            i += 1
        return size
    if statement[i] in ('"', "'"):
        quote = statement[i]
        i += 1
        while i < size:
            if quote == '"' and statement[i] == '\\':
                i += 2
                continue
            if statement[i] == quote:
                return i + 1
            if statement[i] == '\n':
                return i
            i += 1
        return size
    while i < size and statement[i] not in '\r\n#':
        i += 1
    while i > start and statement[i - 1] in ' \t':
        i -= 1
    return i


def _assignment_info(text, start, end, statement, section):
    equals = _find_key_equals(statement)
    if equals < 0:
        return None
    path = _parse_key_path(statement[:equals], section)
    if path is None:
        return None
    i = equals + 1
    size = len(statement)
    while i < size and statement[i] in ' \t\r\n':
        i += 1
    if i >= size or statement[i] == '#':
        return None
    value_start = i
    if statement[i] == '[':
        array_end = _scan_array_end(statement, i)
        if array_end is None:
            return None
        value_end = array_end
        is_array = True
    else:
        value_end = _scan_scalar_end(statement, i)
        is_array = False
    return {
        'path': path,
        'is_array': is_array,
        'value_start': start + value_start,
        'value_end': start + value_end,
        'raw': statement[value_start:value_end],
        'statement_start': start,
        'statement_end': end,
    }


def _scan(text):
    section = ()
    sections = []
    assignments = {}
    root_include_assignment = False
    for start, end, statement in umbriel_config.statements(text):
        stripped = statement.strip()
        if not stripped or stripped.startswith('#'):
            continue
        if stripped.startswith('['):
            path = _header_path(statement)
            if path is None:
                section = ('<invalid>',)
                continue
            section = path
            sections.append({'path': path, 'insert': end})
            continue
        if sections:
            # Only complete statements can end a section, not lines inside strings.
            sections[-1]['insert'] = end
        info = _assignment_info(text, start, end, statement, section)
        if info is None:
            continue
        if section == () and info['path'] and info['path'][0] == 'include':
            root_include_assignment = True
        if info['path'] in TARGETS:
            assignments[info['path']] = info
    return sections, assignments, root_include_assignment


def _edit_plan(text, data):
    info = _include_state(data)
    sections, assignments, root_include_assignment = _scan(text)
    include_header = next((item for item in reversed(sections) if item['path'] == ('include',)), None)
    optional_header = next((item for item in reversed(sections) if item['path'] == ('include', 'optional')), None)
    required_span = assignments.get(('include', 'files'))
    optional_span = assignments.get(('include', 'optional', 'files'))
    reasons = []
    uneditable = set()
    if info['requiredPresent']:
        if not required_span or not required_span['is_array']:
            reasons.append('include.files')
            uneditable.add(('include', 'files'))
    else:
        if include_header is None and info['includePresent'] and root_include_assignment:
            reasons.append('include')
            uneditable.add(('include', 'files'))
    if info['optionalPresent']:
        if not optional_span or not optional_span['is_array']:
            reasons.append('include.optional.files')
            uneditable.add(('include', 'optional', 'files'))
    else:
        if optional_header is None and (
                root_include_assignment or info['optionalTablePresent']):
            reasons.append('include.optional')
            uneditable.add(('include', 'optional', 'files'))
    return {
        'info': info,
        'includeHeader': include_header,
        'optionalHeader': optional_header,
        'requiredSpan': required_span,
        'optionalSpan': optional_span,
        'reasons': reasons,
        'uneditable': uneditable,
    }


def _include_sources(entries, directory):
    seen = {}

    def visit(entry, base):
        target = _include_path(entry, base)
        key = str(target.resolve())
        if key in seen:
            return
        if not target.is_file():
            seen[key] = None
            return
        try:
            raw = target.read_bytes()
        except OSError:
            seen[key] = None
            return
        seen[key] = raw
        try:
            data = tomllib.loads(raw.decode('utf-8'))
        except (UnicodeDecodeError, tomllib.TOMLDecodeError):
            return
        include = data.get('include') if isinstance(data, dict) else None
        if not isinstance(include, dict):
            return
        required = include.get('files', [])
        optional = include.get('optional', {})
        extra = optional.get('files', []) if isinstance(optional, dict) else []
        for value in (required if isinstance(required, list) else []) + (
                extra if isinstance(extra, list) else []):
            if isinstance(value, str):
                visit(value, target.parent)

    for entry in entries:
        visit(entry, directory)
    return seen


def _revision(text, sources):
    payload = json.dumps({
        'master': text,
        'includes': [
            (path, hashlib.sha256(raw).hexdigest() if raw is not None else None)
            for path, raw in sorted(sources.items())
        ],
    }, ensure_ascii=False, sort_keys=True)
    return hashlib.sha256(payload.encode('utf-8')).hexdigest()


def _state_entries(values, directory):
    result = []
    for raw in values:
        target = _resolved(raw, directory)
        result.append({
            'path': raw,
            'managed': _is_managed(raw, directory, target),
            'exists': target.is_file(),
        })
    return result


def _read_state(directory, master):
    _refuse_symlink(master)
    exists = master.exists()
    text = _read_preserved(master) if exists else ''
    data = _parse(text)
    info = _include_state(data)
    plan = _edit_plan(text, data)
    sources = _include_sources(info['required'] + info['optional'], directory)
    revision = _revision(text, sources)
    editable = not plan['reasons']
    state = {
        'revision': revision,
        'configDir': str(directory),
        'masterFile': str(master),
        'required': _state_entries(info['required'], directory),
        'optional': _state_entries(info['optional'], directory),
        'editable': editable,
        'unsupportedReason': '' if editable else (
            'Unsupported include syntax in config.toml: ' + ', '.join(plan['reasons'])),
    }
    context = {
        'text': text,
        'exists': exists,
        'data': data,
        'info': info,
        'plan': plan,
        'sources': sources,
        'revision': revision,
    }
    return state, context


def current():
    directory = umbriel_config.config_dir()
    return _read_state(directory, directory / 'config.toml')[0]


def _check_list_shape(values, label):
    if not isinstance(values, list) or any(not isinstance(item, str) for item in values):
        raise ValueError('Include ' + label + ' list must be a string array')
    if len(values) > MAX_ENTRIES:
        raise ValueError('Too many ' + label + ' includes (limit ' + str(MAX_ENTRIES) + ')')


def _validate_new_entry(raw, directory, master):
    if raw == '':
        raise ValueError('Include path must not be empty')
    if raw != raw.strip():
        raise ValueError('Include path must not start or end with whitespace')
    if len(raw) > MAX_PATH_LENGTH:
        raise ValueError('Include path is too long')
    if any(ord(char) < 32 or ord(char) == 127 for char in raw):
        raise ValueError('Include path contains control characters')
    target = _resolved(raw, directory)
    if target == master.resolve(strict=False):
        raise ValueError('config.toml cannot include itself')
    if target.exists() and target.is_dir():
        raise ValueError('Include path is a directory: ' + raw)
    if _is_managed(raw, directory, target):
        raise ValueError('Hydra-managed include paths are protected: ' + raw)


def _check_desired(current_info, required, optional, directory, master):
    old_values = set(current_info['required'] + current_info['optional'])
    current_required_managed = [value for value in current_info['required']
                                if _is_managed(value, directory)]
    current_optional_managed = [value for value in current_info['optional']
                                if _is_managed(value, directory)]
    desired_required_managed = [value for value in required if _is_managed(value, directory)]
    desired_optional_managed = [value for value in optional if _is_managed(value, directory)]
    if (desired_required_managed != current_required_managed
            or desired_optional_managed != current_optional_managed):
        raise ValueError('Hydra-managed include paths are protected')
    seen = {}
    for raw in required + optional:
        target = _resolved(raw, directory)
        key = str(target)
        if key in seen:
            raise ValueError('Duplicate include path: ' + raw)
        seen[key] = raw
    for raw in required:
        if raw not in old_values:
            _validate_new_entry(raw, directory, master)
        target = _resolved(raw, directory)
        if not target.is_file():
            raise ValueError('Required include file does not exist: ' + raw)
    for raw in optional:
        if raw not in old_values:
            _validate_new_entry(raw, directory, master)


def _array_comments(text):
    comments = []
    i = 0
    size = len(text)
    while i < size:
        if text.startswith('"""', i) or text.startswith("'''", i):
            delimiter = text[i:i + 3]
            i += 3
            while i < size:
                if delimiter == '"""' and text[i] == '\\':
                    i += 2
                    continue
                if text.startswith(delimiter, i):
                    i += 3
                    break
                i += 1
            continue
        char = text[i]
        if char in ('"', "'"):
            quote = char
            i += 1
            while i < size:
                if quote == '"' and text[i] == '\\':
                    i += 2
                    continue
                if text[i] == quote:
                    i += 1
                    break
                i += 1
            continue
        if char == '#':
            end = text.find('\n', i)
            end = size if end < 0 else end
            comments.append(text[i:end].rstrip('\r'))
            i = end
            continue
        i += 1
    return comments


def _simple_array(values):
    return '[' + ', '.join(json.dumps(value, ensure_ascii=False) for value in values) + ']'


def _format_array(values, old_text, newline):
    dump = lambda value: json.dumps(value, ensure_ascii=False)
    comments = _array_comments(old_text)
    multiline = '\n' in old_text or bool(comments)
    if not multiline:
        return '[' + ', '.join(dump(value) for value in values) + ']'
    indent = '  '
    closing_indent = ''
    lines = old_text.splitlines()
    if len(lines) > 1:
        for line in lines[1:]:
            stripped = line.lstrip(' \t')
            if stripped and not stripped.startswith('#'):
                indent = line[:len(line) - len(stripped)]
                break
        last = lines[-1]
        close = last.rfind(']')
        if close >= 0 and last[:close].strip() == '':
            closing_indent = last[:close]
    parts = [dump(value) for value in values]
    if not parts and not comments:
        return '[]'
    body = []
    for index, part in enumerate(parts):
        suffix = ',' if index < len(parts) - 1 else ''
        body.append(indent + part + suffix)
    for comment in comments:
        body.append(indent + comment)
    return '[' + newline + newline.join(body) + newline + closing_indent + ']'


def _append_prefix(text, newline):
    if not text:
        return ''
    if text.endswith(('\n', '\r')):
        if (text.endswith('\n\n') or text.endswith('\r\n\r\n')
                or text.endswith('\n\r\n') or text.endswith('\r\n\n')):
            return ''
        return newline
    return newline + newline


def _render_master(text, data, plan, required, optional, newline):
    info = plan['info']
    edits = []
    appended = []
    targets = (
        (('include', 'files'), required, info['required'], info['requiredPresent']),
        (('include', 'optional', 'files'), optional, info['optional'], info['optionalPresent']),
    )
    for path, desired, current_values, present in targets:
        if present and desired == current_values:
            continue
        if not present and not desired:
            continue
        dotted = '.'.join(path)
        if present:
            span = plan['requiredSpan'] if path == ('include', 'files') else plan['optionalSpan']
            if not span or not span['is_array'] or path in plan['uneditable']:
                raise ValueError('Cannot safely edit ' + dotted + ' in its current TOML form')
            replacement = _format_array(desired, text[span['value_start']:span['value_end']], newline)
            edits.append((span['value_start'], span['value_end'], replacement))
            continue
        line = 'files = ' + _simple_array(desired)
        if path in plan['uneditable']:
            raise ValueError('Cannot safely add ' + dotted + ' in its current TOML form')
        header = plan['includeHeader'] if path == ('include', 'files') else plan['optionalHeader']
        if header is None:
            # A parent table implied only by subtables can be declared explicitly.
            appended.append((path, desired))
        else:
            at = header['insert']
            prefix = '' if text[at - 1] in '\n\r' else newline
            edits.append((at, at, prefix + line + newline))
    if appended:
        blocks = []
        for path, values in appended:
            blocks.append('[' + '.'.join(path[:-1]) + ']' + newline
                          + 'files = ' + _simple_array(values) + newline)
        prefix = _append_prefix(text, newline)
        edits.append((len(text), len(text), prefix + newline.join(blocks)))
    candidate = text
    for start, end, replacement in sorted(edits, key=lambda item: (item[0], item[1]), reverse=True):
        candidate = candidate[:start] + replacement + candidate[end:]
    expected = copy.deepcopy(data)
    if info['requiredPresent'] or required:
        include = expected.setdefault('include', {})
        if not isinstance(include, dict):
            raise ValueError('Cannot preserve this Umbriel include structure safely')
        include['files'] = list(required)
    if info['optionalPresent'] or optional:
        include = expected.setdefault('include', {})
        if not isinstance(include, dict):
            raise ValueError('Cannot preserve this Umbriel include structure safely')
        optional_table = include.setdefault('optional', {})
        if not isinstance(optional_table, dict):
            raise ValueError('Cannot preserve this Umbriel include structure safely')
        optional_table['files'] = list(optional)
    try:
        parsed = tomllib.loads(candidate)
    except tomllib.TOMLDecodeError as error:
        raise ValueError('Generated config.toml is invalid: ' + str(error))
    if parsed != expected:
        raise ValueError('Cannot preserve this Umbriel include structure safely')
    return candidate


def _validate_native(candidate, directory, master):
    stage = None
    try:
        with tempfile.NamedTemporaryFile(
                mode='w', encoding='utf-8', newline='', dir=directory,
                prefix='.includes-candidate-', suffix='.toml', delete=False) as stream:
            stage = Path(stream.name)
            stream.write(candidate)
            stream.flush()
            os.fsync(stream.fileno())
        if master.exists():
            try:
                os.chmod(stage, master.stat().st_mode & 0o777)
            except OSError:
                pass
        resolved = str(stage.resolve())
        try:
            result = subprocess.run(
                ['umbriel', 'config', 'validate', '-c', resolved],
                capture_output=True, text=True, timeout=VALIDATE_TIMEOUT)
        except (OSError, subprocess.SubprocessError) as error:
            raise ValueError('Native Umbriel validation could not run: ' + str(error))
        if result.returncode:
            message = (result.stderr or result.stdout).strip() or 'Umbriel config validate failed'
            message = message.replace(resolved, str(master)).replace(str(stage), str(master))
            raise ValueError(message)
    finally:
        if stage is not None:
            stage.unlink(missing_ok=True)


def _reload_config():
    try:
        result = subprocess.run(
            ['umbriel', 'msg', 'config-reload'],
            capture_output=True, text=True, timeout=RELOAD_TIMEOUT)
    except (OSError, subprocess.SubprocessError) as error:
        return 'Umbriel reload could not run: ' + str(error)
    if result.returncode:
        return (result.stderr or result.stdout).strip() or 'Umbriel reload failed'
    return ''


def _apply_locked(directory, master, required, optional, expected_revision, reload):
    state, context = _read_state(directory, master)
    old_text = context['text']
    old_exists = context['exists']
    current_info = context['info']
    if expected_revision is not None and expected_revision != context['revision']:
        raise ValueError('Umbriel configuration changed since it was read; reload and try again')
    if required == current_info['required'] and optional == current_info['optional']:
        return state
    if context['plan']['reasons']:
        raise ValueError('Unsupported include syntax in config.toml: '
                         + ', '.join(context['plan']['reasons']))
    _check_desired(current_info, required, optional, directory, master)
    newline = '\r\n' if '\r\n' in old_text else '\n'
    candidate = _render_master(
        old_text, context['data'], context['plan'], required, optional, newline)
    if candidate == old_text:
        return state
    _validate_native(candidate, directory, master)
    _refuse_symlink(master)
    if master.exists() != old_exists:
        raise ValueError('Umbriel configuration changed during validation; reload and try again')
    current_text = _read_preserved(master) if old_exists else ''
    if current_text != old_text:
        raise ValueError('Umbriel configuration changed during validation; reload and try again')
    current_data = _parse(current_text)
    current_info_now = _include_state(current_data)
    current_sources = _include_sources(
        current_info_now['required'] + current_info_now['optional'], directory)
    if _revision(current_text, current_sources) != context['revision']:
        raise ValueError('Umbriel configuration changed during validation; reload and try again')
    atomic(master, candidate)
    if reload:
        failure = _reload_config()
        if failure:
            current = _read_preserved(master) if master.exists() else None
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


def apply(required, optional, expected_revision=None, *, reload=True):
    _check_list_shape(required, 'required')
    _check_list_shape(optional, 'optional')
    directory = umbriel_config.config_dir()
    master = directory / 'config.toml'
    _refuse_symlink(master)
    directory.mkdir(parents=True, exist_ok=True)
    hydra = directory / 'hydra'
    _refuse_symlink(hydra, 'Umbriel hydra directory')
    hydra.mkdir(parents=True, exist_ok=True)
    lock_path = hydra / '.config.lock'
    _refuse_symlink(lock_path, 'Umbriel lock')
    with lock_path.open('a') as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        return _apply_locked(directory, master, required, optional, expected_revision, reload)


def main():
    command = sys.argv[1] if len(sys.argv) > 1 else 'state'
    if command == 'state':
        print(json.dumps(current(), ensure_ascii=False))
    elif command == 'apply':
        if len(sys.argv) < 4:
            raise ValueError('Usage: umbriel_includes.py apply <json|-> <revision>')
        payload = json.loads(sys.stdin.readline() if sys.argv[2] == '-' else sys.argv[2])
        if not isinstance(payload, dict):
            raise ValueError('Include payload must be an object')
        unknown = sorted(set(payload) - {'required', 'optional'})
        if unknown:
            raise ValueError('Unexpected include payload fields: ' + ', '.join(unknown))
        required = payload.get('required', [])
        optional = payload.get('optional', [])
        result = apply(required, optional, sys.argv[3])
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
