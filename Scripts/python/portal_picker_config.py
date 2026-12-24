#!/usr/bin/env python3
"""Own only screencast.chooser_cmd; retain other TOML text and reversible ownership."""
import fcntl
import hashlib
import json
import os
from pathlib import Path
import re
import shlex
import sys
import tomllib

from umbriel_config import statements
from umbriel_keybinds import atomic
from hydra_share_picker import official_picker


RECORD_VERSION = 2
PLACEMENT_STATEMENT = 'statement'
PLACEMENT_HEADER = 'header'
PLACEMENT_SECTION = 'section'
SYMLINK_ERROR = 'Configuração ou estado do seletor do portal por symlink é controlado externamente'


def paths():
    config = Path(os.environ.get('XDG_CONFIG_HOME') or Path.home() / '.config')
    state = Path(os.environ.get('XDG_STATE_HOME') or Path.home() / '.local/state')
    if not config.is_absolute():
        config = Path.home() / '.config'
    if not state.is_absolute():
        state = Path.home() / '.local/state'
    return config / 'xdg-desktop-portal-umbriel/config.toml', state / 'hydra/portal-picker.json'


def command():
    return 'exec python3 ' + shlex.quote(str(Path(__file__).resolve().with_name('hydra_share_picker.py')))


def _parse(text):
    try:
        return tomllib.loads(text)
    except tomllib.TOMLDecodeError:
        raise ValueError('Configuração do portal em formato TOML inválido') from None


def chooser(text):
    data = _parse(text)
    section = data.get('screencast')
    if section is None:
        return None
    if not isinstance(section, dict):
        raise ValueError('screencast do portal não é uma tabela TOML')
    value = section.get('chooser_cmd')
    if value is not None and not isinstance(value, str):
        raise ValueError('chooser_cmd do portal não é texto')
    return value


def _table_header(stripped):
    if stripped.startswith('[['):
        match = re.match(r'^\[\[([^\[\]]+)\]\]', stripped)
        return (match.group(1).strip(), True) if match else None
    match = re.match(r'^\[([^\[\]]+)\]', stripped)
    return (match.group(1).strip(), False) if match else None


def _assignment_info(text):
    section = ''
    for start, end, statement in statements(text):
        stripped = statement.strip()
        if not stripped or stripped.startswith('#'):
            continue
        header = _table_header(stripped)
        if header is not None:
            name, array = header
            section = '\0' if array else name
            continue
        if section == 'screencast':
            key = r'chooser_cmd'
        elif section == '':
            key = r'screencast\s*\.\s*chooser_cmd'
        else:
            key = None
        if key and re.match(r'^\s*' + key + r'\s*=', statement):
            return start, end, statement
    if chooser(text) is not None:
        raise ValueError('chooser_cmd usa sintaxe externa não editável com segurança')
    return None


def assignment(text):
    found = _assignment_info(text)
    return found[:3] if found else None


def _find_header(text):
    for start, end, statement in statements(text):
        stripped = statement.strip()
        if not stripped or stripped.startswith('#'):
            continue
        header = _table_header(stripped)
        if header is not None and header == ('screencast', False):
            return start, end, statement
    return None


def _ending(statement):
    if statement.endswith('\r\n'):
        return '\r\n'
    if statement.endswith('\n'):
        return '\n'
    return ''


def _newline_style(text):
    return '\r\n' if '\r\n' in text else '\n'


def _format_assignment(statement, value):
    equals = statement.index('=')
    prefix = statement[:equals + 1]
    tail = ''
    quote = None
    escaped = False
    for index in range(equals + 1, len(statement)):
        char = statement[index]
        if escaped:
            escaped = False
        elif quote and char == '\\' and quote == '"':
            escaped = True
        elif quote and char == quote:
            quote = None
        elif not quote and char in "\"'":
            quote = char
        elif not quote and char == '#':
            tail = ' ' + statement[index:].rstrip('\r\n')
            break
    return prefix + ' ' + json.dumps(value, ensure_ascii=False) + tail + _ending(statement)


