import copy
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import tomllib
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import umbriel_config
import umbriel_settings


class UmbrielSettingsTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.directory = Path(self.temp.name) / 'umbriel'
        self.directory.mkdir()
        patched = patch.object(umbriel_config, 'config_dir', return_value=self.directory)
        patched.start()
        self.addCleanup(patched.stop)
        real_run = subprocess.run
        def validate_only(command, *args, **kwargs):
            if command[:3] == ['umbriel', 'msg', 'config-reload']:
                return subprocess.CompletedProcess(command, 0, '', '')
            return real_run(command, *args, **kwargs)
        reload_patch = patch.object(umbriel_config.subprocess, 'run', side_effect=validate_only)
        reload_patch.start()
        self.addCleanup(reload_patch.stop)

    def test_overview_and_corners_save_reload_with_user_master_intact(self):
        master = self.directory / 'config.toml'
        master.write_text('[general]\nshow_cheatsheet = false\n')
        state = umbriel_settings.defaults()
        state['overview']['zoom'] = 0.65
        state['hot_corners']['top_left'] = {'enabled': True, 'delay_ms': 250,
                                              'action': 'overview-toggle'}
        umbriel_config.commit('settings', umbriel_settings.generate(state))
        self.assertEqual(umbriel_settings.current()['state'], state)
        self.assertEqual(umbriel_settings.current()['owners'], [])
        self.assertIn('show_cheatsheet = false', master.read_text())
        self.assertIn('hydra/settings.toml', master.read_text())
        stored = tomllib.loads((self.directory / 'hydra' / 'settings.toml').read_text())
        self.assertEqual(stored['hot_corners']['top_left']['action'], 'overview-toggle')

    def test_parameterized_action_uses_installed_umbriel_parser(self):
        state = umbriel_settings.defaults()
        state['hot_corners']['bottom_right'] = {
            'enabled': True, 'delay_ms': 0, 'action': 'spawn kitty -e htop'}
        umbriel_config.commit('settings', umbriel_settings.generate(state))
        self.assertEqual(umbriel_settings.current()['state']['hot_corners']['bottom_right']['action'],
                         'spawn kitty -e htop')

    def test_parameterized_workspace_action_uses_installed_umbriel_parser(self):
        state = umbriel_settings.defaults()
        state['hot_corners']['top_left'] = {
            'enabled': True, 'delay_ms': 0, 'action': 'workspace-switch 2'}
        umbriel_config.commit('settings', umbriel_settings.generate(state))
        self.assertEqual(umbriel_settings.current()['state'], state)

    def test_hot_corner_shell_command_text_is_preserved(self):
        state = umbriel_settings.defaults()
        action = """spawn printf '%s\\n' "https://example.org/a:b  c" | cat"""
        state['hot_corners']['top_left'] = {
            'enabled': True, 'delay_ms': 0, 'action': action}
        umbriel_config.commit('settings', umbriel_settings.generate(state))
        self.assertEqual(umbriel_settings.current()['state']['hot_corners']['top_left']['action'], action)

    def test_hot_corner_rejects_legacy_and_malformed_actions(self):
        for action in (None, 12, 'spawn:kitty', 'workspace-switch:1',
                       ' workspace-switch 1', 'workspace-switch ',
                       'workspace-switch\t1', 'workspace-switch 1\nwindow-close',
                       'workspace-switch 1\rwindow-close', 'workspace-switch 1\x00'):
            with self.subTest(action=action):
                state = umbriel_settings.defaults()
                state['hot_corners']['top_left']['action'] = action
                with self.assertRaisesRegex(ValueError, 'Ação inválida'):
                    umbriel_settings.generate(state)

    def test_external_ownership_blocks_save_without_modifying_user_config(self):
        master = self.directory / 'config.toml'
        personal = self.directory / 'personal.toml'
        personal.write_text('[hot_corners.top_right]\nenabled = true\naction = "overview-toggle"\n')
        master.write_text('[include]\nfiles = ["personal.toml"]\n\n[general]\nshow_cheatsheet = false\n')
        original = master.read_bytes()
        self.assertIn('personal.toml', str(umbriel_settings.current()['owners']))
        with self.assertRaisesRegex(ValueError, 'controlada externamente'):
            umbriel_config.commit('settings', umbriel_settings.generate(umbriel_settings.defaults()))
        self.assertEqual(master.read_bytes(), original)
        self.assertFalse((self.directory / 'hydra' / 'settings.toml').exists())

    def test_screencast_external_ownership_preserves_native_confirmation(self):
        master = self.directory / 'config.toml'
        original = '[screencast]\ndisable_dynamic_confirmation = false # native protection\n'
        master.write_text(original)
        update = umbriel_settings.defaults()
        update['screencast']['disable_dynamic_confirmation'] = True
        with self.assertRaisesRegex(ValueError, 'controlada externamente'):
            umbriel_config.commit('settings', umbriel_settings.generate(update))
        self.assertEqual(master.read_text(), original)
        self.assertFalse((self.directory / 'hydra' / 'settings.toml').exists())

    def test_invalid_values_and_incomplete_actions_are_rejected(self):
        for section, key, value in [('overview', 'zoom', 0.01),
                                    ('overview', 'shortcut_keys', 'Aa'),
                                    ('hot_corners.top_left', 'delay_ms', 10001),
                                    ('hot_corners.top_left', 'action', 'workspace-switch:')]:
            state = copy.deepcopy(umbriel_settings.defaults())
            if section.startswith('hot_corners.'):
                state['hot_corners'][section.split('.')[1]][key] = value
            else:
                state[section][key] = value
            with self.assertRaises(ValueError):
                umbriel_settings.generate(state)
        state = umbriel_settings.defaults()
        state['hot_corners']['top_left']['enabled'] = True
        with self.assertRaisesRegex(ValueError, 'Ação inválida'):
            umbriel_settings.generate(state)

    def test_reload_failure_restores_owned_settings_and_master(self):
        original = umbriel_settings.defaults()
        umbriel_config.commit('settings', umbriel_settings.generate(original))
        master = self.directory / 'config.toml'
        owned = self.directory / 'hydra' / 'settings.toml'
        before = (master.read_bytes(), owned.read_bytes())
        update = copy.deepcopy(original)
        update['overview']['zoom'] = 0.7
        real_run = umbriel_config.subprocess.run
        def fail_reload(command, *args, **kwargs):
            if command[:3] == ['umbriel', 'msg', 'config-reload']:
                return subprocess.CompletedProcess(command, 1, '', 'reload refused')
            return real_run(command, *args, **kwargs)
        with patch.object(umbriel_config.subprocess, 'run', side_effect=fail_reload):
            with self.assertRaisesRegex(ValueError, 'reload refused'):
                umbriel_config.commit('settings', umbriel_settings.generate(update))
        self.assertEqual((master.read_bytes(), owned.read_bytes()), before)
        self.assertEqual(umbriel_settings.current()['state'], original)

    def test_external_include_change_during_validation_aborts_without_install(self):
        master = self.directory / 'config.toml'
        master.write_text('[include]\nfiles = ["personal.toml"]\n')
        personal = self.directory / 'personal.toml'
        personal.write_text('[general]\nshow_cheatsheet = false\n')
        original = master.read_bytes()
        run = umbriel_config.subprocess.run
        def change_during_validate(command, *args, **kwargs):
            result = run(command, *args, **kwargs)
            if command[:3] == ['umbriel', 'config', 'validate']:
                personal.write_text('[general]\nshow_cheatsheet = true\n')
            return result
        with patch.object(umbriel_config.subprocess, 'run', side_effect=change_during_validate):
            with self.assertRaisesRegex(ValueError, 'alterado durante'):
                umbriel_config.commit('settings', umbriel_settings.generate(umbriel_settings.defaults()))
        self.assertEqual(master.read_bytes(), original)
        self.assertFalse((self.directory / 'hydra' / 'settings.toml').exists())

    def test_stale_snapshot_cannot_overwrite_externally_changed_owned_file(self):
        initial = umbriel_settings.defaults()
        umbriel_config.commit('settings', umbriel_settings.generate(initial))
        stale_revision = umbriel_settings.current()['revision']
        changed = copy.deepcopy(initial)
        changed['overview']['zoom'] = 0.6
        umbriel_config.commit('settings', umbriel_settings.generate(changed))
        owned = self.directory / 'hydra' / 'settings.toml'
        original = owned.read_bytes()
        stale_edit = copy.deepcopy(initial)
        stale_edit['overview']['zoom'] = 0.7
        with self.assertRaisesRegex(ValueError, 'mudou desde a leitura'):
            umbriel_config.commit('settings', umbriel_settings.generate(stale_edit),
                                  expected_revision=stale_revision)
        self.assertEqual(owned.read_bytes(), original)
        self.assertEqual(umbriel_settings.current()['state'], changed)

    def test_new_native_sections_roundtrip_and_optional_scroll_absence(self):
        state = umbriel_settings.defaults()
        state['overview'].update(titles=False, close_buttons=False, right_button_pan=True)
        state['overview']['spread'].update(workspace_strip=False, all_outputs=False,
                                           all_workspaces=False)
        state['workspaces'].update(empty_above=True, back_and_forth=True,
                                   cross_output_switch='pull')
        state['input']['focus'].update(follows_mouse='sloppy', hover_raises=False,
                                       hover_raise_delay_ms=250, refocus_raises=False)
        umbriel_config.commit('settings', umbriel_settings.generate(state))
        loaded = umbriel_settings.current()['state']
        self.assertEqual(loaded, state)
        self.assertNotIn('follows_mouse_max_scroll', loaded['input']['focus'])
        owned = self.directory / 'hydra' / 'settings.toml'
        self.assertNotIn('follows_mouse_max_scroll', owned.read_text())
        state['input']['focus']['follows_mouse_max_scroll'] = 42.5
        umbriel_config.commit('settings', umbriel_settings.generate(state))
        self.assertEqual(umbriel_settings.current()['state']['input']['focus']
                         ['follows_mouse_max_scroll'], 42.5)
        self.assertIn('follows_mouse_max_scroll = 42.5', owned.read_text())
        state['input']['focus'].pop('follows_mouse_max_scroll')
        umbriel_config.commit('settings', umbriel_settings.generate(state))
        self.assertNotIn('follows_mouse_max_scroll', owned.read_text())
        self.assertEqual(umbriel_settings.current()['state'], state)

    def test_legacy_owned_settings_loads_defaults_without_rewriting_file(self):
        master = self.directory / 'config.toml'
        master.write_text('[general]\nshow_cheatsheet = false\n')
        owned = self.directory / 'hydra' / 'settings.toml'
        owned.parent.mkdir(parents=True)
        old = (
            '[overview]\n'
            'zoom = 0.6\n'
            'scroll_factor_horizontal = 1.0\n'
            'scroll_factor_vertical = 1.0\n'
            'background_blur = false\n'
            'workspace_wallpaper = true\n'
            'shortcuts = true\n'
            'shortcut_keys = "1234567890"\n\n'
            '[screencast]\n'
            'disable_dynamic_confirmation = false\n'
        )
        owned.write_text(old)
        master_before = master.read_bytes()
        owned_before = owned.read_bytes()
        result = umbriel_settings.current()
        self.assertEqual(result['owners'], [])
        self.assertEqual(result['state']['overview']['zoom'], 0.6)
        self.assertTrue(result['state']['overview']['titles'])
        self.assertTrue(result['state']['overview']['spread']['workspace_strip'])
        self.assertEqual(result['state']['workspaces']['cross_output_switch'], 'focus')
        self.assertEqual(result['state']['input']['focus']['follows_mouse'], 'off')
        self.assertNotIn('follows_mouse_max_scroll', result['state']['input']['focus'])
        self.assertEqual(master.read_bytes(), master_before)
        self.assertEqual(owned.read_bytes(), owned_before)

    def test_external_input_keyboard_does_not_own_or_block_input_focus(self):
        personal = self.directory / 'personal.toml'
        personal.write_text(
            '# keyboard stays user owned\n'
            '[input.keyboard]\n'
            'layout = "us"\n'
            'repeat_delay = 400\n'
        )
        master = self.directory / 'config.toml'
        master.write_text('[include]\nfiles = ["personal.toml"]\n')
        original_personal = personal.read_bytes()
        state_info = umbriel_settings.current()
        self.assertEqual(state_info['owners'], [])
        self.assertEqual(state_info['sectionOwners'], {})
        state = copy.deepcopy(state_info['state'])
        state['overview']['zoom'] = 0.62
        state['input']['focus'].update(follows_mouse='always', hover_raise_delay_ms=100,
                                       follows_mouse_max_scroll=8.0)
        umbriel_settings.save_state(state, state_info['revision'])
        stored = tomllib.loads((self.directory / 'hydra' / 'settings.toml').read_text())
        self.assertEqual(stored['overview']['zoom'], 0.62)
        self.assertEqual(stored['input']['focus']['follows_mouse'], 'always')
        self.assertEqual(stored['input']['focus']['follows_mouse_max_scroll'], 8.0)
        self.assertEqual(personal.read_bytes(), original_personal)
        loaded = umbriel_settings.current()
        self.assertEqual(loaded['state']['input']['focus']['hover_raise_delay_ms'], 100)
        self.assertEqual(loaded['state']['input']['focus']['follows_mouse_max_scroll'], 8.0)
        self.assertNotIn('keyboard', loaded['state']['input'])
        self.assertEqual(loaded['owners'], [])

    def test_external_workspaces_and_input_focus_block_only_their_sections(self):
        personal = self.directory / 'personal.toml'
        personal.write_text(
            '[workspaces]\n'
            'empty_above = true\n'
            'back_and_forth = true\n'
            'cross_output_switch = "pull"\n\n'
            '[input.focus]\n'
            'follows_mouse = "sloppy"\n'
            'hover_raises = false\n'
            'hover_raise_delay_ms = 0\n'
            'refocus_raises = true\n'
        )
        master = self.directory / 'config.toml'
        master.write_text('[include]\nfiles = ["personal.toml"]\n')
        original_personal = personal.read_bytes()
        info = umbriel_settings.current()
        self.assertEqual(set(info['sectionOwners']), {'workspaces', 'input.focus'})
        self.assertIn('personal.toml', str(info['sectionOwners']['workspaces']))
        self.assertIn('personal.toml', str(info['sectionOwners']['input.focus']))
        self.assertNotIn('overview', info['sectionOwners'])
        state = copy.deepcopy(info['state'])
        state['overview'].update(zoom=0.7, titles=False)
        state['hot_corners']['top_left'] = {'enabled': True, 'delay_ms': 250,
                                              'action': 'overview-toggle'}
        umbriel_settings.save_state(state, info['revision'])
        owned = tomllib.loads((self.directory / 'hydra' / 'settings.toml').read_text())
        self.assertEqual(owned['overview']['zoom'], 0.7)
        self.assertFalse(owned['overview']['titles'])
        self.assertIn('hot_corners', owned)
        self.assertNotIn('workspaces', owned)
        self.assertNotIn('input', owned)
        self.assertEqual(personal.read_bytes(), original_personal)
        self.assertEqual(set(umbriel_settings.current()['sectionOwners']),
                         {'workspaces', 'input.focus'})
        with self.assertRaisesRegex(ValueError, 'controlada externamente'):
            umbriel_config.commit(
                'settings', umbriel_settings.generate(umbriel_settings.defaults()))

    def test_owned_settings_reject_unsupported_fields_without_touching_file(self):
        master = self.directory / 'config.toml'
        master.write_text('[include]\nfiles = ["hydra/settings.toml"]\n')
        owned = self.directory / 'hydra' / 'settings.toml'
        owned.parent.mkdir(parents=True, exist_ok=True)
        base = umbriel_settings.generate(umbriel_settings.defaults())
        cases = [
            (base + '\n[future]\nenabled = true\n', 'future'),
            (base + '\n[input.keyboard]\nlayout = "us"\n', 'input.keyboard'),
            (base + '\n[hot_corners.center]\nenabled = true\n', 'hot_corners.center'),
            (base.replace('[overview]\n', '[overview]\nfuture = 1\n'), 'overview.future'),
            (base.replace('[hot_corners.top_left]\n',
                          '[hot_corners.top_left]\nextra = true\n'),
             'hot_corners.top_left.extra'),
        ]
        master_before = master.read_bytes()
        for content, field in cases:
            with self.subTest(field=field):
                owned.write_text(content)
                owned_before = owned.read_bytes()
                with self.assertRaisesRegex(ValueError, re.escape(field)):
                    umbriel_settings.current()
                with self.assertRaisesRegex(ValueError, re.escape(field)):
                    umbriel_settings.save_state(umbriel_settings.defaults())
                self.assertEqual(owned.read_bytes(), owned_before)
                self.assertEqual(master.read_bytes(), master_before)

    def test_master_input_keyboard_does_not_block_owned_input_focus(self):
        master = self.directory / 'config.toml'
        master.write_text('[input.keyboard]\nlayout = "us"\n')
        info = umbriel_settings.current()
        self.assertEqual(info['owners'], [])
        self.assertEqual(info['sectionOwners'], {})
        state = copy.deepcopy(info['state'])
        state['input']['focus']['follows_mouse'] = 'always'
        umbriel_settings.save_state(state, info['revision'])
        stored = tomllib.loads((self.directory / 'hydra' / 'settings.toml').read_text())
        self.assertEqual(stored['input']['focus']['follows_mouse'], 'always')
        self.assertIn('[input.keyboard]', master.read_text())

    def test_external_workspaces_does_not_block_input_focus_page(self):
        personal = self.directory / 'personal.toml'
        personal.write_text('[workspaces]\nempty_above = true\n')
        master = self.directory / 'config.toml'
        master.write_text('[include]\nfiles = ["personal.toml"]\n')
        original_personal = personal.read_bytes()
        info = umbriel_settings.current()
        self.assertEqual(set(info['sectionOwners']), {'workspaces'})
        state = copy.deepcopy(info['state'])
        state['input']['focus'].update(follows_mouse='sloppy', hover_raises=False)
        umbriel_settings.save_state(state, info['revision'])
        owned = tomllib.loads((self.directory / 'hydra' / 'settings.toml').read_text())
        self.assertNotIn('workspaces', owned)
        self.assertEqual(owned['input']['focus']['follows_mouse'], 'sloppy')
        self.assertFalse(owned['input']['focus']['hover_raises'])
        self.assertEqual(personal.read_bytes(), original_personal)

    def test_invalid_new_native_values_are_rejected(self):
        cases = [
            ('overview', 'titles', 'true'),
            ('overview', 'close_buttons', 1),
            ('overview', 'right_button_pan', None),
            ('overview.spread', 'workspace_strip', 1),
            ('overview.spread', 'all_outputs', 'false'),
            ('overview.spread', 'all_workspaces', None),
            ('workspaces', 'empty_above', 0),
            ('workspaces', 'back_and_forth', 'true'),
            ('workspaces', 'cross_output_switch', 'other'),
            ('input.focus', 'follows_mouse', 'hover'),
            ('input.focus', 'hover_raises', 1),
            ('input.focus', 'hover_raise_delay_ms', -1),
            ('input.focus', 'hover_raise_delay_ms', 10001),
            ('input.focus', 'hover_raise_delay_ms', True),
            ('input.focus', 'refocus_raises', None),
            ('input.focus', 'follows_mouse_max_scroll', -0.1),
            ('input.focus', 'follows_mouse_max_scroll', 100.1),
            ('input.focus', 'follows_mouse_max_scroll', '10'),
        ]
        for section, key, value in cases:
            with self.subTest(section=section, key=key, value=value):
                state = copy.deepcopy(umbriel_settings.defaults())
                if section == 'overview.spread':
                    state['overview']['spread'][key] = value
                elif section == 'input.focus':
                    state['input']['focus'][key] = value
                else:
                    state[section][key] = value
                with self.assertRaises(ValueError):
                    umbriel_settings.generate(state)
        state = copy.deepcopy(umbriel_settings.defaults())
        state['input']['focus']['follows_mouse_max_scroll'] = 100
        umbriel_settings.generate(state)
        missing = copy.deepcopy(umbriel_settings.defaults())
        del missing['input']['focus']['hover_raises']
        with self.assertRaises(ValueError):
            umbriel_settings.generate(missing)


if __name__ == '__main__':
    unittest.main()
