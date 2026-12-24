#!/usr/bin/env python3
"""Sparse Hydra-managed Umbriel Studio fragment (hydra/studio.toml)."""
import hashlib
import json
import math
import os
from pathlib import Path
import re
import subprocess
import sys
import tomllib
import umbriel_config
import umbriel_studio_outputs as studio_outputs


STUDIO_DOMAINS = (
    'layout', 'workspace', 'window_rule', 'layer_rule', 'scratchpad', 'animation',
    'appearance', 'colors', 'effects', 'input', 'global_shortcuts',
    'security_context_rule', 'keybinds', 'general', 'events', 'drm',
    'environment', 'output',
)

COEXIST_CONTAINERS = {
    'window_rule', 'layer_rule', 'scratchpad', 'workspace',
    'keybinds', 'input.device', 'animation.beziers',
    'animation.springs', 'effects.pool', 'effects.preset',
}

ARRAY_TABLES_PATHS = {
    ('window_rule',), ('layer_rule',), ('scratchpad',), ('workspace',),
    ('security_context_rule',), ('input', 'device'),
}

# These output leaves are owned by the display/tab monitor layout writer
# (hydra/outputs.toml); Studio only manages the advanced output options.
OUTPUT_LAYOUT_FIELDS = ('enabled', 'mode', 'position', 'scale', 'transform')

KEY_MATCH = re.compile(r'^[A-Za-z0-9_-]+$')
COLOR_MATCH = re.compile(r'^#[0-9a-fA-F]{6}(?:[0-9a-fA-F]{2})?$')
_SCHEMA = None
_SCHEMA_TREE = None


def schema_data():
    global _SCHEMA
    if _SCHEMA is None:
        result = subprocess.run(['umbriel', 'config', 'schema', '--json'], capture_output=True, text=True)
        if result.returncode:
            raise ValueError((result.stderr or result.stdout).strip() or 'Falha ao ler o schema Umbriel')
        try:
            data = json.loads(result.stdout)
        except json.JSONDecodeError as error:
            raise ValueError('Schema Umbriel inválido: ' + str(error))
        _SCHEMA = data
    return _SCHEMA


def _new_node():
    return {'option': None, 'children': {}, 'wildcard': None}


def _schema_segments(path):
    segments = []
    for part in path.split('.'):
        if part.endswith('[]'):
            segments.append(part[:-2])
            segments.append('[]')
        else:
            segments.append(part)
    return segments


def schema_tree():
    global _SCHEMA_TREE
    if _SCHEMA_TREE is None:
        root = _new_node()
        for option in schema_data().get('options', []):
            node = root
            for segment in _schema_segments(option['path']):
                if segment == '<name>':
                    if node['wildcard'] is None:
                        node['wildcard'] = _new_node()
                    node = node['wildcard']
                else:
                    node['children'].setdefault(segment, _new_node())
                    node = node['children'][segment]
            node['option'] = option
        _SCHEMA_TREE = root
    return _SCHEMA_TREE


def _is_number(value):
    return type(value) in (int, float)


def _check_range(value, option, path, errors):
    if option.get('min') is not None and value < option['min']:
        errors.append(path + ' deve ser >= ' + str(option['min']))
    if option.get('max') is not None and value > option['max']:
        errors.append(path + ' deve ser <= ' + str(option['max']))


def _check_scalar_choice(item, option, path, errors):
    values = option.get('values')
    if type(item) is int:
        _check_range(item, option, path, errors)
        return True
    if isinstance(item, str):
        if values is not None and item not in values:
            errors.append(path + ' possui valor inválido: ' + str(item))
        return True
    return False


