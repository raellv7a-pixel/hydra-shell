import copy
import subprocess
import sys
import tempfile
import tomllib
import unittest
from pathlib import Path
from unittest.mock import patch

SCRIPTS = Path(__file__).resolve().parents[1]
ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(SCRIPTS))
import umbriel_config
import umbriel_studio


class UmbrielStudioSharedDomainTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.directory = Path(self.temp.name) / 'umbriel'
        self.directory.mkdir()
        patched = patch.object(umbriel_config, 'config_dir', return_value=self.directory)
        patched.start()
        self.addCleanup(patched.stop)
        real_run = subprocess.run

        def run(command, *args, **kwargs):
            if command[:3] == ['umbriel', 'msg', 'config-reload']:
                return subprocess.CompletedProcess(command, 0, '', '')
            return real_run(command, *args, **kwargs)

        runner = patch.object(umbriel_config.subprocess, 'run', side_effect=run)
        runner.start()
        self.addCleanup(runner.stop)
        self.master = self.directory / 'config.toml'
        self.owned = self.directory / 'hydra' / 'studio.toml'

    def validate_config(self):
        result = subprocess.run(
            ['umbriel', 'config', 'validate', '-c', str(self.master)],
            capture_output=True, text=True,
        )
        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)

    def full_draft(self):
        return {
            'general': {
                'attach_modal_dialogs': False,
                'autostart': ['/usr/bin/foot', '/opt/tools/run script'],
                'mod_key': 'Super',
                'show_cheatsheet': True,
            },
            'events': {
                'lid_close': 'lock',
                'lid_open': 'notify-send "Lid" "Opened"',
            },
            'drm': {
                'ignored_devices': ['/dev/dri/card1'],
                'ignored_pci_addresses': ['0000:01:00.0'],
            },
            'environment': {
                'QT_SCALE_FACTOR': '1.25',
                'MESA_LOADER_DRIVER_OVERRIDE': 'zink',
                'GALLIUM_DRIVER': 'llvmpipe',
            },
            'output': {
                'DP-1': {
                    'bit_depth': 10,
                    'color_profile': 'edid',
                    'hdr': 'on',
                    'workspaces': ['dynamic', 'web'],
                    'layout': {
                        'mode': 'master',
                        'scrolling': {'default_extent_fraction': 0.5},
                    },
                    'screen_cast_effect': '',
                },
                'DP.2': {
                    'vrr': 'always',
                    'workspaces': 'global',
                },
            },
        }

    def test_shared_domains_roundtrip_and_unset_cleanup(self):
        before_master = '# personal master\n'
        self.master.write_text(before_master)
        draft = self.full_draft()
        umbriel_studio.validate_draft(draft)
        text = umbriel_studio.generate_toml(draft)
        self.assertEqual(tomllib.loads(text), draft)
        self.assertIn('[general]', text)
        self.assertIn('[environment]', text)
        self.assertIn('[output.DP-1]', text)
        self.assertIn('[output."DP.2"]', text)

        state = umbriel_studio.current()
        saved = umbriel_studio.save_state(draft, state['revision'], reload=True)
        self.assertEqual(saved['draft'], draft)
        self.assertEqual(saved['committed'], draft)
        self.assertTrue(self.master.read_text().startswith(before_master))
        self.assertTrue(self.owned.exists())
        self.assertEqual(list(self.directory.rglob('.candidate-*')), [])
        self.validate_config()

        updated = copy.deepcopy(draft)
        del updated['environment']['GALLIUM_DRIVER']
        del updated['output']['DP.2']
        saved = umbriel_studio.save_state(updated, saved['revision'], reload=True)
        self.assertEqual(saved['draft'], updated)
        owned_text = self.owned.read_text()
        self.assertNotIn('GALLIUM_DRIVER', owned_text)
        self.assertNotIn('DP.2', owned_text)
        self.assertEqual(umbriel_studio.current()['draft'], updated)
        self.validate_config()

    def test_workspaces_int_or_string_array_validation(self):
        max_names = ['workspace-%d' % index for index in range(64)]
        for value in (1, 64, 'dynamic', 'global',
                      ['dynamic', 'global'], ['dev', 'web'], ['other'],
                      max_names):
            with self.subTest(valid=value):
                umbriel_studio.validate_draft({
                    'output': {'DP-1': {'workspaces': value}},
                })
        for value in (True, 0, 65, 1.5, None, 'other', '', [], ['   '],
                      ['dynamic', True], ['dynamic', 3], [''], ['\t'],
                      ['dynamic', 'dynamic'], ['name'] * 65,
                      max_names + ['workspace-64'], {'dynamic': 1}):
            with self.subTest(invalid=value), self.assertRaises(ValueError):
                umbriel_studio.validate_draft({
                    'output': {'DP-1': {'workspaces': value}},
                })

    def test_values_list_is_enforced_for_scalar_and_array_fields(self):
        for draft in (
            {'input': {'mouse': {'accel_profile': 'flat'}}},
            {'input': {'mouse': {'accel_profile': 'adaptive'}}},
            {'appearance': {'title_bar': {'buttons': ['minimize', 'close']}}},
            {'window_rule': [{'match': {'app_id': '^a$'},
                              'title_bar_buttons': ['maximize']}]},
        ):
            with self.subTest(valid=draft):
                umbriel_studio.validate_draft(draft)
        for draft in (
            {'input': {'mouse': {'accel_profile': 'invalid'}}},
            {'appearance': {'title_bar': {'buttons': ['invalid']}}},
            {'window_rule': [{'match': {'app_id': '^a$'},
                              'title_bar_buttons': ['minimize', 'invalid']}]},
        ):
            with self.subTest(invalid=draft), self.assertRaises(ValueError):
                umbriel_studio.validate_draft(draft)

    def test_values_list_is_enforced_for_union_leaf_types(self):
        for kind, valid, invalid, values in (
            ('int_or_string', 'dynamic', 'invalid', ['dynamic', 'global']),
            ('string_or_string_array', 'left', 'invalid', ['left', 'right']),
            ('string_or_string_array', ['left', 'right'], ['left', 'nope'],
             ['left', 'right']),
        ):
            option = {'type': kind, 'values': values}
            errors = []
            umbriel_studio._validate_leaf(valid, option, 'field', errors)
            self.assertEqual(errors, [], (kind, valid))
            errors = []
            umbriel_studio._validate_leaf(invalid, option, 'field', errors)
            self.assertTrue(errors, (kind, invalid))

    def test_output_layout_fields_are_external_to_studio(self):
        for field, value in (
            ('enabled', False),
            ('mode', '1920x1080@60'),
            ('position', [0, 0]),
            ('scale', 1.0),
            ('transform', 'normal'),
        ):
            draft = {'output': {'DP-1': {field: value}}}
            with self.subTest(field=field), self.assertRaisesRegex(
                    ValueError, 'controlada externamente|layout de monitores'):
                umbriel_studio.validate_draft(draft)
            with self.subTest(serialize=field), self.assertRaises(ValueError):
                umbriel_studio.generate_toml(draft)
        advanced = {'output': {'DP-1': {'layout': {'mode': 'master'}}}}
        umbriel_studio.validate_draft(advanced)
        self.assertEqual(tomllib.loads(umbriel_studio.generate_toml(advanced)), advanced)

        self.owned.parent.mkdir(parents=True, exist_ok=True)
        self.owned.write_text('[output."DP-1"]\nmode = "1920x1080@60"\n')
        with self.assertRaisesRegex(ValueError, 'controlada externamente|layout de monitores'):
            umbriel_studio.current()

    def test_external_monitor_layout_is_owned_per_leaf_without_clobber(self):
        outputs = self.directory / 'hydra' / 'outputs.toml'
        outputs.parent.mkdir(parents=True, exist_ok=True)
        outputs.write_text(
            '# Hydra-owned Umbriel outputs\n'
            '[output."DP-1"]\n'
            'enabled = true\n'
            'mode = "2560x1440@144"\n'
            'position = [0, 0]\n'
            'scale = 1.0\n'
            'transform = "normal"\n'
        )
        external = self.directory / 'monitor.toml'
        external.write_text('[output."DP-2"]\nhdr = "on"\n')
        self.master.write_text(
            '[include]\nfiles = ["hydra/outputs.toml", "monitor.toml"]\n'
        )
        before_outputs = outputs.read_bytes()
        before_external = external.read_bytes()

        state = umbriel_studio.current()
        for field in ('enabled', 'mode', 'position', 'scale', 'transform'):
            path = 'output.DP-1.' + field
            with self.subTest(owned=path):
                self.assertIn(path, state['owned'])
                self.assertIn('hydra/outputs.toml', state['owned'][path])
        self.assertIn('output.DP-2.hdr', state['owned'])
        self.assertNotIn('output.DP-1.hdr', state['owned'])
        self.assertNotIn('output.DP-2.tearing', state['owned'])
        self.assertIn('output.DP-1', state['ownedPaths'])

        draft = {
            'output': {
                'DP-1': {
                    'hdr': 'on',
                    'bit_depth': 10,
                    'workspaces': ['dynamic', 'web'],
                    'layout': {'mode': 'dwindle'},
                },
                'DP-2': {'tearing': True},
            },
        }
        saved = umbriel_studio.save_state(draft, state['revision'], reload=True)
        self.assertEqual(saved['draft'], draft)
        self.assertEqual(outputs.read_bytes(), before_outputs)
        self.assertEqual(external.read_bytes(), before_external)
        self.validate_config()

        for conflict in (
            {'output': {'DP-2': {'hdr': 'off'}}},
            {'output': {'DP-1': {'mode': '1920x1080@60'}}},
        ):
            with self.subTest(conflict=conflict), self.assertRaisesRegex(
                    ValueError, 'controlada externamente'):
                umbriel_studio.save_state(conflict, saved['revision'], reload=True)
            self.assertEqual(outputs.read_bytes(), before_outputs)
            self.assertEqual(external.read_bytes(), before_external)

    def test_general_events_drm_environment_ownership_and_dotted_names(self):
        external = self.directory / 'personal.toml'
        external.write_text(
            '[general]\n'
            'show_cheatsheet = false\n'
            'autostart = ["/usr/bin/a"]\n'
            '[events]\n'
            'lid_close = "lock"\n'
            '[drm]\n'
            'ignored_devices = ["/dev/dri/card1"]\n'
            'ignored_pci_addresses = ["0000:01:00.0"]\n'
            '[environment]\n'
            'MY_VAR = "one"\n'
        )
        self.master.write_text('[include]\nfiles = ["personal.toml"]\n')
        before_external = external.read_bytes()
        state = umbriel_studio.current()
        for path in ('general.show_cheatsheet', 'general.autostart',
                     'events.lid_close', 'drm.ignored_devices',
                     'drm.ignored_pci_addresses', 'environment.MY_VAR'):
            with self.subTest(path=path):
                self.assertIn(path, state['owned'])

        allowed = {
            'general': {'attach_modal_dialogs': False, 'xwayland': False},
            'events': {'lid_open': 'notify-send up'},
            'environment': {'OTHER_VAR': 'three', 'ANOTHER_VAR': 'four'},
        }
        saved = umbriel_studio.save_state(allowed, state['revision'], reload=True)
        self.assertEqual(saved['draft'], allowed)
        self.assertEqual(external.read_bytes(), before_external)
        self.validate_config()

        conflicts = [
            {'general': {'show_cheatsheet': True}},
            {'general': {'autostart': ['/usr/bin/b']}},
            {'events': {'lid_close': 'suspend'}},
            {'drm': {'ignored_devices': ['/dev/dri/card2']}},
            {'drm': {'ignored_pci_addresses': ['0000:02:00.0']}},
            {'environment': {'MY_VAR': 'changed'}},
        ]
        for conflict in conflicts:
            with self.subTest(conflict=conflict), self.assertRaisesRegex(
                    ValueError, 'controlada externamente'):
                umbriel_studio.save_state(conflict, saved['revision'], reload=True)
            self.assertEqual(external.read_bytes(), before_external)

        with self.assertRaisesRegex(ValueError, 'não gerenciada'):
            umbriel_studio.validate_draft({'include': {'files': ['x.toml']}})

    def test_dotted_names_serialize_and_do_not_prefix_conflict(self):
        dotted = {'environment': {'MY.DOTTED.NAME': 'dotted value'}}
        umbriel_studio.validate_draft(dotted)
        text = umbriel_studio.generate_toml(dotted)
        self.assertEqual(tomllib.loads(text), dotted)
        self.assertIn('"MY.DOTTED.NAME" = "dotted value"', text)

        external = self.directory / 'dotted.toml'
        external.write_text(
            '[environment]\n"MY.VAR" = "one"\n'
            '[output."DP.1"]\nmode = "1920x1080@60"\n'
        )
        master_text = '[include]\nfiles = ["dotted.toml"]\n'
        owners, info, _ = umbriel_studio.studio_ownership(
            master_text, self.directory, 'studio.toml')
        self.assertIn('dotted.toml', owners)
        owned, _ = umbriel_studio.serialize_ownership(info)
        self.assertIn('environment.MY.VAR', owned)
        self.assertIn('output.DP.1.mode', owned)
        self.assertTrue(umbriel_studio.find_conflicts(
            {'environment': {'MY.VAR': 'changed'}}, info))
        self.assertFalse(umbriel_studio.find_conflicts(
            {'environment': {'MY.VAR.EXTRA': 'sibling'}}, info))
        self.assertFalse(umbriel_studio.find_conflicts(
            {'output': {'DP.1': {'hdr': 'on'}}}, info))
        self.assertEqual(umbriel_studio.find_conflicts(
            {'output': {'DP.1': {'layout': {'mode': 'master'}}}}, info), [])
        for domain in ('general', 'events', 'drm', 'environment', 'output'):
            self.assertIn(domain, umbriel_studio.STUDIO_DOMAINS)
        self.assertNotIn('include', umbriel_studio.STUDIO_DOMAINS)

    def test_missing_required_include_does_not_block_state(self):
        self.master.write_text(
            '[include]\nfiles = ["gone.toml"]\n'
            '[general]\nshow_cheatsheet = false\n')
        state = umbriel_studio.current()
        self.assertEqual(state['files'], ['config.toml'])
        self.assertIn('general.show_cheatsheet', state['owned'])

    def test_empty_tables_are_pruned_from_studio_fragment(self):
        draft = {
            'output': {'DP-1': {}},
            'environment': {},
            'general': {'autostart': []},
        }
        text = umbriel_studio.generate_toml(draft)
        self.assertEqual(tomllib.loads(text), {'general': {'autostart': []}})
        self.assertNotIn('[output', text)
        self.assertNotIn('[environment]', text)

        state = umbriel_studio.current()
        saved = umbriel_studio.save_state({'output': {'DP-1': {}}}, state['revision'], reload=False)
        self.assertEqual(saved['draft'], {})
        self.assertNotIn('[output', self.owned.read_text())
        self.validate_config()


if __name__ == '__main__':
    unittest.main()
