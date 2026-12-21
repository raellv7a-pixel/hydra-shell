import copy
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import tomllib
import unittest
from unittest.mock import patch

SCRIPTS = Path(__file__).resolve().parents[1]
ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(SCRIPTS))
import umbriel_config
import umbriel_studio


class UmbrielStudioTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.directory = Path(self.temp.name) / 'umbriel'
        self.directory.mkdir()
        patched = patch.object(umbriel_config, 'config_dir', return_value=self.directory)
        patched.start()
        self.addCleanup(patched.stop)
        self.reload_failure = {'on': False}
        real_run = subprocess.run

        def run(command, *args, **kwargs):
            if command[:3] == ['umbriel', 'msg', 'config-reload']:
                if self.reload_failure['on']:
                    return subprocess.CompletedProcess(command, 1, '', 'reload refused')
                return subprocess.CompletedProcess(command, 0, '', '')
            return real_run(command, *args, **kwargs)

        runner = patch.object(umbriel_config.subprocess, 'run', side_effect=run)
        runner.start()
        self.addCleanup(runner.stop)
        self.master = self.directory / 'config.toml'
        self.owned = self.directory / 'hydra' / 'studio.toml'

    def full_draft(self):
        return {
            'layout': {
                'mode': 'dwindle',
                'gap': 12,
                'master': {'position': 'left', 'new_on_top': False},
                'extent_presets': [0.33, 0.5, 0.67],
            },
            'workspace': [
                {'name': 'chat', 'layout': {'mode': 'master'}},
                {'index': 2, 'output': 'DP-1', 'layout': {'gap': 4}},
            ],
            'window_rule': [
                {'match': {'app_id': '^org\\.example\\.Player$'}, 'default_floating': True},
                {'match': {'app_id': '^scratchpad-notes$'}, 'default_scratchpad': 'notes'},
            ],
            'layer_rule': [
                {'match': {'namespace': '^hydra-background-.+$'}, 'blur': True, 'blur_optimized': False},
            ],
            'scratchpad': [
                {'name': 'notes', 'hide_when_empty': True, 'modal': False},
            ],
            'animation': {
                'enabled': True,
                'duration_ms': 220,
                'curve': 'easeout',
                'windows_in': {'style': 'popin', 'scale': 0.6},
                'springs': {'snappy.spring': {'damping': 1.0, 'stiffness': 900.0}},
            },
            'appearance': {
                'border_width': 3,
                'corner_radius': 12,
                'blur': {'enabled': True, 'radius': 6},
                'title_bar': {'buttons': ['minimize', 'maximize', 'close']},
            },
            'colors': {
                'background': '#141419ff',
                'accent_primary': '#7aa3ffff',
                'border': {'focused': '#7aa3ffff'},
            },
            'effects': {
                'max_fps': 60,
                'border_unfocused': True,
                'screen_cast': '',
            },
            'input': {
                'keyboard': {'layout': 'us,br', 'track_layout': 'window'},
                'mouse': {'natural_scroll': True, 'sensitivity': 0.25},
                'touchpad': {'tap': True, 'scroll_factor': {'horizontal': 1.2, 'vertical': 1.0}},
                'device': [
                    {'name': 'Acme Precision Touchpad', 'tap': True, 'natural_scroll': False},
                ],
            },
            'global_shortcuts': {
                'org.example.App': {'push-to-talk': 'Mod+Shift+M'},
            },
            'security_context_rule': [
                {'match': {'app_id': '^org\\.example\\.Clipboard$',
                           'sandbox_engine': '^org\\.flatpak$'},
                 'allow_globals': ['ext_data_control_manager_v1', 'zwlr_data_control_manager_v1']},
            ],
            'keybinds': {
                'Mod+Shift+N': {'action': 'scratchpad-toggle notes'},
                'Mod+P': 'spawn gtk-launch org.gnome.Nautilus',
            },
        }

    def test_state_delivers_schema_and_sparse_draft(self):
        state = umbriel_studio.current()
        self.assertEqual(state['draft'], {})
        self.assertEqual(state['committed'], {})
        self.assertEqual(state['schemaVersion'], umbriel_studio.schema_data()['version'])
        self.assertTrue(state['options'])
        self.assertTrue(any(option['path'] == 'layout.mode' for option in state['options']))
        self.assertEqual(state['owned'], {})
        self.assertEqual(state['ownedPaths'], {})
        self.assertEqual(state['ownedCount'], 0)
        self.assertIn('configDir', state)
        self.assertIn('masterFile', state)
        self.assertIn('ownedFile', state)

    def test_real_roundtrip_save_and_reload_with_all_domains(self):
        self.master.write_text('[general]\nshow_cheatsheet = false\n')
        before_master = self.master.read_text()
        draft = self.full_draft()
        umbriel_studio.validate_draft(draft)
        text = umbriel_studio.generate_toml(draft)
        self.assertEqual(tomllib.loads(text), draft)
        state = umbriel_studio.current()
        saved = umbriel_studio.save_state(draft, state['revision'], reload=True)
        self.assertEqual(saved['draft'], draft)
        self.assertEqual(saved['committed'], draft)
        self.assertIn('hydra/studio.toml', self.master.read_text())
        self.assertTrue(self.master.read_text().startswith(before_master))
        self.assertTrue(self.owned.exists())
        self.assertEqual(list(self.directory.rglob('.candidate-*')), [])
        reloaded = umbriel_studio.current()
        self.assertEqual(reloaded['draft'], draft)
        result = subprocess.run(
            ['umbriel', 'config', 'validate', '-c', str(self.master)],
            capture_output=True, text=True,
        )
        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        updated = copy.deepcopy(draft)
        updated['layout']['mode'] = 'master'
        updated['keybinds']['Mod+Shift+N'] = {'action': 'scratchpad-toggle notes', 'repeat': False}
        saved = umbriel_studio.save_state(updated, saved['revision'], reload=True)
        self.assertEqual(saved['draft']['layout']['mode'], 'master')

    def test_ownership_is_precise_and_coexisting_lists_are_allowed(self):
        personal = self.directory / 'personal.toml'
        personal.write_text(
            '[input.focus]\nfollows_mouse = "sloppy"\n'
            '[colors]\nbackground = "#101010ff"\n'
            '[effects]\nborder_unfocused = false\n'
            '[keybinds]\n"Mod+T" = "spawn kitty"\n'
            '[[scratchpad]]\nname = "hydra-edge-browser"\n'
            '[[workspace]]\nname = "existing"\n'
            '[[input.device]]\nname = "Existing Mouse"\n'
            '[[window_rule]]\nmatch = { app_id = "^external$" }\n'
            'default_floating = true\n'
            '[[layer_rule]]\nmatch = { namespace = "^external-layer$" }\n'
            'blur = true\n'
        )
        self.master.write_text('[include]\nfiles = ["personal.toml"]\n')
        before_personal = personal.read_bytes()
        state = umbriel_studio.current()
        for path in ('input', 'input.focus', 'input.focus.follows_mouse',
                     'colors', 'colors.background', 'effects', 'effects.border_unfocused'):
            self.assertIn(path, state['ownedPaths'])
        for path in ('input.keyboard', 'colors.text_primary', 'effects.max_fps',
                     'window_rule', 'layer_rule', 'workspace', 'input.device', 'keybinds',
                     'scratchpad', 'security_context_rule'):
            self.assertNotIn(path, state['ownedPaths'])
        self.assertIn('Mod+T', state['ownedKeybinds'])
        self.assertIn('hydra-edge-browser', state['ownedScratchpads'])
        self.assertIn('Existing Mouse', state['ownedDevices'])
        self.assertIn('existing', state['ownedWorkspaceNames'])
        draft = {
            'layout': {'mode': 'dwindle'},
            'input': {
                'keyboard': {'layout': 'us'},
                'device': [{'name': 'Another Mouse', 'natural_scroll': True}],
            },
            'colors': {'text_primary': '#ffffffff'},
            'effects': {'max_fps': 60},
            'keybinds': {'Mod+X': {'action': 'scratchpad-toggle notes'}},
            'scratchpad': [{'name': 'notes'}],
            'workspace': [{'name': 'other'}],
            'window_rule': [{'match': {'app_id': '^studio$'}, 'default_floating': True}],
            'layer_rule': [{'match': {'namespace': '^studio-layer$'}, 'blur': True}],
        }
        saved = umbriel_studio.save_state(draft, state['revision'], reload=True)
        self.assertEqual(saved['draft'], draft)
        self.assertEqual(personal.read_bytes(), before_personal)
        before_master = self.master.read_bytes()
        before_owned = self.owned.read_bytes()
        conflicts = [
            {'input': {'focus': {'follows_mouse': 'always'}}},
            {'colors': {'background': '#ff0000ff'}},
            {'effects': {'border_unfocused': True}},
            {'keybinds': {'Mod+T': {'action': 'spawn kitty'}}},
            {'scratchpad': [{'name': 'hydra-edge-browser'}]},
            {'workspace': [{'name': 'existing'}]},
            {'input': {'device': [{'name': 'Existing Mouse'}]}},
        ]
        for conflict in conflicts:
            with self.subTest(conflict=conflict), self.assertRaisesRegex(ValueError, 'controlada externamente'):
                umbriel_studio.save_state(conflict, saved['revision'], reload=True)
            self.assertEqual(self.master.read_bytes(), before_master)
            self.assertEqual(self.owned.read_bytes(), before_owned)
            self.assertEqual(personal.read_bytes(), before_personal)

    def test_security_context_and_global_shortcuts_ownership(self):
        personal = self.directory / 'security.toml'
        personal.write_text(
            '[global_shortcuts."org.example.App"]\n"push-to-talk" = "Mod+Shift+M"\n'
            '[[security_context_rule]]\nmatch.app_id = "^org\\\\.example\\\\.Clipboard$"\n'
            'allow_globals = ["ext_data_control_manager_v1"]\n'
        )
        self.master.write_text('[include]\nfiles = ["security.toml"]\n')
        state = umbriel_studio.current()
        self.assertTrue(state['ownedPaths'].get('security_context_rule'))
        self.assertTrue(state['ownedPaths'].get('global_shortcuts'))
        self.assertTrue(state['owned'].get('security_context_rule'))
        self.assertTrue(state['owned'].get('global_shortcuts.org.example.App.push-to-talk'))
        for draft in (
            {'security_context_rule': [{'match': {'app_id': '^other$'},
                                        'allow_globals': ['ext_data_control_manager_v1']}]},
            {'global_shortcuts': {'org.example.App': {'push-to-talk': 'Mod+Shift+X'}}},
        ):
            with self.subTest(draft=draft), self.assertRaisesRegex(ValueError, 'controlada externamente'):
                umbriel_studio.save_state(draft, state['revision'], reload=False)
        allowed = {'global_shortcuts': {'org.example.Other': {'toggle': 'Mod+Shift+X'}}}
        saved = umbriel_studio.save_state(allowed, state['revision'], reload=False)
        self.assertEqual(saved['draft'], allowed)

    def test_edge_shelf_reserved_scratchpads_are_never_written(self):
        for name in ('hydra-default', 'hydra-edge-app'):
            with self.subTest(name=name), self.assertRaisesRegex(ValueError, 'controlada externamente'):
                umbriel_studio.save_state({'scratchpad': [{'name': name}]}, None, reload=False)
        self.assertFalse(self.owned.exists())

    def test_stale_revision_and_reload_failure_preserve_files(self):
        self.master.write_text('[general]\nshow_cheatsheet = false\n')
        state = umbriel_studio.current()
        initial = {'layout': {'mode': 'scrolling'}}
        saved = umbriel_studio.save_state(initial, state['revision'], reload=True)
        external = self.directory / 'extra.toml'
        external.write_text('[layout]\nnew_exits_fullscreen = "tiled"\n')
        self.master.write_text('[include]\nfiles = ["extra.toml", "hydra/studio.toml"]\n')
        with self.assertRaisesRegex(ValueError, 'mudou desde a leitura'):
            umbriel_studio.save_state({'layout': {'gap': 4}}, saved['revision'], reload=True)
        fresh = umbriel_studio.current()
        before_master = self.master.read_bytes()
        before_owned = self.owned.read_bytes()
        self.reload_failure['on'] = True
        with self.assertRaisesRegex(ValueError, 'reload refused'):
            umbriel_studio.save_state({'layout': {'gap': 4}}, fresh['revision'], reload=True)
        self.assertEqual(self.master.read_bytes(), before_master)
        self.assertEqual(self.owned.read_bytes(), before_owned)
        self.assertEqual(list(self.directory.rglob('.candidate-*')), [])
        self.reload_failure['on'] = False
        self.assertEqual(umbriel_studio.current()['draft'], initial)

    def test_empty_coexist_lists_never_erase_external_entries(self):
        personal = self.directory / 'rules.toml'
        personal.write_text(
            '[[window_rule]]\nmatch = { app_id = "^external$" }\ndefault_floating = true\n'
            '[keybinds]\n"Mod+T" = "spawn kitty"\n'
            '[[scratchpad]]\nname = "external-pad"\n'
        )
        self.master.write_text('[include]\nfiles = ["rules.toml"]\n')
        text = umbriel_studio.generate_toml({
            'window_rule': [], 'layer_rule': [], 'scratchpad': [], 'workspace': [], 'keybinds': {},
        })
        self.assertEqual(tomllib.loads(text), {})
        state = umbriel_studio.current()
        saved = umbriel_studio.save_state({}, state['revision'], reload=True)
        self.assertEqual(saved['draft'], {})
        result = subprocess.run(
            ['umbriel', 'config', 'validate', '-c', str(self.master)],
            capture_output=True, text=True,
        )
        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        self.assertIn('rules.toml', self.master.read_text())

    def test_schema_validation_rejects_unknown_and_invalid_values(self):
        invalid = [
            {'general': {}},
            {'layout': {'unknown': 1}},
            {'layout': {'mode': 'invalid'}},
            {'layout': {'gap': 1.5}},
            {'animation': {'duration_ms': 0}},
            {'colors': {'background': 'red'}},
            {'workspace': [{'layout': {'mode': 'nope'}}]},
            {'keybinds': {'Mod+T': {'repeat': True}}},
            {'input': {'mouse': {'scroll_factor': 'fast'}}},
            {'layout': [1]},
        ]
        for draft in invalid:
            with self.subTest(draft=draft), self.assertRaises(ValueError):
                umbriel_studio.validate_draft(draft)

    def test_toml_serializer_roundtrips_dotted_map_keys_and_nested_tables(self):
        draft = {
            'global_shortcuts': {'org.example.App': {'push-to-talk': 'Mod+Shift+M'}},
            'keybinds': {'Mod+T': 'spawn kitty', 'Mod+X': {'action': 'window-close', 'repeat': False}},
            'animation': {
                'beziers': {'my.curve': [0.1, 0.2, 0.3, 0.4]},
                'springs': {'my.spring': {'damping': 1.0, 'stiffness': 900.0}},
            },
            'effects': {
                'pool': {'cursor.pool': {'kind': 'cursor', 'choose': ['glow'], 'selection': 'random'}},
            },
            'window_rule': [
                {'match': {'app_id': ['^a$', '^b$'], 'title': '^T$'}, 'default_position': {'x': 10, 'y': 20}},
            ],
            'input': {
                'device': [{'name': 'Pad One', 'tap': True, 'scroll_factor': {'horizontal': 1.5}}],
            },
        }
        text = umbriel_studio.generate_toml(draft)
        self.assertEqual(tomllib.loads(text), draft)
        self.assertIn('"org.example.App"', text)
        self.assertIn('push-to-talk = "Mod+Shift+M"', text)
        self.assertEqual(text, umbriel_studio.generate_toml(draft))

    @unittest.skipUnless(shutil.which('node'), 'Node required to test Studio.js')
    def test_studio_js_updated_is_immutable_and_prunes_removed_paths(self):
        script = (
            "const fs=require('fs'),vm=require('vm');"
            "const ctx=vm.createContext({});"
            "vm.runInContext(fs.readFileSync(process.argv[1],'utf8').replace(/^\\.pragma library\\s*/,''),ctx);"
            "ctx.Studio = ctx;"
            "console.log(JSON.stringify(vm.runInContext(process.argv[2],ctx)));"
        )
        studio_js = ROOT / 'Modules/Panels/Settings/Tabs/Umbriel/Studio.js'

        def evaluate(expression):
            return json.loads(subprocess.check_output(
                ['node', '-e', script, str(studio_js), expression], text=True,
            ))

        result = evaluate(
            "(() => { const source = { layout: { mode: 'scrolling' } };"
            " const next = Studio.updated(source, 'layout.master.position', 'right');"
            " return { source, next }; })()"
        )
        self.assertEqual(result['source'], {'layout': {'mode': 'scrolling'}})
        self.assertEqual(result['next'], {'layout': {'mode': 'scrolling', 'master': {'position': 'right'}}})
        removed = evaluate(
            "(() => { const source = { layout: { gap: 8 } };"
            " const next = Studio.updated(source, 'layout.gap', undefined);"
            " return { source, next }; })()"
        )
        self.assertEqual(removed['source'], {'layout': {'gap': 8}})
        self.assertEqual(removed['next'], {})
        array_replace = evaluate(
            "(() => { const list = [{ name: 'one' }];"
            " return Studio.updated({ workspace: list }, 'workspace', [{ name: 'two' }]); })()"
        )
        self.assertEqual(array_replace, {'workspace': [{'name': 'two'}]})
        self.assertEqual(evaluate("Studio.canonical({ b: 1, a: { d: 2, c: 3 } })"),
                         evaluate("Studio.canonical({ a: { c: 3, d: 2 }, b: 1 })"))


if __name__ == '__main__':
    unittest.main()