def _validate_leaf(value, option, path, errors):
    kind = option.get('type')
    values = option.get('values')
    if kind == 'bool':
        if type(value) is not bool:
            errors.append(path + ' deve ser booleano')
    elif kind == 'int':
        if type(value) is not int:
            errors.append(path + ' deve ser inteiro')
        else:
            _check_range(value, option, path, errors)
    elif kind == 'float':
        if not _is_number(value):
            errors.append(path + ' deve ser número')
        else:
            _check_range(value, option, path, errors)
    elif kind == 'string':
        if not isinstance(value, str):
            errors.append(path + ' deve ser texto')
        elif values is not None and value not in values:
            errors.append(path + ' possui valor inválido: ' + str(value))
    elif kind == 'color':
        if not isinstance(value, str) or not COLOR_MATCH.fullmatch(value):
            errors.append(path + ' deve ser uma cor #RRGGBB ou #RRGGBBAA')
    elif kind == 'enum':
        if not isinstance(value, (str, int, float, bool)) or (values is not None and value not in values):
            errors.append(path + ' possui valor inválido')
    elif kind == 'enum_or_array':
        candidates = value if isinstance(value, list) else [value]
        if not isinstance(value, list) and isinstance(value, dict):
            errors.append(path + ' deve ser um valor ou lista de valores')
        else:
            for item in candidates:
                if values is not None and item not in values:
                    errors.append(path + ' possui valor inválido: ' + str(item))
    elif kind == 'float_array':
        if not isinstance(value, list):
            errors.append(path + ' deve ser uma lista de números')
        else:
            for item in value:
                if not _is_number(item):
                    errors.append(path + ' deve conter números')
                else:
                    _check_range(item, option, path, errors)
    elif kind == 'int_array':
        if not isinstance(value, list):
            errors.append(path + ' deve ser uma lista de inteiros')
        else:
            for item in value:
                if type(item) is not int:
                    errors.append(path + ' deve conter inteiros')
                else:
                    _check_range(item, option, path, errors)
    elif kind == 'string_array':
        if not isinstance(value, list) or any(not isinstance(item, str) for item in value):
            errors.append(path + ' deve ser uma lista de textos')
        elif values is not None:
            for item in value:
                if item not in values:
                    errors.append(path + ' possui valor inválido: ' + str(item))
    elif kind == 'int_or_string':
        if not _check_scalar_choice(value, option, path, errors):
            errors.append(path + ' deve ser inteiro ou texto')
    elif kind == 'int_or_string_array':
        if type(value) is int:
            _check_range(value, option, path, errors)
        elif isinstance(value, str):
            if values is not None and value not in values:
                errors.append(path + ' possui valor inválido: ' + str(value))
        elif isinstance(value, list):
            lower = option.get('min')
            upper = option.get('max')
            if not value or (lower is not None and len(value) < lower) or (
                    upper is not None and len(value) > upper):
                errors.append(path + ' deve conter uma lista de nomes válida')
            seen = set()
            for item in value:
                if not isinstance(item, str) or item.strip() == '':
                    errors.append(path + ' deve conter textos não vazios')
                    break
                if item in seen:
                    errors.append(path + ' possui valor duplicado: ' + item)
                    break
                seen.add(item)
        else:
            errors.append(path + ' deve ser inteiro, texto ou lista')
    elif kind == 'string_or_string_array':
        if isinstance(value, str):
            if values is not None and value not in values:
                errors.append(path + ' possui valor inválido: ' + str(value))
        elif isinstance(value, list) and all(isinstance(item, str) for item in value):
            if values is not None:
                for item in value:
                    if item not in values:
                        errors.append(path + ' possui valor inválido: ' + str(item))
        else:
            errors.append(path + ' deve ser texto ou lista de textos')
    else:
        errors.append('Tipo de schema não suportado em ' + path + ': ' + str(kind))


def _validate_table(table, node, path, errors):
    for key, value in table.items():
        if key in node['children']:
            child = node['children'][key]
        elif node.get('wildcard') is not None:
            child = node['wildcard']
        else:
            errors.append('Campo não suportado: ' + (path + '.' if path else '') + str(key))
            continue
        _validate_value(value, child, (path + '.' if path else '') + str(key), errors)


