#!/usr/bin/env python3
"""Hydra-owned Umbriel fragments; validate the complete candidate before replacement."""
import argparse
import copy
import fcntl
import hashlib
import json
import math
import os
from pathlib import Path
import subprocess
import re
import tempfile
import tomllib

from umbriel_keybinds import atomic


SETTINGS_SECTIONS = ('overview', 'workspaces', 'input.focus', 'screencast', 'hot_corners')


def statements(text):
    """Yield TOML statement spans, respecting strings, arrays and comments."""
    start = 0
    i = 0
    depth = 0
    quote = None
    while i < len(text):
        char = text[i]
        if quote:
            if char == '\\' and quote[0] == '"':
                i += 2
                continue
            if text.startswith(quote, i):
                i += len(quote)
                quote = None
                continue
        elif char in "\"'":
            quote = char * 3 if text.startswith(char * 3, i) else char
            i += len(quote)
            continue
        elif char == '#':
            end = text.find('\n', i)
            i = len(text) if end < 0 else end
            continue
        elif char in '[{':
            depth += 1
        elif char in ']}':
            depth -= 1
        elif char == '\n' and depth == 0:
            yield start, i + 1, text[start:i + 1]
            start = i + 1
        i += 1
    if start < len(text):
        yield start, len(text), text[start:]


def with_includes(text, replacements):
    """Update include arrays only. Prove every other parsed value is unchanged."""
    data = tomllib.loads(text)
    expected = copy.deepcopy(data)
    include = expected.setdefault('include', {})
    optional = include.setdefault('optional', {})
    for table in (include, optional):
        files = table.get('files', [])
        if not isinstance(files, list) or any(not isinstance(f, str) for f in files):
            raise ValueError('Umbriel include.files must be a string array')
        updated = []
        for name in files:
            name = replacements.get(name, name)
            if name not in updated:
                updated.append(name)
        table['files'] = updated
    # Add owned includes as optional; retain the user's required includes in place.
    for old, new in replacements.items():
        if new not in include['files'] and new not in optional['files']:
            optional['files'].append(new)
    sections = {}
    assignments = {}
    section = ()
    for start, end, statement in statements(text):
        stripped = statement.strip()
        if not stripped or stripped.startswith('#'):
            continue
        if stripped.startswith('['):
            probe = tomllib.loads(statement + '\n__hydra_probe = 0\n')
            path = []
            while isinstance(probe, dict) and '__hydra_probe' not in probe:
                key = next(iter(probe))
                path.append(key)
                probe = probe[key]
            section = tuple(path)
            sections[section] = end
            continue
        parsed = tomllib.loads(statement)
        path = list(section)
        while isinstance(parsed, dict) and len(parsed) == 1:
            key = next(iter(parsed))
            path.append(key)
            parsed = parsed[key]
        if tuple(path) in (('include', 'files'), ('include', 'optional', 'files')):
            assignments[tuple(path)] = (start, end, section)
    edits = []
    for path, table in [(('include', 'files'), include), (('include', 'optional', 'files'), optional)]:
        old_table = data.get('include', {}) if len(path) == 2 else data.get('include', {}).get('optional', {})
        if table['files'] == old_table.get('files', []) and 'files' in old_table:
            continue
        if not table['files'] and 'files' not in old_table:
            table.pop('files')
            continue
        if path in assignments:
            start, end, section = assignments[path]
            key = '.'.join(path[len(section):])
            edits.append((start, end, key + ' = ' + json.dumps(table['files']) + '\n'))
        elif path[:-1] in sections:
            at = sections[path[:-1]]
            edits.append((at, at, 'files = ' + json.dumps(table['files']) + '\n'))
        elif path[:-1] not in (('include',), ('include', 'optional')):
            raise ValueError('Unsupported include shape')
        else:
            edits.append((len(text), len(text), '\n[' + '.'.join(path[:-1]) + ']\nfiles = ' + json.dumps(table['files']) + '\n'))
    if not optional:
        include.pop('optional')
    for start, end, replacement in sorted(edits, reverse=True):
        text = text[:start] + replacement + text[end:]
    if tomllib.loads(text) != expected:
        raise ValueError('Cannot preserve this Umbriel include structure safely')
    return text


