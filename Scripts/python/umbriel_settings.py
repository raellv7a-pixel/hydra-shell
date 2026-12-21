#!/usr/bin/env python3
"""Validated native settings in Hydra's owned Umbriel include."""
import json
import sys
import tomllib

import umbriel_config
from umbriel_actions import ACTION_RE

CORNERS = ('top_left', 'top_right', 'bottom_left', 'bottom_right')
SECTIONS = umbriel_config.SETTINGS_SECTIONS
OVERVIEW = {
    'zoom': 0.5, 'scroll_factor_horizontal': 1.0,
    'scroll_factor_vertical': 1.0, 'background_blur': True,
    'workspace_wallpaper': True, 'shortcuts': True,
    'shortcut_keys': '1234567890', 'titles': True,
    'close_buttons': True, 'right_button_pan': False,
}
SPREAD = {'workspace_strip': True, 'all_outputs': True, 'all_workspaces': True}
WORKSPACES = {
    'empty_above': False, 'back_and_forth': False,
    'cross_output_switch': 'focus',
}
INPUT_FOCUS = {
    'follows_mouse': 'off', 'hover_raises': True,
    'hover_raise_delay_ms': 0, 'refocus_raises': True,
}
INPUT_FOCUS_OPTIONAL = ('follows_mouse_max_scroll',)
CORNER = {'enabled': False, 'delay_ms': 500, 'action': ''}


def defaults():
    return {
        'overview': dict(OVERVIEW, spread=dict(SPREAD)),
        'workspaces': dict(WORKSPACES),
        'input': {'focus': dict(INPUT_FOCUS)},
        'screencast': {'disable_dynamic_confirmation': False},
        'hot_corners': {corner: dict(CORNER) for corner in CORNERS},
    }


def _require_bool(value, field):
    if type(value) is not bool:
        raise ValueError(field + ' deve ser booleano')


def _require_number(value, field, lo, hi, allow_int=True):
    if type(value) not in ((int, float) if allow_int else (float,)) or isinstance(value, bool) or not lo <= value <= hi:
        raise ValueError(field + ' fora do intervalo')
    return value


def validate(state):
    if not isinstance(state, dict) or set(state) != {'overview', 'workspaces', 'input', 'screencast', 'hot_corners'}:
        raise ValueError('Estado Umbriel inválido')
    overview = state['overview']
    if not isinstance(overview, dict) or set(overview) != set(OVERVIEW) | {'spread'}:
        raise ValueError('Campos da Visão Geral inválidos')
    spread = overview['spread']
    if not isinstance(spread, dict) or set(spread) != set(SPREAD):
        raise ValueError('Campos de spread inválidos')
    for field in SPREAD:
        _require_bool(spread[field], 'overview.spread.' + field)
    for field, lo, hi in (('zoom', 0.1, 0.75),
                          ('scroll_factor_horizontal', 0.1, 10.0),
                          ('scroll_factor_vertical', 0.1, 10.0)):
        _require_number(overview[field], field, lo, hi)
    for field in ('background_blur', 'workspace_wallpaper', 'shortcuts',
                  'titles', 'close_buttons', 'right_button_pan'):
        _require_bool(overview[field], field)
    keys = overview['shortcut_keys']
    if (not isinstance(keys, str) or len(keys) < 2 or
        any(ord(k) < 0x21 or ord(k) > 0x7e for k in keys) or
        len(set(keys.lower())) != len(keys)):
        raise ValueError('shortcut_keys requer dois ou mais caracteres ASCII únicos')

    workspaces = state['workspaces']
    if not isinstance(workspaces, dict) or set(workspaces) != set(WORKSPACES):
        raise ValueError('Campos de Áreas de trabalho inválidos')
    for field in ('empty_above', 'back_and_forth'):
        _require_bool(workspaces[field], 'workspaces.' + field)
    if workspaces['cross_output_switch'] not in ('focus', 'pull'):
        raise ValueError('workspaces.cross_output_switch inválido')

    input_table = state['input']
    if not isinstance(input_table, dict) or set(input_table) != {'focus'}:
        raise ValueError('Campos de entrada inválidos')
    focus = input_table['focus']
    allowed = set(INPUT_FOCUS) | set(INPUT_FOCUS_OPTIONAL)
    if not isinstance(focus, dict) or not set(INPUT_FOCUS) <= set(focus) or set(focus) - allowed:
        raise ValueError('Campos de foco do mouse inválidos')
    if focus['follows_mouse'] not in ('off', 'sloppy', 'always'):
        raise ValueError('input.focus.follows_mouse inválido')
    for field in ('hover_raises', 'refocus_raises'):
        _require_bool(focus[field], 'input.focus.' + field)
    delay = focus['hover_raise_delay_ms']
    if type(delay) is not int or not 0 <= delay <= 10000:
        raise ValueError('input.focus.hover_raise_delay_ms fora do intervalo')
    if 'follows_mouse_max_scroll' in focus:
        _require_number(focus['follows_mouse_max_scroll'], 'input.focus.follows_mouse_max_scroll', 0.0, 100.0)

    screencast = state['screencast']
    if (not isinstance(screencast, dict) or set(screencast) != {'disable_dynamic_confirmation'}
            or type(screencast['disable_dynamic_confirmation']) is not bool):
        raise ValueError('Confirmação de compartilhamento inválida')

    corners = state['hot_corners']
    if not isinstance(corners, dict) or set(corners) != set(CORNERS):
        raise ValueError('Cantos Ativos inválidos')
    for name in CORNERS:
        corner = corners[name]
        if not isinstance(corner, dict) or set(corner) != set(CORNER):
            raise ValueError('Campos de ' + name + ' inválidos')
        if type(corner['enabled']) is not bool or type(corner['delay_ms']) is not int or not 0 <= corner['delay_ms'] <= 10000:
            raise ValueError('Ativação ou atraso inválido em ' + name)
        action = corner['action']
        if (not isinstance(action, str) or (action and not ACTION_RE.fullmatch(action))
                or (corner['enabled'] and not action)):
            raise ValueError('Ação inválida em ' + name)
    return state