def _validate_value(value, node, path, errors):
    option = node.get('option')
    if option is None:
        if not isinstance(value, dict):
            errors.append(path + ' deve ser uma tabela')
            return
        _validate_table(value, node, path, errors)
        return
    kind = option.get('type')
    if kind == 'table':
        if not isinstance(value, dict):
            errors.append(path + ' deve ser uma tabela')
        else:
            _validate_table(value, node, path, errors)
    elif kind == 'map':
        if not isinstance(value, dict):
            errors.append(path + ' deve ser um mapa')
        elif node.get('wildcard') is not None:
            for key, child_value in value.items():
                _validate_value(child_value, node['wildcard'], path + '.' + str(key), errors)
    elif kind == 'array_of_tables':
        if not isinstance(value, list):
            errors.append(path + ' deve ser uma lista de tabelas')
        else:
            element_node = node['children'].get('[]') or _new_node()
            for index, item in enumerate(value):
                item_path = path + '[' + str(index) + ']'
                if not isinstance(item, dict):
                    errors.append(item_path + ' deve ser uma tabela')
                else:
                    _validate_table(item, element_node, item_path, errors)
    elif kind == 'string_or_table':
        if isinstance(value, str):
            pass
        elif isinstance(value, dict):
            if 'action' not in value:
                errors.append(path + '.action é obrigatório quando o valor é uma tabela')
            _validate_table(value, node, path, errors)
        else:
            errors.append(path + ' deve ser texto ou tabela')
    elif kind == 'float_or_table':
        if _is_number(value):
            _check_range(value, option, path, errors)
        elif isinstance(value, dict):
            _validate_table(value, node, path, errors)
        else:
            errors.append(path + ' deve ser número ou tabela')
    else:
        if isinstance(value, dict):
            errors.append(path + ' deve ser um valor simples, não uma tabela')
        else:
            _validate_leaf(value, option, path, errors)


def _output_layout_error(draft):
    output = draft.get('output') if isinstance(draft, dict) else None
    if not isinstance(output, dict):
        return None
    for name, table in output.items():
        if not isinstance(table, dict):
            continue
        for field in OUTPUT_LAYOUT_FIELDS:
            if field in table:
                return ('output.' + str(name) + '.' + field
                        + ' é controlada externamente pelo layout de monitores')
    return None


def validate_draft(draft):
    if not isinstance(draft, dict):
        raise ValueError('Configuração Studio inválida')
    unknown = sorted(set(draft) - set(STUDIO_DOMAINS))
    if unknown:
        raise ValueError('Seção não gerenciada pelo Studio: ' + ', '.join(unknown))
    errors = []
    root = schema_tree()
    for domain, value in draft.items():
        node = root['children'].get(domain)
        if node is None:
            errors.append('Seção desconhecida: ' + domain)
            continue
        _validate_value(value, node, domain, errors)
    layout_error = _output_layout_error(draft)
    if layout_error:
        errors.append(layout_error)
    if errors:
        shown = '; '.join(errors[:12])
        if len(errors) > 12:
            shown += '; …'
        raise ValueError('Configuração Studio inválida: ' + shown)
    return draft


def _joiner(previous, label):
    return label if not previous else previous + ', ' + label


def _walk_leaves(prefix, value, label, leaves):
    if isinstance(value, dict):
        for key, child in value.items():
            _walk_leaves(prefix + (str(key),), child, label, leaves)
        return
    if prefix[0] == 'colors' and umbriel_config.theme_owned_color(label, '.'.join(prefix)):
        return
    current = leaves.get(prefix)
    leaves[prefix] = _joiner(current, label)


def _file_label(path, directory):
    try:
        return path.resolve().relative_to(directory.resolve()).as_posix()
    except ValueError:
        return str(path)


def _reserved_scratchpad(name):
    return name == 'hydra-default' or name.startswith('hydra-edge-')