def _without_chooser(data):
    section = data.get('screencast')
    if isinstance(section, dict):
        section.pop('chooser_cmd', None)
        if not section:
            data.pop('screencast', None)
    elif section is not None:
        raise ValueError('screencast do portal não é uma tabela TOML')
    return data


def _validate_preservation(before_text, after_text):
    if _without_chooser(_parse(before_text)) != _without_chooser(_parse(after_text)):
        raise ValueError('A escrita alteraria outras configurações do portal')


def _insert(text, value):
    newline = _newline_style(text)
    header = _find_header(text)
    if header is not None:
        _, header_end, header_statement = header
        ending = _ending(header_statement)
        assignment_line = 'chooser_cmd = ' + json.dumps(value, ensure_ascii=False) + (ending or newline)
        if ending:
            leading = ''
            inserted = assignment_line
        else:
            leading = newline
            inserted = leading + assignment_line
        result = text[:header_end] + inserted + text[header_end:]
        return result, {
            'placement': PLACEMENT_HEADER,
            'statement': assignment_line,
            'leadingNewline': leading,
        }
    header_line = '[screencast]' + newline
    assignment_line = 'chooser_cmd = ' + json.dumps(value, ensure_ascii=False) + newline
    if not text:
        separator = ''
        terminates = False
    elif text.endswith('\n'):
        separator = newline
        terminates = False
    else:
        separator = newline + newline
        terminates = True
    result = text + separator + header_line + assignment_line
    return result, {
        'placement': PLACEMENT_SECTION,
        'statement': assignment_line,
        'header': header_line,
        'separator': separator,
        'separatorTerminates': terminates,
    }


def replace(text, value, original=None):
    found = _assignment_info(text)
    if found:
        start, end, statement = found
        if original is not None:
            replacement = original
        elif value is None:
            replacement = ''
        else:
            replacement = _format_assignment(statement, value)
        result = text[:start] + replacement + text[end:]
    elif value is not None:
        result, _ = _insert(text, value)
    else:
        result = text
    _validate_preservation(text, result)
    return result


def _load_record(record_path):
    if not record_path.exists():
        return None
    try:
        data = json.loads(record_path.read_text(encoding='utf-8'))
    except (json.JSONDecodeError, UnicodeDecodeError):
        raise ValueError('Estado do seletor do portal inválido') from None
    if not isinstance(data, dict):
        raise ValueError('Estado do seletor do portal inválido')
    installed = data.get('installed')
    if installed is not None and (not isinstance(installed, str) or not installed):
        raise ValueError('Estado do seletor do portal inválido')
    previous = data.get('previous')
    if previous is not None and not isinstance(previous, str):
        raise ValueError('Estado do seletor do portal inválido')
    return data


def _record_statement_matches(text, record):
    expected = None
    if record.get('placement') == PLACEMENT_STATEMENT:
        expected = record.get('installedStatement')
    elif record.get('placement') in (PLACEMENT_HEADER, PLACEMENT_SECTION):
        insertion = record.get('insertion')
        if isinstance(insertion, dict):
            expected = insertion.get('statement')
    if expected is None:
        return True
    found = _assignment_info(text)
    return bool(found and found[2] == expected)


def snapshot():
    path, record_path = paths()
    lock_path = record_path.with_suffix('.lock')
    config_symlink = path.is_symlink()
    record_symlink = record_path.is_symlink()
    text = '' if config_symlink else _text_at(path)
    record = None if record_symlink else _load_record(record_path)
    value = chooser(text)
    if record is not None:
        installed = record.get('installed') or command()
        previous = record.get('previous')
        enabled = value == installed
        conflict = value != installed and value != previous
        if enabled and not conflict and not _record_statement_matches(text, record):
            conflict = True
    else:
        installed = command()
        enabled = value == installed
        conflict = False
    conflict = conflict or config_symlink or record_symlink or lock_path.is_symlink()
    revision = hashlib.sha256((text + '\0' + json.dumps(record, sort_keys=True)).encode()).hexdigest()
    return {'enabled': enabled, 'externallyChanged': conflict, 'chooser': value or '', 'revision': revision}, text, record


