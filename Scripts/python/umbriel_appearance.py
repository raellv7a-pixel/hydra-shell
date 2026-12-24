#!/usr/bin/env python3
"""Read Umbriel Appearance template sources and border reconciliation helpers.

Draft edits never write here: Studio commits reconcile the committed manual
border keys transactionally through umbriel_config.commit().
"""
import argparse
import json
import os
import re
import sys
import tomllib
from pathlib import Path

import umbriel_config
import umbriel_effects


BORDER_KEYS = ('focused', 'unfocused', 'outer')
PALETTE_KEYS = ('accent_primary', 'accent_secondary', 'warning', 'error')
INHERITED = '# Hydra inherited: '
COLOR_MATCH = re.compile(r'^#[0-9a-fA-F]{6}(?:[0-9a-fA-F]{2})?$')


def cache_directory():
    value = os.environ.get('HYDRA_CACHE_DIR', '')
    if value.startswith('/'):
        return Path(value)
    xdg = os.environ.get('XDG_CACHE_HOME', '')
    base = Path(xdg) if xdg.startswith('/') else Path.home() / '.cache'
    return base / 'hydra'


def normalize_color(value):
    if not isinstance(value, str):
        return ''
    text = value.strip()
    if not COLOR_MATCH.fullmatch(text):
        return ''
    if len(text) == 7:
        text += 'ff'
    return text.lower()


def border_from_data(data):
    if not isinstance(data, dict):
        return {}
    colors = data.get('colors')
    border = colors.get('border') if isinstance(colors, dict) else None
    if not isinstance(border, dict):
        return {}
    result = {}
    for key in BORDER_KEYS:
        value = normalize_color(border.get(key))
        if value:
            result[key] = value
    return result


def manual_border_keys(data):
    """Return the committed/draft border keys explicitly owned by Studio."""
    if not isinstance(data, dict):
        return []
    colors = data.get('colors')
    border = colors.get('border') if isinstance(colors, dict) else None
    if not isinstance(border, dict):
        return []
    return [key for key in BORDER_KEYS if normalize_color(border.get(key))]


def read_cache_border():
    path = cache_directory() / 'umbriel-theme.toml'
    try:
        if path.is_symlink() or not path.is_file():
            return {}
        return border_from_data(tomllib.loads(path.read_text(encoding='utf8')))
    except (OSError, UnicodeDecodeError, tomllib.TOMLDecodeError):
        return {}


def header_path(statement):
    stripped = statement.strip()
    if not stripped.startswith('[') or stripped.startswith('[['):
        return None
    probe = tomllib.loads(statement + '\n__hydra_probe = 0\n')
    path = []
    while isinstance(probe, dict) and '__hydra_probe' not in probe:
        key = next(iter(probe))
        path.append(key)
        probe = probe[key]
    return tuple(path)


def assignment_path(statement, section):
    stripped = statement.strip()
    if not stripped or stripped.startswith('#') or stripped.startswith('['):
        return None
    try:
        parsed = tomllib.loads(statement)
    except tomllib.TOMLDecodeError:
        return None
    path = list(section)
    while isinstance(parsed, dict) and len(parsed) == 1:
        key = next(iter(parsed))
        path.append(key)
        parsed = parsed[key]
    return tuple(path)