def studio_ownership(master_text, directory, owned='studio.toml'):
    """Scan every external include for precise Studio ownership and conflicts."""
    owned_path = (directory / 'hydra' / owned).resolve() if owned else None
    sources = {}
    leaves = {}
    keybinds = {}
    scratchpads = {}
    workspace_names = {}
    workspace_indexes = {}
    devices = {}
    files = []

    def collect(data, label):
        for domain in STUDIO_DOMAINS:
            if domain not in data:
                continue
            value = data[domain]
            if domain == 'keybinds':
                if isinstance(value, dict):
                    for chord in value:
                        key = str(chord)
                        keybinds[key] = _joiner(keybinds.get(key), label)
                continue
            if domain == 'scratchpad':
                if isinstance(value, list):
                    for item in value:
                        if isinstance(item, dict) and isinstance(item.get('name'), str):
                            name = item['name']
                            scratchpads[name] = _joiner(scratchpads.get(name), label)
                continue
            if domain == 'workspace':
                if isinstance(value, list):
                    for item in value:
                        if not isinstance(item, dict):
                            continue
                        name = item.get('name')
                        if isinstance(name, str):
                            workspace_names[name] = _joiner(workspace_names.get(name), label)
                        index = item.get('index')
                        if type(index) is int:
                            output = item.get('output') if isinstance(item.get('output'), str) else None
                            key = (output, index)
                            workspace_indexes[key] = _joiner(workspace_indexes.get(key), label)
                continue
            if domain in ('window_rule', 'layer_rule'):
                continue
            if domain == 'security_context_rule':
                if isinstance(value, list) and value:
                    _walk_leaves((domain,), value, label, leaves)
                continue
            if domain == 'input':
                if not isinstance(value, dict):
                    continue
                for key, child in value.items():
                    if key == 'device':
                        if isinstance(child, list):
                            for item in child:
                                if isinstance(item, dict) and isinstance(item.get('name'), str):
                                    name = item['name']
                                    devices[name] = _joiner(devices.get(name), label)
                        continue
                    _walk_leaves(('input', str(key)), child, label, leaves)
                continue
            _walk_leaves((domain,), value, label, leaves)

    def scan(text, path):
        resolved = path.resolve()
        if (owned_path is not None and resolved == owned_path) or resolved in sources:
            return
        sources[resolved] = text
        label = _file_label(resolved, directory)
        files.append(label)
        try:
            data = tomllib.loads(text)
        except tomllib.TOMLDecodeError as error:
            raise ValueError('Arquivo Umbriel inválido ' + label + ': ' + str(error))
        collect(data, label)
        includes = data.get('include', {})
        if not isinstance(includes, dict):
            raise ValueError('Include Umbriel inválido em ' + label)
        required = includes.get('files', [])
        optional = includes.get('optional', {})
        if not isinstance(required, list) or not isinstance(optional, dict):
            raise ValueError('Declaração include Umbriel inválida em ' + label)
        extra = optional.get('files', [])
        if not isinstance(extra, list):
            raise ValueError('Include optional Umbriel inválido em ' + label)
        for entry in required + extra:
            if not isinstance(entry, str):
                raise ValueError('Caminho include Umbriel inválido em ' + label)
            target = Path(os.path.expandvars(os.path.expanduser(entry)))
            if not target.is_absolute():
                target = path.parent / target
            if owned_path is not None and target.resolve() == owned_path:
                continue
            if target.exists():
                scan(target.read_text(), target)
            # Missing includes own no values here; the include editor reports
            # and repairs missing required files without disabling the page.

    scan(master_text, directory / 'config.toml')
    info = {
        'leaves': leaves,
        'keybinds': keybinds,
        'scratchpads': scratchpads,
        'workspace_names': workspace_names,
        'workspace_indexes': workspace_indexes,
        'devices': devices,
        'files': files,
    }
    owners = sorted({label for label in list(leaves.values()) + list(keybinds.values())
                     + list(scratchpads.values()) + list(workspace_names.values())
                     + list(workspace_indexes.values()) + list(devices.values())})
    return owners, info, sources