def config_dir():
    value = os.environ.get('XDG_CONFIG_HOME', '')
    return (Path(value) if value.startswith('/') else Path.home() / '.config') / 'umbriel'


def path_present(data, dotted):
    """Return whether a parsed TOML document defines the exact dotted table path."""
    current = data
    for part in dotted.split('.'):
        if not isinstance(current, dict) or part not in current:
            return False
        current = current[part]
    return True


def theme_owned_color(label, dotted):
    """Only generated roles reconciled on save are editable in Studio."""
    if label != 'hydra/theme.toml':
        return False
    from umbriel_appearance import BORDER_KEYS, PALETTE_KEYS
    section, _, key = dotted.rpartition('.')
    return (section == 'colors.border' and key in BORDER_KEYS
            or section == 'colors' and key in PALETTE_KEYS)


def settings_ownership(master_text, directory, managed=SETTINGS_SECTIONS, owned='settings.toml'):
    """Identify competing native settings per section and snapshot every personal include."""
    owners = []
    by_section = {}
    sources = {}

    def scan(text, path):
        key = path.resolve()
        if key in sources:
            return
        sources[key] = text
        data = tomllib.loads(text)
        for name in managed:
            if path_present(data, name):
                owner = str(path) + ': [' + name + ']'
                owners.append(owner)
                by_section.setdefault(name, []).append(owner)
        includes = data.get('include', {})
        if not isinstance(includes, dict):
            raise ValueError('Invalid Umbriel include table')
        required = includes.get('files', [])
        optional = includes.get('optional', {})
        if not isinstance(required, list) or not isinstance(optional, dict):
            raise ValueError('Invalid Umbriel include declaration')
        extra = optional.get('files', [])
        if not isinstance(extra, list):
            raise ValueError('Invalid Umbriel optional includes')
        for entry in required + extra:
            if not isinstance(entry, str):
                raise ValueError('Invalid Umbriel include path')
            target = Path(os.path.expandvars(os.path.expanduser(entry)))
            if not target.is_absolute():
                target = path.parent / target
            if target.resolve() == (directory / 'hydra' / owned).resolve():
                continue
            if target.exists():
                scan(target.read_text(), target)
            elif entry in required:
                raise ValueError('Arquivo include obrigatório ausente: ' + str(target))
    scan(master_text, directory / 'config.toml')
    return owners, by_section, sources


def settings_sources(master_text, directory, managed=SETTINGS_SECTIONS, owned='settings.toml'):
    """Identify competing native settings and snapshot every personal include."""
    owners, _, sources = settings_ownership(master_text, directory, managed, owned)
    return owners, sources


def settings_owners(master_text, directory):
    return settings_sources(master_text, directory)[0]


def settings_revision(master_text, owned_text, sources):
    payload = json.dumps({
        'master': master_text, 'owned': owned_text,
        'includes': [(str(path), text) for path, text in sorted(sources.items())]
    }, ensure_ascii=False, sort_keys=True)
    return hashlib.sha256(payload.encode('utf-8')).hexdigest()