def _reject_unknown(mapping, allowed, path):
    unknown = sorted(set(mapping) - set(allowed))
    if unknown:
        names = [path + '.' + str(field) if path else str(field) for field in unknown]
        raise ValueError('Campo não suportado em settings.toml: ' + ', '.join(names))


def _load_owned(stored):
    if not isinstance(stored, dict):
        raise ValueError('Arquivo settings.toml inválido')
    state = defaults()
    _reject_unknown(stored, state, '')
    overview = stored.get('overview', {})
    if not isinstance(overview, dict):
        raise ValueError('Campos da Visão Geral inválidos')
    _reject_unknown(overview, set(OVERVIEW) | {'spread'}, 'overview')
    for field, value in overview.items():
        if field == 'spread':
            if not isinstance(value, dict):
                raise ValueError('Campos de spread inválidos')
            _reject_unknown(value, SPREAD, 'overview.spread')
            state['overview']['spread'].update(value)
        else:
            state['overview'][field] = value
    workspaces = stored.get('workspaces', {})
    if not isinstance(workspaces, dict):
        raise ValueError('Campos de Áreas de trabalho inválidos')
    _reject_unknown(workspaces, WORKSPACES, 'workspaces')
    state['workspaces'].update(workspaces)
    input_table = stored.get('input', {})
    if not isinstance(input_table, dict):
        raise ValueError('Campos de entrada inválidos')
    _reject_unknown(input_table, {'focus'}, 'input')
    focus = input_table.get('focus', {})
    if not isinstance(focus, dict):
        raise ValueError('Campos de foco do mouse inválidos')
    _reject_unknown(focus, set(INPUT_FOCUS) | set(INPUT_FOCUS_OPTIONAL), 'input.focus')
    state['input']['focus'].update(focus)
    screencast = stored.get('screencast', {})
    if not isinstance(screencast, dict):
        raise ValueError('Confirmação de compartilhamento inválida')
    _reject_unknown(screencast, {'disable_dynamic_confirmation'}, 'screencast')
    state['screencast'].update(screencast)
    corners = stored.get('hot_corners', {})
    if not isinstance(corners, dict):
        raise ValueError('Cantos Ativos inválidos')
    _reject_unknown(corners, CORNERS, 'hot_corners')
    for name in CORNERS:
        if name in corners:
            if not isinstance(corners[name], dict):
                raise ValueError('Campos de ' + name + ' inválidos')
            _reject_unknown(corners[name], CORNER, 'hot_corners.' + name)
            state['hot_corners'][name].update(corners[name])
    validate(state)
    return state