def studio_revision(master_text, owned_text, sources):
    payload = json.dumps({
        'master': master_text,
        'owned': owned_text,
        'includes': [(str(path), text) for path, text in sorted(sources.items())],
    }, ensure_ascii=False, sort_keys=True)
    return hashlib.sha256(payload.encode('utf-8')).hexdigest()


def _candidate_leaves(draft):
    leaves = {}

    def walk(prefix, value):
        if isinstance(value, dict):
            for key, child in value.items():
                walk(prefix + (str(key),), child)
            return
        leaves[prefix] = True

    for domain, value in draft.items():
        if domain in ('workspace', 'window_rule', 'layer_rule', 'scratchpad',
                      'keybinds'):
            continue
        if domain == 'input':
            if not isinstance(value, dict):
                continue
            for key, child in value.items():
                if key == 'device':
                    continue
                walk(('input', str(key)), child)
            continue
        walk((domain,), value)
    return leaves


def _prefix_related(left, right):
    size = min(len(left), len(right))
    return left[:size] == right[:size]


def find_conflicts(draft, info):
    conflicts = []
    keybinds = draft.get('keybinds')
    if isinstance(keybinds, dict):
        for chord in keybinds:
            owner = info['keybinds'].get(str(chord))
            if owner:
                conflicts.append(owner + ': keybinds.' + str(chord))
    scratchpads = draft.get('scratchpad')
    if isinstance(scratchpads, list):
        for item in scratchpads:
            if not isinstance(item, dict) or not isinstance(item.get('name'), str):
                continue
            name = item['name']
            if _reserved_scratchpad(name):
                conflicts.append('Hydra Edge Shelf: scratchpad.' + name)
            elif name in info['scratchpads']:
                conflicts.append(info['scratchpads'][name] + ': scratchpad.' + name)
    workspace = draft.get('workspace')
    if isinstance(workspace, list):
        for item in workspace:
            if not isinstance(item, dict):
                continue
            name = item.get('name')
            if isinstance(name, str) and name in info['workspace_names']:
                conflicts.append(info['workspace_names'][name] + ': workspace.' + name)
            index = item.get('index')
            if type(index) is int:
                output = item.get('output') if isinstance(item.get('output'), str) else None
                owner = info['workspace_indexes'].get((output, index))
                if owner:
                    label = 'workspace.' + str(index) + ('@' + output if output else '')
                    conflicts.append(owner + ': ' + label)
    input_table = draft.get('input')
    if isinstance(input_table, dict) and isinstance(input_table.get('device'), list):
        for item in input_table['device']:
            if not isinstance(item, dict) or not isinstance(item.get('name'), str):
                continue
            name = item['name']
            if name in info['devices']:
                conflicts.append(info['devices'][name] + ': input.device.' + name)
    for path in _candidate_leaves(draft):
        for external_path, owner in info['leaves'].items():
            if _prefix_related(path, external_path):
                dotted = '.'.join(external_path)
                conflicts.append(owner + ': ' + dotted)
                break
    seen = set()
    unique = []
    for item in conflicts:
        if item not in seen:
            seen.add(item)
            unique.append(item)
    return unique


def serialize_workspace_ownership(info):
    names = {str(name): label + ': workspace.' + str(name)
             for name, label in info['workspace_names'].items()}
    indexes = {}
    for (output, index), label in info['workspace_indexes'].items():
        field = 'workspace.' + str(index) + ('@' + output if output else '')
        indexes[str(index) + '@' + (output or '')] = label + ': ' + field
    return names, indexes


def serialize_ownership(info):
    owned = {}
    owned_paths = {}
    for path_tuple, label in info['leaves'].items():
        dotted = '.'.join(path_tuple)
        owned[dotted] = label + ': ' + dotted
        for index in range(1, len(path_tuple) + 1):
            prefix = '.'.join(path_tuple[:index])
            if prefix in COEXIST_CONTAINERS:
                continue
            owned_paths.setdefault(prefix, label)
    return owned, owned_paths