def commit(kind, content, *, reload=True, expected_revision=None):
    if kind not in ('outputs', 'visual', 'theme', 'cursor', 'settings', 'studio'):
        raise ValueError('Unknown Hydra fragment')
    directory = config_dir()
    master = directory / 'config.toml'
    owned = directory / 'hydra' / (kind + '.toml')
    owned.parent.mkdir(parents=True, exist_ok=True)
    if master.is_symlink() or owned.is_symlink():
        raise ValueError('Refusing to replace a symlinked Umbriel configuration')
    with (owned.parent / '.config.lock').open('a') as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        master_present = master.exists()
        old_master = master.read_text() if master_present else ''
        old_owned = owned.read_text() if owned.exists() else None
        relative = 'hydra/' + owned.name
        parsed_content = tomllib.loads(content)
        if kind == 'settings':
            owners, by_section, sources = settings_ownership(old_master, directory)
            conflicts = []
            for section in SETTINGS_SECTIONS:
                if section in by_section and path_present(parsed_content, section):
                    conflicts.extend(by_section[section])
            if conflicts:
                raise ValueError('Configuração Umbriel controlada externamente: ' + ', '.join(conflicts))
            if (expected_revision is not None
                    and settings_revision(old_master, old_owned, sources) != expected_revision):
                raise ValueError('Configuração Umbriel mudou desde a leitura; recarregue a página')
        elif kind == 'studio':
            from umbriel_studio import find_conflicts, studio_ownership, studio_revision, validate_draft
            validate_draft(parsed_content)
            studio_owners, studio_info, studio_sources = studio_ownership(old_master, directory, 'studio.toml')
            conflicts = find_conflicts(parsed_content, studio_info)
            if conflicts:
                raise ValueError('Configuração Umbriel controlada externamente: ' + ', '.join(conflicts))
            if (expected_revision is not None
                    and studio_revision(old_master, old_owned, studio_sources) != expected_revision):
                raise ValueError('Configuração Umbriel mudou desde a leitura; recarregue a página')
        theme_file = directory / 'hydra' / 'theme.toml'
        studio_file = directory / 'hydra' / 'studio.toml'
        old_theme = None
        new_theme = None
        old_studio = None
        if kind == 'theme':
            from umbriel_appearance import filter_theme_text, manual_border_keys, reconcile_palette
            if studio_file.is_symlink():
                raise ValueError('Refusing to read a symlinked Umbriel configuration')
            old_studio = studio_file.read_text() if studio_file.exists() else None
            try:
                studio = tomllib.loads(old_studio) if old_studio is not None else {}
            except tomllib.TOMLDecodeError as error:
                raise ValueError('Arquivo Studio inválido: ' + str(error)) from error
            content = reconcile_palette(filter_theme_text(content, manual_border_keys(studio)), studio)
        elif kind == 'studio':
            from umbriel_appearance import manual_border_keys, reconcile_palette, reconcile_theme_text
            manual = manual_border_keys(parsed_content)
            if theme_file.is_symlink():
                raise ValueError('Refusing to replace a symlinked Umbriel configuration')
            if theme_file.exists():
                old_theme = theme_file.read_text()
                new_theme = reconcile_palette(reconcile_theme_text(old_theme, manual), parsed_content)
        owned_changed = content != old_owned
        theme_changed = kind == 'studio' and old_theme is not None and new_theme != old_theme
        master_replacements = {relative: relative}
        if theme_changed:
            master_replacements['hydra/theme.toml'] = 'hydra/theme.toml'
        final_master = with_includes(old_master, master_replacements)
        master_changed = final_master != old_master
        if not (owned_changed or theme_changed or master_changed):
            return
        stage = None
        root_stage = None
        theme_stage = None
        installed_owned = False
        installed_theme = False
        installed_master = False
        try:
            with tempfile.NamedTemporaryFile(mode='w', encoding='utf8', dir=owned.parent, prefix='.candidate-', suffix='.toml', delete=False) as stream:
                stage = Path(stream.name)
                stream.write(content)
            replacements = {relative: 'hydra/' + stage.name}
            if theme_changed:
                with tempfile.NamedTemporaryFile(mode='w', encoding='utf8', dir=owned.parent, prefix='.candidate-theme-', suffix='.toml', delete=False) as stream:
                    theme_stage = Path(stream.name)
                    stream.write(new_theme)
                replacements['hydra/theme.toml'] = 'hydra/' + theme_stage.name
            staged_master = with_includes(old_master, replacements)
            with tempfile.NamedTemporaryFile(mode='w', encoding='utf8', dir=directory, prefix='.candidate-', suffix='.toml', delete=False) as stream:
                root_stage = Path(stream.name)
                stream.write(staged_master)
            result = subprocess.run(['umbriel', 'config', 'validate', '-c', str(root_stage)], capture_output=True, text=True)
            if result.returncode:
                raise ValueError((result.stderr or result.stdout).strip())
            if (master.is_symlink() or owned.is_symlink() or master.exists() != master_present
                    or (master.read_text() if master_present else '') != old_master
                    or (owned.read_text() if owned.exists() else None) != old_owned):
                raise ValueError('Umbriel config changed during validation')
            if kind == 'studio' and (theme_file.is_symlink()
                    or (theme_file.read_text() if theme_file.exists() else None) != old_theme):
                raise ValueError('Umbriel config changed during validation')
            if kind == 'theme' and (studio_file.is_symlink()
                    or (studio_file.read_text() if studio_file.exists() else None) != old_studio):
                raise ValueError('Umbriel config changed during validation')
            if kind == 'settings' and settings_ownership(old_master, directory) != (owners, by_section, sources):
                raise ValueError('Um include Umbriel foi alterado durante a validação')
            if kind == 'studio' and studio_ownership(old_master, directory, 'studio.toml') != (studio_owners, studio_info, studio_sources):
                raise ValueError('Um include Umbriel foi alterado durante a validação')
            if owned_changed:
                atomic(owned, content)
                installed_owned = True
            if theme_changed:
                atomic(theme_file, new_theme)
                installed_theme = True
            if master_changed:
                atomic(master, final_master)
                installed_master = True
            if reload:
                result = subprocess.run(['umbriel', 'msg', 'config-reload'], capture_output=True, text=True)
                if result.returncode:
                    raise ValueError((result.stderr or result.stdout).strip() or 'Umbriel reload failed')
        except Exception:
            if installed_master and not master.is_symlink() and master.exists() and master.read_text() == final_master:
                if master_present:
                    atomic(master, old_master)
                else:
                    master.unlink()
            if installed_theme and not theme_file.is_symlink() and theme_file.exists() and theme_file.read_text() == new_theme:
                atomic(theme_file, old_theme)
            if installed_owned and not owned.is_symlink() and owned.exists() and owned.read_text() == content:
                if old_owned is None:
                    owned.unlink()
                else:
                    atomic(owned, old_owned)
            raise
        finally:
            if stage:
                stage.unlink(missing_ok=True)
            if root_stage:
                root_stage.unlink(missing_ok=True)
            if theme_stage:
                theme_stage.unlink(missing_ok=True)