def replace_border(text, desired):
    """Rewrite only the [colors.border] content while preserving every other byte."""
    data = tomllib.loads(text)
    statements = list(umbriel_config.statements(text))
    headers = []
    for index, (start, end, statement) in enumerate(statements):
        stripped = statement.strip()
        if stripped.startswith('[') and not stripped.startswith('[['):
            path = header_path(statement)
            if path is not None:
                headers.append((index, path, start))
    header_ranges = {}
    for position, (index, path, start) in enumerate(headers):
        end = headers[position + 1][2] if position + 1 < len(headers) else len(text)
        header_ranges[index] = (start, end)

    ranges = []
    insertion = None
    for index, path, start in headers:
        if path == ('colors', 'border') or path[:2] == ('colors', 'border'):
            if insertion is None:
                insertion = start
            ranges.append(header_ranges[index])

    current_section = ()
    for index, (start, end, statement) in enumerate(statements):
        stripped = statement.strip()
        if stripped.startswith('['):
            path = header_path(statement)
            if path is not None:
                current_section = path
            continue
        if not stripped or stripped.startswith('#'):
            continue
        path = assignment_path(statement, current_section)
        if not path or len(path) < 2 or path[:2] != ('colors', 'border'):
            continue
        if any(left <= start < right for left, right in ranges):
            continue
        ranges.append((start, end))
        if insertion is None:
            next_start = len(text)
            for header_index, _, header_start in headers:
                if header_index > index:
                    next_start = header_start
                    break
            insertion = next_start

    merged = []
    for left, right in sorted(ranges):
        if merged and left <= merged[-1][1]:
            merged[-1] = (merged[-1][0], max(merged[-1][1], right))
        else:
            merged.append((left, right))

    block = ''
    if desired:
        lines = ['[colors.border]']
        for key in BORDER_KEYS:
            if key in desired:
                lines.append(key + ' = ' + json.dumps(desired[key]))
        block = '\n'.join(lines) + '\n'

    if block and insertion is None:
        colors_header = next(((index, start) for index, path, start in headers if path == ('colors',)), None)
        if colors_header is not None:
            next_start = len(text)
            for header_index, _, header_start in headers:
                if header_index > colors_header[0]:
                    next_start = header_start
                    break
            insertion = next_start
        else:
            insertion = len(text)

    result = ''
    cursor = 0
    for left, right in merged:
        result += text[cursor:left]
        cursor = right
    result += text[cursor:]

    if block:
        if insertion is None:
            insertion = len(text)
        shift = 0
        for left, right in merged:
            if right <= insertion:
                shift += right - left
            elif left < insertion:
                shift += insertion - left
        position = max(0, min(len(result), insertion - shift))
        prefix = result[:position]
        suffix = result[position:]
        if prefix and not prefix.endswith('\n'):
            prefix += '\n'
        if prefix and not prefix.endswith('\n\n'):
            prefix += '\n'
        if suffix and not suffix.startswith('\n'):
            block += '\n'
        result = prefix + block + suffix

    expected = tomllib.loads(text)
    colors = expected.setdefault('colors', {})
    if desired:
        colors['border'] = {key: desired[key] for key in BORDER_KEYS if key in desired}
    else:
        colors.pop('border', None)
        if not colors:
            expected.pop('colors', None)
    if tomllib.loads(result) != expected:
        raise ValueError('Não foi possível preservar a configuração ao atualizar [colors.border]')
    return result


def reconcile_palette(text, studio):
    """Suspend only overridden assignments, retaining defaults even without a cache."""
    colors = studio.get('colors', {})
    manual = {key for key in PALETTE_KEYS if key in colors}
    if not manual and INHERITED not in text:
        return text
    expected = tomllib.loads(text)
    palette = expected.get('colors', {})
    section = ()
    edits = []
    for start, end, statement in umbriel_config.statements(text):
        if statement.lstrip().startswith('['):
            section = header_path(statement)
            continue
        if section != ('colors',):
            continue
        inherited = statement.startswith(INHERITED)
        assignment = statement.removeprefix(INHERITED)
        path = assignment_path(assignment, section)
        if not path or len(path) != 2 or path[1] not in PALETTE_KEYS:
            continue
        key = path[1]
        if inherited == (key in manual):
            continue
        if inherited:
            value = tomllib.loads(assignment)[key]
            if not normalize_color(value):
                raise ValueError('Invalid inherited Umbriel color: ' + key)
            palette[key] = value
            edits.append((start, end, assignment))
        else:
            palette.pop(key)
            edits.append((start, end, INHERITED + assignment))
    for start, end, replacement in reversed(edits):
        text = text[:start] + replacement + text[end:]
    if manual.intersection(palette) or tomllib.loads(text) != expected:
        raise ValueError('Cannot safely reconcile Umbriel theme palette')
    return text