def serialize_identity_ownership(info):
    keybinds = {str(chord): label + ': keybinds.' + str(chord)
                for chord, label in info['keybinds'].items()}
    scratchpads = {str(name): label + ': scratchpad.' + str(name)
                   for name, label in info['scratchpads'].items()}
    devices = {str(name): label + ': input.device.' + str(name)
               for name, label in info['devices'].items()}
    return keybinds, scratchpads, devices


def _read_state():
    directory = umbriel_config.config_dir()
    master = directory / 'config.toml'
    owned_file = directory / 'hydra' / 'studio.toml'
    if owned_file.is_symlink() or master.is_symlink():
        raise ValueError('Recusando ler configuração Umbriel por link simbólico')
    master_text = master.read_text() if master.exists() else ''
    owned_text = owned_file.read_text() if owned_file.exists() else None
    draft = {}
    if owned_text is not None:
        try:
            draft = tomllib.loads(owned_text)
        except tomllib.TOMLDecodeError as error:
            raise ValueError('Arquivo studio.toml inválido: ' + str(error))
    validate_draft(draft)
    _, info, sources = studio_ownership(master_text, directory, 'studio.toml')
    owned, owned_paths = serialize_ownership(info)
    schema = schema_data()
    workspace_names, workspace_indexes = serialize_workspace_ownership(info)
    owned_keybinds, owned_scratchpads, owned_devices = serialize_identity_ownership(info)
    return {
        'draft': draft,
        'committed': draft,
        'options': schema.get('options', []),
        'schemaVersion': schema.get('version', ''),
        'revision': studio_revision(master_text, owned_text, sources),
        'owned': owned,
        'ownedPaths': owned_paths,
        'ownedCount': len(owned),
        'ownedWorkspaceNames': workspace_names,
        'ownedWorkspaceIndexes': workspace_indexes,
        'ownedKeybinds': owned_keybinds,
        'ownedScratchpads': owned_scratchpads,
        'ownedDevices': owned_devices,
        'files': info['files'],
        'configDir': str(directory),
        'masterFile': str(master),
        'ownedFile': str(owned_file),
    }


def current():
    return studio_outputs.current(sys.modules[__name__])


def save_state(draft, expected_revision=None, reload=True):
    studio_outputs.ensure_no_pending(sys.modules[__name__])
    validate_draft(draft)
    content = generate_toml(draft)
    umbriel_config.commit('studio', content, reload=reload, expected_revision=expected_revision)
    return current()


def save_interactive(draft, expected_revision=None, reload=True):
    return studio_outputs.save(sys.modules[__name__], draft, expected_revision, reload,
                               output_confirmation=True)


def confirm_output():
    return studio_outputs.confirm(sys.modules[__name__])


def rollback_output():
    return studio_outputs.rollback(sys.modules[__name__])


def recover_output():
    return studio_outputs.recover(sys.modules[__name__])


def _quote_key(key):
    text = str(key)
    if KEY_MATCH.fullmatch(text):
        return text
    return json.dumps(text, ensure_ascii=False)


def _dotted(parts):
    return '.'.join(_quote_key(part) for part in parts)


def _format_value(value):
    if isinstance(value, bool):
        return 'true' if value else 'false'
    if type(value) is int:
        return str(value)
    if type(value) is float:
        if not math.isfinite(value):
            raise ValueError('Número não finito não é suportado em TOML')
        text = repr(value)
        if '.' not in text and 'e' not in text and 'E' not in text:
            text += '.0'
        return text
    if isinstance(value, str):
        return json.dumps(value, ensure_ascii=False)
    if isinstance(value, list):
        return '[' + ', '.join(_format_value(item) for item in value) + ']'
    if isinstance(value, dict):
        if not value:
            return '{}'
        inner = ', '.join(_quote_key(key) + ' = ' + _format_value(item)
                          for key, item in sorted(value.items()))
        return '{ ' + inner + ' }'
    raise ValueError('Valor TOML não suportado: ' + type(value).__name__)