TRANSFORMS = ['normal', '90', '180', '270', 'flipped', 'flipped-90', 'flipped-180', 'flipped-270']


def output_mode_text(output):
    return f"{int(output['width'])}x{int(output['height'])}@{output['refresh']}"


def output_config(outputs):
    lines = ['# Hydra-owned monitor arrangement. Other output options remain user-owned.']
    for output in outputs:
        lines += ['', '[output.' + json.dumps(output['name']) + ']', 'enabled = ' + str(output.get('active', True) and not output.get('disabled', False)).lower()]
        if output.get('active', True) and not output.get('disabled', False):
            transform = output['transform']
            if str(transform).isdigit():
                transform = TRANSFORMS[int(transform)]
            lines += ['mode = ' + json.dumps(output_mode_text(output)),
                      'position = ' + json.dumps([int(output['x']), int(output['y'])]),
                      'scale = ' + str(output['scale']), 'transform = ' + json.dumps(transform)]
    return '\n'.join(lines) + '\n'


def _is_active_output(output):
    return bool(output) and output.get('active', True) is not False and not output.get('disabled', False)


def _normalized_transform(value):
    if value is None:
        return ''
    text = str(value).strip().lower()
    if text == '':
        return ''
    return {'normal': '0', '90': '1', '180': '2', '270': '3',
            'flipped': '4', 'flipped-90': '5', 'flipped-180': '6', 'flipped-270': '7'}.get(text, text)


def _finite_number(value):
    if isinstance(value, bool) or value is None:
        return None
    try:
        number = float(value)
    except (TypeError, ValueError):
        return None
    return number if math.isfinite(number) else None


def parse_active_outputs(raw):
    if not isinstance(raw, list):
        return None
    parsed = []
    for entry in raw:
        if not isinstance(entry, dict):
            return None
        name = entry.get('name')
        modes = entry.get('modes')
        if not isinstance(name, str) or not name or not isinstance(modes, list):
            return None
        mode = next((mode for mode in modes if isinstance(mode, dict) and mode.get('current')), None)
        if mode is None and entry.get('enabled') is False:
            mode = next((mode for mode in modes if isinstance(mode, dict) and mode.get('preferred')), None)
        position = entry.get('position')
        transform = _normalized_transform(entry.get('transform'))
        scale = _finite_number(entry.get('scale'))
        refresh = _finite_number(mode.get('refresh_mhz')) if mode is not None else None
        if mode is None or not isinstance(position, dict) or transform == '' or scale is None or refresh is None:
            return None
        parsed.append({
            'outputId': name, 'name': name,
            'active': entry.get('enabled') is True, 'disabled': entry.get('enabled') is False,
            'width': mode.get('width'), 'height': mode.get('height'),
            'refresh': refresh / 1000.0, 'scale': scale,
            'x': position.get('x'), 'y': position.get('y'),
            'transform': transform, 'mirror': entry.get('mirror') or ''
        })
    return parsed


