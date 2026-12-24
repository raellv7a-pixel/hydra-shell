import io
import json
import subprocess
from pathlib import Path
import tempfile
import tomllib
import unittest
from unittest.mock import patch

import sys
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import umbriel_keybinds as binds


class UmbrielKeybindsTests(unittest.TestCase):
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory()
        self.addCleanup(self.directory.cleanup)
        self.config_dir = Path(self.directory.name) / "umbriel"
        self.config_dir.mkdir()
        for name, path in (("CONFIG_DIR", self.config_dir), ("MASTER", self.config_dir / "config.toml"),
                           ("OWNED", self.config_dir / "hydra" / "keybinds.toml"),
                           ("STATE", self.config_dir / "hydra" / "keybinds.json")):
            replacing = patch.object(binds, name, path)
            replacing.start()
            self.addCleanup(replacing.stop)
        real_run = subprocess.run
        self.real_run = real_run
        def validate_only(command, *args, **kwargs):
            if command[:3] == ["umbriel", "msg", "config-reload"]:
                return subprocess.CompletedProcess(command, 0, "", "")
            return real_run(command, *args, **kwargs)
        reload_patch = patch.object(binds.subprocess, "run", side_effect=validate_only)
        reload_patch.start()
        self.addCleanup(reload_patch.stop)

    def test_fresh_offline_provision_validates_all_defaults_with_official_space_syntax(self):
        with (patch.object(sys, 'argv', ['umbriel_keybinds.py', 'provision']),
              patch.object(binds.subprocess, 'run', self.real_run),
              patch.dict(binds.os.environ, {'XDG_RUNTIME_DIR': self.directory.name})):
            binds.os.environ.pop('UMBRIEL_SOCKET', None)
            binds.main()
        actions = {
            key: value['action']
            for key, value in tomllib.loads(binds.OWNED.read_text())['keybinds'].items()
        }
        self.assertEqual(actions['Mod+Space'], 'spawn qs -c hydra-shell ipc call launcher toggle')
        self.assertEqual(actions['Mod+Return'], 'spawn kitty')
        self.assertEqual(actions['Mod+Shift+O'], 'workspace-set-layout toggle')
        self.assertEqual(actions['Mod+Alt+Space'], 'scratchpad-toggle hydra-default')
        self.assertEqual(actions['Mod+Shift+Space'], 'window-move-to-scratchpad hydra-default')
        self.assertEqual(actions['Mod+Tab'], 'scratchpad-focus-next hydra-default')
        for number in range(1, 10):
            self.assertEqual(actions[f'Mod+{number}'], f'workspace-switch {number}')
            self.assertEqual(actions[f'Mod+Shift+{number}'], f'window-move-to-workspace {number}')
        self.assertEqual(binds.current_state(), binds.defaults())

    def test_runtime_provision_with_unavailable_socket_rolls_back_new_files(self):
        with (patch.object(sys, 'argv', ['umbriel_keybinds.py', 'provision']),
              patch.object(binds.subprocess, 'run', self.real_run),
              patch.dict(binds.os.environ, {
                  'XDG_RUNTIME_DIR': self.directory.name,
                  'UMBRIEL_SOCKET': str(self.config_dir / 'unavailable.sock')})):
            with self.assertRaises(ValueError):
                binds.main()
        self.assertFalse(binds.MASTER.exists())
        self.assertFalse(binds.OWNED.exists())
        self.assertFalse(binds.STATE.exists())

    def test_save_and_sync_without_compositor_require_reload_and_restore_files(self):
        binds.commit(binds.defaults(), edge_apps=[])
        previous = (binds.MASTER.read_bytes(), binds.OWNED.read_bytes(), binds.STATE.read_bytes())
        state = binds.defaults()
        state['overrides']['app.files'] = {'action': 'kitty'}
        commands = (
            ['umbriel_keybinds.py', 'save', json.dumps(state)],
            ['umbriel_keybinds.py', 'sync', '["org.kde.dolphin.desktop"]'],
        )
        for command in commands:
            with self.subTest(command=command[1]):
                with (patch.object(sys, 'argv', command),
                      patch.object(binds.subprocess, 'run', self.real_run),
                      patch.dict(binds.os.environ, {'XDG_RUNTIME_DIR': self.directory.name})):
                    binds.os.environ.pop('UMBRIEL_SOCKET', None)
                    with self.assertRaises(ValueError):
                        binds.main()
                self.assertEqual(
                    (binds.MASTER.read_bytes(), binds.OWNED.read_bytes(), binds.STATE.read_bytes()),
                    previous)

    def test_umbriel_arguments_are_preserved_and_validated_officially(self):
        state = binds.defaults()
        action = 'workspace-set-layout toggle scrolling dwindle'
        state['overrides']['umbriel.layout'] = {'action': action}
        binds.commit(state)
        rendered = tomllib.loads(binds.OWNED.read_text())
        self.assertEqual(rendered['keybinds']['Mod+Shift+O']['action'], action)
        self.assertEqual(binds.current_state(), state)

    def test_command_shell_text_is_not_reinterpreted(self):
        state = binds.defaults()
        command = """printf '%s\\n' "https://example.org/a:b  c" | cat > "$HOME/output name" """
        state['overrides']['app.terminal'] = {'action': command}
        binds.commit(state)
        rendered = tomllib.loads(binds.OWNED.read_text())
        self.assertEqual(rendered['keybinds']['Mod+Return']['action'], 'spawn ' + command)
        self.assertEqual(binds.current_state(), state)

    def test_malformed_umbriel_actions_are_rejected_without_normalizing_them(self):
        for action in (None, 12, '', 'workspace-switch:1', 'spawn:kitty',
                       ' workspace-switch 1', 'window-close ', 'workspace-switch  ',
                       'workspace-switch\t1', 'workspace-switch 1\nwindow-close',
                       'workspace-switch 1\rwindow-close', 'workspace-switch 1\x00'):
            with self.subTest(action=action):
                state = binds.defaults()
                state['overrides']['app.terminal'] = {'type': 'umbriel', 'action': action}
                with self.assertRaisesRegex(ValueError, 'Ação Umbriel inválida'):
                    binds.validate_state(state)

    def test_malformed_hydra_actions_remain_rejected(self):
        for action in (None, 12, 'launcher\ntoggle', 'launcher\rtoggle', 'launcher\ttoggle'):
            with self.subTest(action=action):
                state = binds.defaults()
                state['overrides']['shell.launcher'] = {'action': action}
                with self.assertRaisesRegex(ValueError, 'IPC Hydra desconhecido'):
                    binds.validate_state(state)

    def test_command_line_breaks_remain_rejected(self):
        for action in ('kitty\nwindow-close', 'kitty\rwindow-close'):
            with self.subTest(action=action):
                state = binds.defaults()
                state['overrides']['app.terminal'] = {'action': action}
                with self.assertRaisesRegex(ValueError, 'quebras de linha'):
                    binds.validate_state(state)


    def test_switcher_default_defers_to_existing_custom_chord(self):
        state = binds.defaults()
        custom = dict(label='Alternador pessoal', chord='alt+tab', type='command', action='kitty')
        state['custom'].append(custom)
        state['overrides']['shell.launcher'] = {'chord': 'Mod+Y'}
        binds.commit(state)
        rendered = binds.OWNED.read_text()
        self.assertIn('"Alt+Tab" = { action = "spawn kitty"', rendered)
        self.assertNotIn('ipc call windowSwitcher hold",', rendered)
        self.assertIn('scratchpad-focus-next hydra-default', rendered)
        self.assertEqual(binds.current_state(), state)
        state['custom'].clear()
        binds.commit(state)
        self.assertIn('"Alt+Tab" = { action = "spawn qs -c hydra-shell ipc call windowSwitcher hold"', binds.OWNED.read_text())

    def test_switcher_default_preserves_rebound_catalog_action_and_reverse_chord(self):
        state = binds.defaults()
        state['overrides']['app.terminal'] = {'chord': 'Alt+Tab', 'action': 'alacritty'}
        state['custom'].append(dict(label='Anterior pessoal', chord='shift+alt+tab', type='umbriel', action='window-focus-last'))
        binds.commit(state)
        text = binds.OWNED.read_text()
        self.assertIn('"Alt+Tab" = { action = "spawn alacritty"', text)
        self.assertIn('"Alt+Shift+Tab" = { action = "window-focus-last"', text)
        self.assertNotIn('ipc call windowSwitcher', text)
        self.assertEqual(binds.current_state(), state)

    def test_provision_preserves_user_config_and_rebind_survives_reload(self):
        binds.MASTER.write_text('[general]\nautostart = ["qs -c hydra-shell -d"]\nshow_cheatsheet = false\n')
        binds.commit(binds.defaults())
        before = binds.MASTER.read_text()
        self.assertIn('show_cheatsheet = false', before)
        self.assertEqual(before.count('"hydra/keybinds.toml"'), 1)
        state = binds.current_state()
        state['overrides']['shell.launcher'] = {'chord': 'Mod+Y'}
        state['custom'].append(dict(label='Ação local', chord='Mod+Alt+Y', type='umbriel', action='overview-toggle'))
        binds.commit(state)
        self.assertEqual(binds.MASTER.read_text(), before)
        self.assertEqual(binds.current_state(), state)
        self.assertIn('"Mod+Y" = { action = "spawn qs -c hydra-shell ipc call launcher toggle"', binds.OWNED.read_text())
        self.assertIn('"Mod+Alt+Y" = { action = "overview-toggle"', binds.OWNED.read_text())

    def test_rejects_conflicts_and_invalid_actions_without_replacing_good_file(self):
        binds.commit(binds.defaults())
        original = binds.OWNED.read_bytes()
        state = binds.defaults()
        state['overrides']['window.close'] = {'chord': 'Super+Space'}
        with self.assertRaisesRegex(ValueError, 'Conflito'):
            binds.commit(state)
        self.assertEqual(binds.OWNED.read_bytes(), original)
        state = binds.defaults()
        state['custom'].append(dict(label='Quebrado', chord='Mod+Y', type='umbriel', action='not-an-action'))
        with self.assertRaises(ValueError):
            binds.commit(state)
        self.assertEqual(binds.OWNED.read_bytes(), original)
        state = binds.defaults()
        state['custom'].append(dict(label='Mídia duplicada', chord='xf86audioplay',
                                    type='hydra', action='media playPause'))
        with self.assertRaisesRegex(ValueError, 'Conflito'):
            binds.commit(state)
        self.assertEqual(binds.OWNED.read_bytes(), original)
        state = binds.defaults()
        state['custom'] = [
            dict(label='Primeira', chord='Shift+Ctrl+F12', type='umbriel', action='overview-toggle'),
            dict(label='Segunda', chord='ctrl+shift+f12', type='command', action='kitty'),
        ]
        with self.assertRaisesRegex(ValueError, 'Primeira / Segunda'):
            binds.commit(state)
        self.assertEqual(binds.OWNED.read_bytes(), original)

    def test_restore_defaults_and_existing_include(self):
        binds.MASTER.write_text('[include]\nfiles = ["another.toml"]\n\n[general]\nshow_cheatsheet = false\n')
        (self.config_dir / 'another.toml').write_text('[appearance.blur]\nradius = 3\n')
        binds.commit(binds.defaults())
        before = binds.MASTER.read_text()
        self.assertIn('"another.toml", "hydra/keybinds.toml"', before)
        state = binds.defaults()
        state['overrides']['window.close'] = {'chord': 'Mod+Y'}
        binds.commit(state)
        binds.commit(binds.defaults())
        self.assertEqual(binds.current_state(), binds.defaults())
        self.assertEqual(binds.MASTER.read_text(), before)
        self.assertIn('"Mod+Q"', binds.OWNED.read_text())

    def test_existing_session_autostart_is_extended_once(self):
        binds.MASTER.write_text('[general]\nautostart = ["notify-send ready"]\n'
                                'show_cheatsheet = false\n')
        binds.commit(binds.defaults())
        binds.commit(binds.defaults())
        master = binds.MASTER.read_text()
        command = binds.hydra_autostart_command()
        self.assertEqual(master.count(command), 1)
        self.assertIn('hydra-runtime.sh', command)
        self.assertIn('exec -p', command)
        self.assertIn('"notify-send ready"', master)
        self.assertIn('show_cheatsheet = false', master)

    def test_legacy_and_duplicate_hydra_autostart_entries_normalize_once(self):
        binds.MASTER.write_text(
            '[general]\n'
            'autostart = [\n'
            '  "notify-send ready",\n'
            '  "qs -c hydra-shell -d",\n'
            '  "bash /old/Scripts/bash/hydra-runtime.sh exec -p /old",\n'
            '  "quickshell -p /home/user/.config/quickshell/hydra-shell",\n'
            ']\n')
        binds.commit(binds.defaults())
        commit_once = binds.MASTER.read_text()
        binds.commit(binds.defaults())
        self.assertEqual(binds.MASTER.read_text(), commit_once)
        parsed = tomllib.loads(commit_once)['general']['autostart']
        self.assertEqual(parsed, ['notify-send ready', binds.hydra_autostart_command()])
        self.assertIn('"notify-send ready"', commit_once)
        self.assertIn('hydra-runtime.sh', commit_once)
        self.assertNotIn('qs -c hydra-shell -d', commit_once)
        self.assertEqual(commit_once.count('hydra-runtime.sh'), 1)

    def test_existing_empty_keybind_table_cannot_override_hydra(self):
        binds.MASTER.write_text('[keybinds]\n')
        with self.assertRaisesRegex(ValueError, "já define"):
            binds.commit(binds.defaults())
        self.assertEqual(binds.MASTER.read_text(), '[keybinds]\n')


    def test_v1_migration_preserves_rebind_and_custom_actions(self):
        old = {'version': 1, 'rebinds': {'app.files': 'Mod+D'},
               'custom': [{'label': 'Visão', 'chord': 'Mod+Alt+Y',
                           'type': 'umbriel', 'action': 'overview-toggle'}]}
        binds.STATE.parent.mkdir(parents=True)
        binds.STATE.write_text(json.dumps(old))
        migrated = binds.current_state()
        self.assertEqual(migrated['overrides']['app.files'], {'chord': 'Mod+D'})
        self.assertEqual(migrated['custom'], old['custom'])
        binds.commit(migrated)
        self.assertEqual(json.loads(binds.STATE.read_text())['version'], 2)
        self.assertIn('\"Mod+D\" = { action = \"spawn xdg-open ~\"', binds.OWNED.read_text())

    def test_catalog_action_and_options_can_be_overridden_and_restored(self):
        original = binds.generate(binds.defaults())
        state = binds.defaults()
        state['overrides']['app.files'] = {'type': 'command', 'action': 'gtk-launch org.kde.dolphin.desktop',
                                          'repeat': True, 'cooldown_ms': 250}
        binds.commit(state)
        self.assertIn('spawn gtk-launch org.kde.dolphin.desktop', binds.OWNED.read_text())
        self.assertIn('repeat = true', binds.OWNED.read_text())
        self.assertIn('cooldown_ms = 250', binds.OWNED.read_text())
        state['overrides'].pop('app.files')
        binds.commit(state)
        self.assertEqual(binds.OWNED.read_text(), original)

    def test_official_bind_can_change_type_action_and_permission_flags(self):
        state = binds.defaults()
        state['overrides']['app.files'] = {
            'type': 'umbriel', 'action': 'overview-toggle',
            'allow_when_inhibited': True, 'allow_when_locked': True}
        binds.commit(state)
        rendered = binds.OWNED.read_text()
        self.assertIn('"Mod+E" = { action = "overview-toggle"', rendered)
        self.assertIn('allow_when_locked = true', rendered)
        self.assertIn('allow_when_inhibited = true', rendered)
        self.assertEqual(binds.current_state(), state)

    def test_catalog_override_conflict_and_invalid_action_do_not_modify_files(self):
        binds.commit(binds.defaults())
        original = binds.OWNED.read_bytes()
        for override in ({'chord': 'Mod+Space'}, {'action': ''},
                         {'type': 'umbriel', 'action': 'overview-toggle:'}):
            state = binds.defaults()
            state['overrides']['app.files'] = override
            with self.assertRaises(ValueError):
                binds.commit(state)
            self.assertEqual(binds.OWNED.read_bytes(), original)

    def test_edge_scratchpads_survive_v2_overrides(self):
        state = binds.defaults()
        state['overrides']['app.files'] = {'action': 'gtk-launch org.kde.dolphin.desktop'}
        binds.commit(state, edge_apps=['org.kde.dolphin.desktop', 'org.kde.dolphin.desktop'])
        text = binds.OWNED.read_text()
        self.assertEqual(text.count('name = \"hydra-default\"'), 1)
        self.assertEqual(text.count('name = \"hydra-edge-org-kde-dolphin\"'), 1)
        self.assertIn('spawn gtk-launch org.kde.dolphin.desktop', text)

    def test_external_keybind_include_blocks_override_without_changes(self):
        personal = self.config_dir / 'personal.toml'
        personal.write_text('[keybinds]\n"Mod+Y" = { action = "overview-toggle" }\n')
        binds.MASTER.write_text('[include]\nfiles = ["personal.toml"]\n')
        original = binds.MASTER.read_bytes()
        with self.assertRaisesRegex(ValueError, 'controlados externamente'):
            binds.commit(binds.defaults())
        self.assertEqual(binds.MASTER.read_bytes(), original)
        self.assertFalse(binds.OWNED.exists())
        with patch.object(sys, 'argv', ['umbriel_keybinds.py', 'state']), \
                patch('sys.stdout', new_callable=io.StringIO) as output:
            binds.main()
        payload = json.loads(output.getvalue())
        self.assertIn('personal.toml', str(payload['owners']))
        self.assertEqual(payload['state'], binds.defaults())
        self.assertFalse(binds.OWNED.exists())

    def test_external_state_change_between_load_and_save_is_preserved(self):
        initial = binds.defaults()
        binds.commit(initial)
        changed = binds.defaults()
        changed['overrides']['app.files'] = {'chord': 'Mod+D'}
        binds.commit(changed)
        original = binds.STATE.read_bytes()
        new = binds.defaults()
        new['overrides']['app.files'] = {'action': 'gtk-launch org.kde.dolphin.desktop'}
        with self.assertRaisesRegex(ValueError, 'mudaram desde a leitura'):
            binds.commit(new, expected_state=initial)
        self.assertEqual(binds.STATE.read_bytes(), original)
        self.assertEqual(binds.current_state(), changed)

    def test_background_writers_preserve_a_concurrent_shortcut_edit(self):
        for command in ("sync", "provision"):
            with self.subTest(command=command):
                binds.commit(binds.defaults(), edge_apps=[])
                # Force provision to regenerate the include even on an existing install.
                binds.OWNED.unlink()
                edited = binds.defaults()
                edited["overrides"]["app.files"] = {"chord": "Mod+D"}
                read_state = binds.current_state

                def read_then_edit():
                    snapshot = read_state()
                    binds.commit(edited, edge_apps=[])
                    return snapshot

                with (patch.object(sys, "argv", ["umbriel_keybinds.py", command, "[]"]),
                      patch.object(binds, "current_state", read_then_edit),
                      self.assertRaisesRegex(ValueError, "mudaram desde a leitura")):
                    binds.main()
                self.assertEqual(binds.current_state(), edited)
                self.assertEqual(binds.OWNED.read_text(), binds.generate(edited, edge_apps=[]))

    def test_reload_failure_restores_keybinds_state_and_master(self):
        binds.commit(binds.defaults())
        previous = (binds.MASTER.read_bytes(), binds.OWNED.read_bytes(), binds.STATE.read_bytes())
        change = binds.defaults()
        change['overrides']['app.files'] = {'action': 'gtk-launch org.kde.dolphin'}
        with (patch.object(binds.subprocess, 'run', self.real_run),
              patch.dict(binds.os.environ, {
                  'XDG_RUNTIME_DIR': self.directory.name,
                  'UMBRIEL_SOCKET': str(self.config_dir / 'unavailable.sock')})):
            with self.assertRaises(ValueError):
                binds.commit(change)
        self.assertEqual((binds.MASTER.read_bytes(), binds.OWNED.read_bytes(), binds.STATE.read_bytes()),
                         previous)

    def test_release_and_binding_submap_roundtrip_in_native_config(self):
        state = binds.defaults()
        state['overrides']['app.files'] = {
            'action': 'window-close', 'release': 'spawn notify-send closed',
            'submap': 'resize', 'type': 'umbriel'}
        binds.commit(state, edge_apps=[])
        rendered = tomllib.loads(binds.OWNED.read_text())['keybinds']
        self.assertIn('submap[resize],Mod+E', rendered)
        entry = rendered['submap[resize],Mod+E']
        self.assertEqual(entry['action'], 'window-close')
        self.assertEqual(entry['release'], 'spawn notify-send closed')
        self.assertEqual(entry['submap'], 'resize')
        self.assertEqual(binds.current_state(), state)
        result = subprocess.run(['umbriel', 'config', 'validate', '-c', str(binds.MASTER)],
                                capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)

    def test_binding_submap_scopes_conflicts_but_same_scope_still_conflicts(self):
        state = binds.defaults()
        state['custom'] = [
            dict(label='Global', chord='Mod+Y', type='umbriel', action='overview-toggle'),
            dict(label='Resize', chord='mod+y', type='umbriel', action='window-close',
                 submap='resize'),
            dict(label='Move', chord='Mod+Y', type='command', action='kitty', submap='move'),
        ]
        binds.commit(state, edge_apps=[])
        rendered = tomllib.loads(binds.OWNED.read_text())['keybinds']
        self.assertIn('Mod+Y', rendered)
        self.assertIn('submap[resize],Mod+Y', rendered)
        self.assertIn('submap[move],Mod+Y', rendered)
        self.assertEqual(binds.current_state(), state)
        conflicting = binds.defaults()
        conflicting['custom'] = [
            dict(label='One', chord='Mod+Y', type='umbriel', action='overview-toggle', submap='resize'),
            dict(label='Two', chord='mod+y', type='umbriel', action='window-close', submap='resize'),
        ]
        before = binds.OWNED.read_bytes()
        with self.assertRaisesRegex(ValueError, 'Conflito'):
            binds.commit(conflicting, edge_apps=[])
        self.assertEqual(binds.OWNED.read_bytes(), before)

    def test_release_validation_rejects_wheel_and_bad_actions(self):
        binds.commit(binds.defaults(), edge_apps=[])
        before = binds.OWNED.read_bytes()
        bad = [
            ('Mod+WheelDown', 'window-close'),
            ('Mod+Shift+WheelUp', 'spawn notify-send up'),
        ]
        for chord, release in bad:
            with self.subTest(chord=chord, release=release):
                state = binds.defaults()
                state['custom'] = [dict(label='Wheel', chord=chord, type='umbriel',
                                        action='overview-toggle', release=release)]
                with self.assertRaisesRegex(ValueError, 'soltura'):
                    binds.commit(state, edge_apps=[])
                self.assertEqual(binds.OWNED.read_bytes(), before)
        for release in (None, 12, 'notify-send\tup', 'window-close\nwindow-close',
                        ' window-close', 'window-close ', 'window-close\x00'):
            with self.subTest(release=release):
                state = binds.defaults()
                state['overrides']['app.files'] = {'release': release}
                with self.assertRaisesRegex(ValueError, 'soltura'):
                    binds.validate_state(state)
        state = binds.defaults()
        state['overrides']['app.files'] = {'release': 'not-a-native-action'}
        with self.assertRaises(ValueError):
            binds.commit(state, edge_apps=[])
        for chord in ('Mod+MouseLeft', 'Ctrl+MouseMiddle', 'Mod+F11'):
            with self.subTest(chord=chord):
                state = binds.defaults()
                state['custom'] = [dict(label='Release', chord=chord, type='umbriel',
                                        action='overview-toggle', release='window-close')]
                binds.commit(state, edge_apps=[])
                self.assertEqual(binds.current_state(), state)
        state = binds.defaults()
        state['overrides']['app.files'] = {'release': ''}
        binds.commit(state, edge_apps=[])
        self.assertNotIn('release =', binds.OWNED.read_text())
        self.assertEqual(binds.current_state(), state)

    def test_binding_submap_validation_and_action_distinction(self):
        for submap in (None, 12, 'disable', 'a]b', 'a\nb', 'a\tb', 'a\x00b'):
            with self.subTest(submap=submap):
                state = binds.defaults()
                state['overrides']['app.files'] = {'submap': submap}
                with self.assertRaisesRegex(ValueError, 'Submapa'):
                    binds.validate_state(state)
        state = binds.defaults()
        state['custom'] = [dict(label='Mode', chord='Mod+Y', type='umbriel',
                                action='submap resize', submap='move')]
        binds.commit(state, edge_apps=[])
        rendered = tomllib.loads(binds.OWNED.read_text())['keybinds']
        entry = rendered['submap[move],Mod+Y']
        self.assertEqual(entry['action'], 'submap resize')
        self.assertEqual(entry['submap'], 'move')
        self.assertEqual(binds.current_state(), state)
        state = binds.defaults()
        state['custom'] = [dict(label='Leave', chord='Mod+Y', type='umbriel',
                                action='submap reset', submap='')]
        binds.commit(state, edge_apps=[])
        rendered = tomllib.loads(binds.OWNED.read_text())['keybinds']
        self.assertEqual(rendered['Mod+Y']['action'], 'submap reset')
        self.assertNotIn('submap', rendered['Mod+Y'])
        self.assertEqual(binds.current_state(), state)

    def test_custom_edit_and_delete_preserve_optional_fields(self):
        state = binds.defaults()
        state['custom'] = [dict(label='Hold', chord='Mod+Alt+H', type='umbriel',
                                action='overview-toggle', release='overview-close',
                                submap='resize', repeat=True, allow_when_locked=True,
                                allow_when_inhibited=False, cooldown_ms=120)]
        binds.commit(state, edge_apps=[])
        self.assertEqual(binds.current_state(), state)
        edited = binds.current_state()
        edited['custom'][0]['release'] = 'spawn notify-send released'
        edited['custom'][0]['submap'] = 'move'
        binds.commit(edited, edge_apps=[])
        self.assertEqual(binds.current_state(), edited)
        deleted = binds.current_state()
        deleted['custom'].clear()
        binds.commit(deleted, edge_apps=[])
        self.assertEqual(binds.current_state(), binds.defaults())
        self.assertNotIn('submap[move]', binds.OWNED.read_text())
        self.assertNotIn('Mod+Alt+H', binds.OWNED.read_text())

    def test_compact_action_string_roundtrip_and_native_validation(self):
        state = binds.defaults()
        state['overrides']['focus.left'] = {'compact': True}
        state['overrides']['shell.launcher'] = {'repeat': True, 'compact': True}
        command = 'printf "%s\\n" "hi"'
        state['custom'] = [
            dict(label='Mini', chord='Mod+Alt+Y', type='umbriel', action='overview-toggle',
                 repeat=True, release='', submap='', allow_when_locked=False,
                 allow_when_inhibited=False, cooldown_ms=0, compact=True),
            dict(label='Shell', chord='Mod+Alt+U', type='command', action=command,
                 repeat=True, compact=True),
        ]
        binds.commit(state, edge_apps=[])
        text = binds.OWNED.read_text()
        self.assertIn('"Mod+Left" = "window-focus-left"', text)
        self.assertIn('"Mod+Space" = "spawn qs -c hydra-shell ipc call launcher toggle"', text)
        self.assertIn('"Mod+Alt+Y" = "overview-toggle"', text)
        rendered = tomllib.loads(text)['keybinds']
        self.assertEqual(rendered['Mod+Left'], 'window-focus-left')
        self.assertEqual(rendered['Mod+Alt+Y'], 'overview-toggle')
        self.assertEqual(rendered['Mod+Alt+U'], 'spawn ' + command)
        result = subprocess.run(['umbriel', 'config', 'validate', '-c', str(binds.MASTER)],
                                capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        self.assertEqual(binds.current_state(), state)

    def test_compact_rejects_table_only_metadata_and_reports_blocker(self):
        binds.commit(binds.defaults(), edge_apps=[])
        before = (binds.MASTER.read_bytes(), binds.OWNED.read_bytes(), binds.STATE.read_bytes())
        blocked_overrides = [
            ({'compact': True}, 'repeat'),
            ({'compact': True, 'repeat': False}, 'repeat'),
            ({'compact': True, 'repeat': True, 'release': 'window-close'}, 'release'),
            ({'compact': True, 'repeat': True, 'submap': 'resize'}, 'submap'),
            ({'compact': True, 'repeat': True, 'allow_when_locked': True}, 'allow_when_locked'),
            ({'compact': True, 'repeat': True, 'allow_when_inhibited': True}, 'allow_when_inhibited'),
            ({'compact': True, 'repeat': True, 'cooldown_ms': 150}, 'cooldown_ms'),
        ]
        for override, blocker in blocked_overrides:
            with self.subTest(override=override):
                state = binds.defaults()
                state['overrides']['app.files'] = override
                with self.assertRaisesRegex(ValueError, blocker):
                    binds.commit(state, edge_apps=[])
                self.assertEqual(
                    (binds.MASTER.read_bytes(), binds.OWNED.read_bytes(), binds.STATE.read_bytes()),
                    before)
        for compact in (None, 'true', 1, []):
            with self.subTest(compact=compact):
                state = binds.defaults()
                state['overrides']['app.files'] = {'repeat': True, 'compact': compact}
                with self.assertRaisesRegex(ValueError, 'Opção inválida: compact'):
                    binds.validate_state(state)
        state = binds.defaults()
        state['custom'] = [dict(label='No repeat', chord='Mod+Alt+Y', type='umbriel',
                                action='overview-toggle', compact=True)]
        with self.assertRaisesRegex(ValueError, 'repeat'):
            binds.commit(state, edge_apps=[])
        self.assertEqual(
            (binds.MASTER.read_bytes(), binds.OWNED.read_bytes(), binds.STATE.read_bytes()),
            before)

    def test_compact_disabled_restores_table_and_preserves_scope_release(self):
        state = binds.defaults()
        state['overrides']['focus.left'] = {'compact': False}
        binds.commit(state, edge_apps=[])
        self.assertIn('"Mod+Left" = { action = "window-focus-left"', binds.OWNED.read_text())
        self.assertEqual(binds.current_state(), state)
        state = binds.defaults()
        state['custom'] = [dict(label='Toggle', chord='Mod+Alt+Y', type='umbriel',
                                action='overview-toggle', repeat=True, compact=True)]
        binds.commit(state, edge_apps=[])
        self.assertIn('"Mod+Alt+Y" = "overview-toggle"', binds.OWNED.read_text())
        state['custom'][0].pop('compact')
        state['custom'][0]['release'] = 'spawn notify-send released'
        state['custom'][0]['submap'] = 'resize'
        state['custom'][0]['allow_when_locked'] = True
        state['custom'][0]['cooldown_ms'] = 120
        binds.commit(state, edge_apps=[])
        text = binds.OWNED.read_text()
        self.assertNotIn('"Mod+Alt+Y" = "overview-toggle"', text)
        entry = tomllib.loads(text)['keybinds']['submap[resize],Mod+Alt+Y']
        self.assertEqual(entry['action'], 'overview-toggle')
        self.assertEqual(entry['release'], 'spawn notify-send released')
        self.assertEqual(entry['submap'], 'resize')
        self.assertTrue(entry['allow_when_locked'])
        self.assertEqual(entry['cooldown_ms'], 120)
        self.assertTrue(entry['repeat'])
        result = subprocess.run(['umbriel', 'config', 'validate', '-c', str(binds.MASTER)],
                                capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        self.assertEqual(binds.current_state(), state)


if __name__ == '__main__':
    unittest.main()