def generate(state, omit=()):
    validate(state)
    omitted = set(omit)
    lines = ['# Configuração nativa Umbriel gerenciada pela Hydra.']
    if 'overview' not in omitted:
        lines += ['', '[overview]']
        for field in ('zoom', 'scroll_factor_horizontal', 'scroll_factor_vertical',
                      'background_blur', 'workspace_wallpaper', 'shortcuts',
                      'shortcut_keys', 'titles', 'close_buttons', 'right_button_pan'):
            lines.append(field + ' = ' + json.dumps(state['overview'][field], ensure_ascii=False))
        lines += ['', '[overview.spread]']
        for field in SPREAD:
            lines.append(field + ' = ' + json.dumps(state['overview']['spread'][field]))
    if 'workspaces' not in omitted:
        lines += ['', '[workspaces]']
        for field in WORKSPACES:
            lines.append(field + ' = ' + json.dumps(state['workspaces'][field]))
    if 'input.focus' not in omitted:
        focus = state['input']['focus']
        lines += ['', '[input.focus]']
        for field in INPUT_FOCUS:
            lines.append(field + ' = ' + json.dumps(focus[field]))
        for field in INPUT_FOCUS_OPTIONAL:
            if field in focus:
                lines.append(field + ' = ' + json.dumps(focus[field]))
    if 'screencast' not in omitted:
        lines += ['', '[screencast]', 'disable_dynamic_confirmation = ' +
                  json.dumps(state['screencast']['disable_dynamic_confirmation'])]
    if 'hot_corners' not in omitted:
        for name in CORNERS:
            corner = state['hot_corners'][name]
            lines += ['', '[hot_corners.' + name + ']',
                      'enabled = ' + json.dumps(corner['enabled']),
                      'delay_ms = ' + str(corner['delay_ms'])]
            if corner['action']:
                lines.append('action = ' + json.dumps(corner['action'], ensure_ascii=False))
    return '\n'.join(lines) + '\n'


def current():
    directory = umbriel_config.config_dir()
    master = directory / 'config.toml'
    owned = directory / 'hydra' / 'settings.toml'
    master_text = master.read_text() if master.exists() else ''
    owned_text = owned.read_text() if owned.exists() else None
    owners, by_section, sources = umbriel_config.settings_ownership(
        master_text, directory, SECTIONS, 'settings.toml')
    state = defaults()
    if owned_text is not None:
        state = _load_owned(tomllib.loads(owned_text))
    return {
        'state': state,
        'owners': owners,
        'sectionOwners': by_section,
        'revision': umbriel_config.settings_revision(master_text, owned_text, sources),
    }


def save_state(state, expected_revision=None):
    validate(state)
    directory = umbriel_config.config_dir()
    owned = directory / 'hydra' / 'settings.toml'
    if owned.exists():
        _load_owned(tomllib.loads(owned.read_text()))
    master = directory / 'config.toml'
    master_text = master.read_text() if master.exists() else ''
    _, by_section, _ = umbriel_config.settings_ownership(
        master_text, directory, SECTIONS, 'settings.toml')
    umbriel_config.commit('settings', generate(state, omit=tuple(by_section)),
                          expected_revision=expected_revision)
    return current()


def main():
    command = sys.argv[1] if len(sys.argv) > 1 else 'state'
    if command == 'state':
        print(json.dumps(current(), ensure_ascii=False))
    elif command == 'save':
        result = save_state(validate(json.loads(sys.argv[2])),
                            sys.argv[3] if len(sys.argv) > 3 else None)
        print(json.dumps(result, ensure_ascii=False))
    else:
        raise ValueError('Comando desconhecido: ' + command)


if __name__ == '__main__':
    try:
        main()
    except (ValueError, OSError, tomllib.TOMLDecodeError) as error:
        print(str(error), file=sys.stderr)
        sys.exit(1)