def outputs_match_request(requested, raw):
    actual_all = parse_active_outputs(raw)
    if actual_all is None:
        return False
    expected = [output for output in (requested or []) if _is_active_output(output)]
    actual = [output for output in actual_all if _is_active_output(output)]
    if len(expected) != len(actual):
        return False
    for wanted in expected:
        wanted_id = wanted.get('outputId') or wanted.get('name')
        found = next((output for output in actual if output['outputId'] == wanted_id), None)
        if found is None:
            return False
        if wanted.get('mirror'):
            if str(found.get('mirror') or '') != str(wanted.get('mirror')):
                return False
            continue
        if found.get('mirror'):
            return False
        values = [_finite_number(value) for value in (
            found['width'], found['height'], found['refresh'], found['scale'], found['x'], found['y'],
            wanted.get('width'), wanted.get('height'), wanted.get('refresh'),
            wanted.get('scale'), wanted.get('x'), wanted.get('y'))]
        if any(value is None for value in values):
            return False
        if _normalized_transform(found['transform']) != _normalized_transform(wanted.get('transform')):
            return False
        if values[0] != values[6] or values[1] != values[7]:
            return False
        if abs(values[2] - values[8]) > 0.05 or abs(values[3] - values[9]) > 0.01:
            return False
        if abs(values[4] - values[10]) > 1 or abs(values[5] - values[11]) > 1:
            return False
    return True


def toml_inline(value):
    if isinstance(value, bool):
        return 'true' if value else 'false'
    if isinstance(value, int):
        return str(value)
    if isinstance(value, float):
        if not math.isfinite(value):
            raise ValueError('Valor numérico inválido na configuração de saída')
        return repr(value)
    if isinstance(value, str):
        return json.dumps(value)
    if isinstance(value, list):
        return '[' + ', '.join(toml_inline(item) for item in value) + ']'
    if isinstance(value, dict):
        return '{ ' + ', '.join(json.dumps(str(key)) + ' = ' + toml_inline(item) for key, item in value.items()) + ' }'
    raise ValueError('Valor não suportado na configuração de saída: ' + type(value).__name__)


def outputs_ipc_table(outputs, current=None):
    table = copy.deepcopy(current) if isinstance(current, dict) else {}
    for output in outputs or []:
        if not isinstance(output, dict):
            raise ValueError('Saída inválida no layout')
        name = output.get('name') or output.get('outputId')
        if not name:
            raise ValueError('Saída sem nome no layout')
        name = str(name)
        existing = table.get(name)
        entry = copy.deepcopy(existing) if isinstance(existing, dict) else {}
        active = _is_active_output(output)
        entry['enabled'] = bool(active)
        if active:
            transform = output.get('transform')
            if str(transform).isdigit():
                index = int(transform)
                if index < 0 or index >= len(TRANSFORMS):
                    raise ValueError('Transformação Umbriel inválida: ' + name)
                transform = TRANSFORMS[index]
            if not isinstance(transform, str) or transform not in TRANSFORMS:
                raise ValueError('Transformação Umbriel inválida: ' + name)
            scale = output.get('scale')
            if isinstance(scale, bool) or not isinstance(scale, (int, float)) or not math.isfinite(float(scale)):
                raise ValueError('Escala inválida para ' + name + ': ' + str(scale))
            try:
                mode = output_mode_text(output)
                position = [int(output['x']), int(output['y'])]
            except (KeyError, TypeError, ValueError) as error:
                raise ValueError('Geometria incompleta para ' + name + ': ' + str(error)) from error
            entry.update({'mode': mode, 'position': position, 'scale': scale, 'transform': transform})
        table[name] = entry
    return table


def _command_reason(result):
    return ((result.stderr or '') + (result.stdout or '')).strip()