def _emit_mapping_entries(prefix, mapping, lines):
    for key, value in sorted(mapping.items()):
        parts = prefix + (str(key),)
        if isinstance(value, dict) and value:
            _emit_mapping_entries(parts, value, lines)
        else:
            lines.append(_dotted(parts) + ' = ' + _format_value(value))


def _emit_array_table(path, element, lines):
    if not isinstance(element, dict):
        raise ValueError('Elemento de lista de tabelas deve ser uma tabela')
    lines.append('')
    lines.append('[[' + _dotted(path) + ']]')
    _emit_mapping_entries((), element, lines)


def _emit_table(path, table, lines):
    scalars = []
    tables = []
    arrays = []
    for key, value in table.items():
        if isinstance(value, dict):
            if value:
                tables.append((key, value))
        elif isinstance(value, list):
            child_path = path + (str(key),)
            if child_path in ARRAY_TABLES_PATHS:
                if value:
                    arrays.append((key, value))
            else:
                scalars.append((key, value))
        else:
            scalars.append((key, value))
    if path:
        lines.append('')
        lines.append('[' + _dotted(path) + ']')
    for key, value in sorted(scalars):
        lines.append(_quote_key(key) + ' = ' + _format_value(value))
    for key, value in sorted(tables):
        _emit_table(path + (str(key),), value, lines)
    for key, value in sorted(arrays):
        for element in value:
            _emit_array_table(path + (str(key),), element, lines)


def _prune_empty_tables(value):
    if isinstance(value, dict):
        cleaned = {}
        for key, child in value.items():
            if isinstance(child, dict):
                child = _prune_empty_tables(child)
                if not child:
                    continue
            cleaned[key] = child
        return cleaned
    return value


def generate_toml(draft):
    layout_error = _output_layout_error(draft)
    if layout_error:
        raise ValueError('Configuração Studio inválida: ' + layout_error)
    lines = ['# Configuração nativa Umbriel gerenciada pela Hydra (Studio).']
    cleaned = _prune_empty_tables(draft) if isinstance(draft, dict) else draft
    for domain in sorted(cleaned):
        value = cleaned[domain]
        if isinstance(value, dict):
            if value:
                _emit_table((domain,), value, lines)
        elif isinstance(value, list):
            path = (domain,)
            if path in ARRAY_TABLES_PATHS:
                for element in value:
                    _emit_array_table(path, element, lines)
            elif value:
                lines.append(domain + ' = ' + _format_value(value))
        else:
            raise ValueError('Domínio Studio deve ser tabela ou lista: ' + domain)
    return '\n'.join(lines).rstrip() + '\n'


def main():
    command = sys.argv[1] if len(sys.argv) > 1 else 'state'
    if command == 'state':
        print(json.dumps(current(), ensure_ascii=False))
    elif command == 'save':
        draft = json.loads(sys.argv[2])
        revision = sys.argv[3] if len(sys.argv) > 3 else None
        result = save_interactive(draft, revision)
        print(json.dumps(result, ensure_ascii=False))
    elif command == 'confirm-output':
        print(json.dumps(confirm_output(), ensure_ascii=False))
    elif command == 'rollback-output':
        print(json.dumps(rollback_output(), ensure_ascii=False))
    elif command == 'recover':
        print(json.dumps(recover_output(), ensure_ascii=False))
    else:
        raise ValueError('Comando desconhecido: ' + command)


if __name__ == '__main__':
    try:
        main()
    except (ValueError, OSError, subprocess.SubprocessError, tomllib.TOMLDecodeError,
            json.JSONDecodeError) as error:
        print(str(error), file=sys.stderr)
        raise SystemExit(1)