def _text_at(path):
    if path.is_symlink():
        raise ValueError(SYMLINK_ERROR)
    return path.read_bytes().decode('utf-8') if path.exists() else ''


def _missing_directories(directory):
    missing = []
    current = directory
    while not current.exists():
        missing.append(current)
        if current.parent == current:
            break
        current = current.parent
    return missing


def _section_has_body(text, header):
    _, header_end, _ = header
    for _, end, statement in statements(text):
        if end <= header_end:
            continue
        stripped = statement.strip()
        if not stripped or stripped.startswith('#'):
            continue
        return not stripped.startswith('[')
    return False


def _undo(text, record, installed):
    placement = record.get('placement')
    previous = record.get('previous')
    if placement == PLACEMENT_STATEMENT:
        found = _assignment_info(text)
        if not found:
            raise ValueError('chooser_cmd desapareceu da configuração do portal; recarregue o estado')
        start, end, statement = found
        expected = record.get('installedStatement')
        if expected is not None and statement != expected:
            raise ValueError('chooser_cmd foi editado externamente; a Hydra não o sobrescreverá')
        original = record.get('statement')
        if original is None:
            replacement = '' if previous is None else _format_assignment(statement, previous)
        else:
            replacement = original
        return text[:start] + replacement + text[end:]
    if placement in (PLACEMENT_HEADER, PLACEMENT_SECTION):
        insertion = record.get('insertion')
        if not isinstance(insertion, dict):
            raise ValueError('Estado do seletor do portal incompleto; recarregue antes de alterar')
        expected = insertion.get('statement')
        found = _assignment_info(text)
        if not found or found[2] != expected:
            raise ValueError('chooser_cmd foi editado externamente; a Hydra não o sobrescreverá')
        start, end, _ = found
        result = text[:start] + text[end:]
        if placement == PLACEMENT_HEADER:
            leading = insertion.get('leadingNewline') or ''
            if leading:
                header = _find_header(result)
                if header is None:
                    raise ValueError('Seção screencast do portal foi alterada externamente')
                _, header_end, header_statement = header
                if header_end == len(result) and header_statement.endswith(leading):
                    result = result[:-len(leading)]
            return result
        header = _find_header(result)
        if header is None:
            raise ValueError('Seção screencast do portal foi alterada externamente')
        header_start, header_end, header_statement = header
        expected_header = insertion.get('header')
        if expected_header is not None and header_statement != expected_header:
            raise ValueError('Seção screencast do portal foi alterada externamente')
        if _section_has_body(result, header):
            return result
        prefix = result[:header_start]
        suffix = result[header_end:]
        separator = insertion.get('separator') or ''
        base = prefix[:-len(separator)] if separator and prefix.endswith(separator) else prefix
        if suffix and insertion.get('separatorTerminates'):
            base += '\r\n' if separator.startswith('\r\n') else '\n'
        return base + suffix
    # Records written before placement metadata existed only carry installed, previous and statement.
    found = _assignment_info(text)
    if not found:
        raise ValueError('chooser_cmd desapareceu da configuração do portal; recarregue o estado')
    start, end, statement = found
    original = record.get('statement')
    if original is not None:
        return text[:start] + original + text[end:]
    if previous is not None:
        return text[:start] + _format_assignment(statement, previous) + text[end:]
    return text[:start] + text[end:]