def reconcile_theme_text(text, manual_keys):
    """Keep automatic theme border keys current while releasing Studio-owned keys."""
    data = tomllib.loads(text)
    old_border = border_from_data(data)
    source = dict(old_border)
    source.update(read_cache_border())
    manual = set(manual_keys)
    desired = {key: source[key] for key in BORDER_KEYS
               if key in source and key not in manual}
    if desired == old_border:
        return text
    return replace_border(text, desired)


def filter_theme_text(text, manual_keys):
    """Apply a rendered template without reclaiming Studio-owned border keys."""
    manual = set(manual_keys)
    if not manual:
        return text
    data = tomllib.loads(text)
    border = border_from_data(data)
    desired = {key: value for key, value in border.items() if key not in manual}
    if desired == border:
        return text
    return replace_border(text, desired)


def config_sources(master):
    """Read master and every resolvable include in include order (read-only)."""
    sources = []
    seen = set()

    def scan(path):
        try:
            resolved = path.resolve()
        except OSError:
            return
        if resolved in seen:
            return
        seen.add(resolved)
        if not resolved.is_file():
            return
        try:
            text = resolved.read_text(encoding='utf8')
            data = tomllib.loads(text)
        except (OSError, UnicodeDecodeError, tomllib.TOMLDecodeError):
            return
        sources.append((resolved, data))
        includes = data.get('include')
        if not isinstance(includes, dict):
            return
        required = includes.get('files', [])
        extra = includes.get('optional', {})
        files = []
        if isinstance(required, list):
            files.extend(required)
        if isinstance(extra, dict) and isinstance(extra.get('files'), list):
            files.extend(extra['files'])
        for entry in files:
            if not isinstance(entry, str):
                continue
            target = Path(os.path.expandvars(os.path.expanduser(entry)))
            if not target.is_absolute():
                target = resolved.parent / target
            scan(target)

    scan(master)
    return sources


def discover_payload():
    directory = umbriel_config.config_dir()
    master = directory / 'config.toml'
    owned_studio = (directory / 'hydra' / 'studio.toml').resolve()
    presets = {}
    border = ''
    for path, data in config_sources(master):
        if path == owned_studio:
            continue
        effects = data.get('effects')
        if not isinstance(effects, dict):
            continue
        if isinstance(effects.get('border'), str):
            border = effects['border']
        preset_map = effects.get('preset')
        if not isinstance(preset_map, dict):
            continue
        for raw_name, raw in preset_map.items():
            if not isinstance(raw_name, str):
                continue
            name = raw_name.strip()
            if not name:
                continue
            if not isinstance(raw, dict):
                presets.pop(name, None)
                continue
            preset = umbriel_effects.sanitize_preset(raw)
            if preset is None:
                presets.pop(name, None)
                continue
            shader_value = raw.get('shader')
            shader = umbriel_effects._resolve_shader(shader_value, path.parent)
            if shader:
                preset['shader'] = shader
            else:
                preset.pop('shader', None)
            presets[name] = preset
    return {
        'border': border,
        'presets': [{'name': name, 'preset': presets[name]} for name in sorted(presets)]
    }


def main(argv=None):
    parser = argparse.ArgumentParser(description='Umbriel Appearance template discovery')
    parser.add_argument('command', choices=['discover'])
    args = parser.parse_args(argv)
    if args.command == 'discover':
        print(json.dumps(discover_payload(), ensure_ascii=False))


if __name__ == '__main__':
    try:
        main()
    except (ValueError, OSError, tomllib.TOMLDecodeError, json.JSONDecodeError) as error:
        print(str(error), file=sys.stderr)
        raise SystemExit(1)