def apply_outputs_ipc(outputs):
    current = {}
    get_result = subprocess.run(['umbriel', 'config', 'get', 'output'], capture_output=True, text=True)
    if get_result.returncode == 0:
        current = json.loads(get_result.stdout)
        if not isinstance(current, dict):
            raise ValueError('Tabela de saídas inválida na IPC da Umbriel')
    elif _command_reason(get_result) != 'error: unknown config key: output':
        raise ValueError('Não foi possível consultar as saídas da Umbriel: ' + _command_reason(get_result))
    table = outputs_ipc_table(outputs, current)
    result = subprocess.run(['umbriel', 'config', 'set', 'output', toml_inline(table)], capture_output=True, text=True)
    if result.returncode != 0:
        reason = _command_reason(result) or ('umbriel config set exited with code ' + str(result.returncode))
        if get_result.returncode != 0:
            current_reason = _command_reason(get_result)
            if current_reason:
                reason += ' (config get output: ' + current_reason + ')'
        raise ValueError('Não foi possível aplicar as saídas pela IPC da Umbriel: ' + reason)
    return table


def ensure_outputs_applied(outputs):
    result = subprocess.run(['umbriel', 'outputs', '--json'], capture_output=True, text=True)
    if result.returncode:
        raise ValueError('Não foi possível verificar as saídas da Umbriel: ' + _command_reason(result))
    raw = json.loads(result.stdout)
    if outputs_match_request(outputs, raw):
        return False
    # Never override the active table on a failed read or after hotplug.
    actual = parse_active_outputs(raw)
    if not actual or {o['name'] for o in actual} != {o['name'] for o in outputs}:
        raise ValueError('As saídas mudaram durante a aplicação do layout')
    apply_outputs_ipc(outputs)
    return True


BLUR_NAMESPACES = [r'^hydra-(background|popupmenu|notifications|osd|toast|launcher-overlay)-.+$',
                   r'^hydra-show-keys$']

# Client shadows share the layer buffer. Keep their translucent fringe out of
# the blur mask and sample the live scene rather than only the wallpaper layer.
BLUR_IGNORE_ALPHA = 0.5


def visual_config(enabled, output_names):
    lines = ['# Hydra-owned shell surface effects.']
    namespaces = BLUR_NAMESPACES + [
        '^hydra-dock-' + re.escape(name) + '$' for name in output_names
    ]
    for namespace in namespaces:
        lines += ['', '[[layer_rule]]', 'match = { namespace = ' + json.dumps(namespace) + ' }',
                  'blur = ' + str(enabled).lower(), 'blur_optimized = false',
                  'blur_ignore_alpha = ' + str(BLUR_IGNORE_ALPHA)]
    lines += ['', '[[window_rule]]', 'match = { app_id = "^dev\\\\.noctalia\\\\.noctalia-qs$", title = "^Hydra$" }',
              'blur = ' + str(enabled).lower(), 'blur_optimized = false',
              'blur_ignore_alpha = ' + str(BLUR_IGNORE_ALPHA)]
    return '\n'.join(lines) + '\n'


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('kind', choices=['outputs', 'visual', 'theme', 'cursor'])
    parser.add_argument('value')
    parser.add_argument('--no-reload', action='store_true')
    args = parser.parse_args()
    if args.kind == 'outputs':
        outputs = json.loads(args.value)
        content = output_config(outputs)
    elif args.kind == 'visual':
        value = json.loads(args.value)
        content = visual_config(value['enabled'], value['outputs'])
    elif args.kind == 'cursor':
        size = int(args.value)
        content = '[input.cursor]\ntheme = "Hydra-Adaptive"\nsize = ' + str(size) + '\n'
    else:
        source = Path(args.value)
        if not source.is_file():
            raise ValueError('Template Umbriel não renderizado em ' + str(source)
                             + ': ative o template Umbriel em Configurações → Esquema de cores → Templates e regenere as cores')
        content = source.read_text()
    commit(args.kind, content, reload=not args.no_reload)
    if args.kind == 'outputs' and not args.no_reload:
        ensure_outputs_applied(outputs)


if __name__ == '__main__':
    try:
        main()
    except (ValueError, OSError, subprocess.SubprocessError) as error:
        print(str(error), file=__import__('sys').stderr)
        raise SystemExit(1)