def set_enabled(enabled, revision):
    path, record_path = paths()
    lock_path = record_path.with_suffix('.lock')
    if path.is_symlink() or record_path.is_symlink() or lock_path.is_symlink():
        raise ValueError(SYMLINK_ERROR)
    record_path.parent.mkdir(parents=True, exist_ok=True)
    try:
        lock_fd = os.open(lock_path, os.O_RDWR | os.O_CREAT | os.O_NOFOLLOW, 0o600)
    except OSError:
        if lock_path.is_symlink():
            raise ValueError(SYMLINK_ERROR) from None
        raise
    with os.fdopen(lock_fd, 'a') as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        if path.is_symlink() or record_path.is_symlink() or lock_path.is_symlink():
            raise ValueError(SYMLINK_ERROR)
        state, text, record = snapshot()
        if revision != state['revision']:
            raise ValueError('Configuração do portal mudou; recarregue antes de alterar')
        if state['externallyChanged']:
            raise ValueError('chooser_cmd alterado externamente; a Hydra não o sobrescreverá')
        old_record_existed = record_path.exists()
        old_record_text = record_path.read_text(encoding='utf-8') if old_record_existed else None
        if enabled:
            if state['enabled']:
                return state
            official_picker()
            old_value = chooser(text)
            created_directories = _missing_directories(path.parent)
            found = _assignment_info(text)
            if found:
                start, end, statement = found
                replacement = _format_assignment(statement, command())
                candidate = text[:start] + replacement + text[end:]
                placement = PLACEMENT_STATEMENT
                original_statement = statement
                installed_statement = replacement
                insertion = None
            else:
                candidate, insertion = _insert(text, command())
                placement = insertion['placement']
                original_statement = None
                installed_statement = None
            _validate_preservation(text, candidate)
            record_data = {
                'version': RECORD_VERSION,
                'installed': command(),
                'previous': old_value,
                'statement': original_statement,
                'placement': placement,
                'existed': path.exists(),
                'createdDirectories': [str(directory) for directory in created_directories],
            }
            if installed_statement is not None:
                record_data['installedStatement'] = installed_statement
            else:
                record_data['insertion'] = insertion
            atomic(record_path, json.dumps(record_data, ensure_ascii=False, sort_keys=True))
            try:
                if _text_at(path) != text:
                    raise ValueError('Configuração do portal mudou durante a escrita')
                atomic(path, candidate)
            except Exception:
                try:
                    if old_record_existed:
                        atomic(record_path, old_record_text)
                    else:
                        record_path.unlink(missing_ok=True)
                except Exception:
                    pass
                raise
            return snapshot()[0]
        if not state['enabled']:
            if record is not None and chooser(text) == record.get('previous'):
                record_path.unlink(missing_ok=True)
                if record.get('existed') is False and not path.exists():
                    for directory in record.get('createdDirectories') or []:
                        try:
                            Path(directory).rmdir()
                        except OSError:
                            pass
                return snapshot()[0]
            return state
        if record is None:
            raise ValueError('Valor anterior desconhecido; remova chooser_cmd manualmente')
        installed = record.get('installed') or command()
        candidate = _undo(text, record, installed)
        _validate_preservation(text, candidate)
        existed = record.get('existed')
        if existed is None:
            existed = True
        if _text_at(path) != text:
            raise ValueError('Configuração do portal mudou durante a escrita')
        if existed is False and candidate == '':
            path.unlink()
        else:
            atomic(path, candidate)
        try:
            record_path.unlink(missing_ok=True)
        except OSError:
            if _text_at(path) == candidate:
                atomic(path, text)
            raise
        if existed is False and candidate == '':
            for directory in record.get('createdDirectories') or []:
                try:
                    Path(directory).rmdir()
                except OSError:
                    pass
        return snapshot()[0]


def main():
    if len(sys.argv) == 1 or sys.argv[1] == 'state':
        result = snapshot()[0]
    elif sys.argv[1] in ('enable', 'disable') and len(sys.argv) >= 3:
        result = set_enabled(sys.argv[1] == 'enable', sys.argv[2])
    else:
        raise ValueError('Uso: portal_picker_config.py [state|enable <revisão>|disable <revisão>]')
    print(json.dumps(result, ensure_ascii=False))


if __name__ == '__main__':
    try:
        main()
    except (OSError, ValueError) as error:
        print(str(error), file=sys.stderr)
        sys.exit(1)
