import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import tomllib
import unittest
from unittest.mock import patch

SCRIPTS = Path(__file__).resolve().parents[1]
ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(SCRIPTS))
import umbriel_appearance
import umbriel_config
import umbriel_studio


def rendered(focused, unfocused, outer, marker='template'):
    return (
        '# ' + marker + '\n'
        '[colors]\n'
        'background = "#101010ff"\n'
        'text_primary = "#eeeeeeff"\n'
        'accent_primary = "#7aa3ffff"\n'
        '\n'
        '[colors.border]\n'
        'focused = "' + focused + '"\n'
        'unfocused = "' + unfocused + '"\n'
        'outer = "' + outer + '"\n'
    )


class UmbrielAppearanceTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.directory = self.root / 'umbriel'
        self.directory.mkdir()
        self.cache = self.root / 'cache'
        self.cache.mkdir()
        patched = patch.object(umbriel_config, 'config_dir', return_value=self.directory)
        patched.start()
        self.addCleanup(patched.stop)
        env = patch.dict(os.environ, {
            'HOME': str(self.root),
            'XDG_CONFIG_HOME': str(self.root / 'config'),
            'XDG_CACHE_HOME': str(self.cache),
            'HYDRA_CACHE_DIR': str(self.cache),
        })
        env.start()
        self.addCleanup(env.stop)
        self.reload_failure = {'on': False}
        self.mutate_studio = {'on': False}
        self.studio = self.directory / 'hydra' / 'studio.toml'
        real_run = subprocess.run

        def run(command, *args, **kwargs):
            if command[:3] == ['umbriel', 'msg', 'config-reload']:
                if self.reload_failure['on']:
                    return subprocess.CompletedProcess(command, 1, '', 'reload refused')
                return subprocess.CompletedProcess(command, 0, '', '')
            if command[:3] == ['umbriel', 'config', 'validate'] and self.mutate_studio['on']:
                self.mutate_studio['on'] = False
                text = self.studio.read_text()
                self.studio.write_text(text + '# concurrent edit\n')
            return real_run(command, *args, **kwargs)

        runner = patch.object(subprocess, 'run', side_effect=run)
        runner.start()
        self.addCleanup(runner.stop)
        self.master = self.directory / 'config.toml'
        self.theme = self.directory / 'hydra' / 'theme.toml'
        self.cache_file = self.cache / 'umbriel-theme.toml'

    def initial_theme(self):
        self.master.write_text('# personal master\n[general]\nshow_cheatsheet = false\n')
        umbriel_config.commit(
            'theme', rendered('#111111ff', '#222222ff', '#333333ff'), reload=False)

    def save_studio(self, draft, reload=False):
        state = umbriel_studio.current()
        return umbriel_studio.save_state(draft, state['revision'], reload=reload)

    def test_manual_border_commit_reconciles_theme_atomically(self):
        self.initial_theme()
        before_master = self.master.read_text()
        self.cache_file.write_text(rendered('#999999ff', '#888888ff', '#777777ff'))

        self.save_studio({'colors': {'border': {'focused': '#abcdef12'}}})

        theme = tomllib.loads(self.theme.read_text())
        self.assertEqual(theme['colors']['border'], {
            'unfocused': '#888888ff', 'outer': '#777777ff'})
        self.assertIn('[colors.border]', self.theme.read_text())
        self.assertEqual(tomllib.loads(self.studio.read_text())['colors']['border'],
                         {'focused': '#abcdef12'})
        self.assertTrue(self.master.read_text().startswith('# personal master\n'))
        self.assertEqual(tomllib.loads(self.master.read_text())['general'],
                         tomllib.loads(before_master)['general'])
        self.assertEqual(list(self.directory.rglob('.candidate-*')), [])

    def test_studio_save_includes_reconciled_theme_when_master_omits_it(self):
        self.theme.parent.mkdir(parents=True, exist_ok=True)
        self.theme.write_text(rendered('#111111ff', '#222222ff', '#333333ff'))
        self.master.write_text('# personal master\n[general]\nshow_cheatsheet = false\n')
        self.cache_file.write_text(rendered('#999999ff', '#888888ff', '#777777ff'))

        self.save_studio({'colors': {'border': {'focused': '#abcdef12'}}})

        master = tomllib.loads(self.master.read_text())
        optional = master['include']['optional']['files']
        self.assertIn('hydra/theme.toml', optional)
        self.assertIn('hydra/studio.toml', optional)
        theme = tomllib.loads(self.theme.read_text())
        self.assertEqual(theme['colors']['border'], {
            'unfocused': '#888888ff', 'outer': '#777777ff'})
        self.assertEqual(list(self.directory.rglob('.candidate-*')), [])

    def test_template_application_preserves_committed_manual_keys(self):
        self.initial_theme()
        self.cache_file.write_text(rendered('#999999ff', '#888888ff', '#777777ff'))
        self.save_studio({'colors': {'border': {'focused': '#abcdef12'}}})
        before_master = self.master.read_text()
        before_studio = self.studio.read_text()

        self.cache_file.write_text(rendered('#aaaaaaff', '#bbbbbbff', '#ccccccff', 'new'))
        umbriel_config.commit(
            'theme', rendered('#aaaaaaff', '#bbbbbbff', '#ccccccff', 'new'), reload=False)

        theme = tomllib.loads(self.theme.read_text())
        self.assertEqual(theme['colors']['border'], {
            'unfocused': '#bbbbbbff', 'outer': '#ccccccff'})
        self.assertEqual(theme['colors']['accent_primary'], '#7aa3ffff')
        self.assertNotIn('focused', theme['colors']['border'])
        self.assertEqual(self.studio.read_text(), before_studio)
        self.assertEqual(
            tomllib.loads(self.master.read_text()),
            tomllib.loads(before_master))
        self.assertIn('# new', self.theme.read_text())
        self.assertEqual(list(self.directory.rglob('.candidate-*')), [])

    def test_manual_save_without_cache_preserves_existing_theme_borders(self):
        self.initial_theme()
        self.save_studio({'colors': {'border': {'focused': '#abcdef12'}}})

        theme = tomllib.loads(self.theme.read_text())
        self.assertEqual(theme['colors']['border'], {
            'unfocused': '#222222ff', 'outer': '#333333ff'})
        self.assertEqual(list(self.directory.rglob('.candidate-*')), [])

    def test_switching_back_to_auto_restores_rendered_theme_colors(self):
        self.initial_theme()
        self.cache_file.write_text(rendered('#999999ff', '#888888ff', '#777777ff'))
        self.save_studio({'colors': {'border': {
            'focused': '#abcdef12', 'unfocused': '#010203ff', 'outer': '#040506ff'}}})
        self.assertNotIn('border',
                         tomllib.loads(self.theme.read_text()).get('colors', {}))
        self.cache_file.write_text(rendered('#aaaaaaff', '#bbbbbbff', '#ccccccff', 'new'))
        umbriel_config.commit(
            'theme', rendered('#aaaaaaff', '#bbbbbbff', '#ccccccff', 'new'), reload=False)

        self.save_studio({})

        theme = tomllib.loads(self.theme.read_text())
        self.assertEqual(theme['colors']['border'], {
            'focused': '#aaaaaaff', 'unfocused': '#bbbbbbff', 'outer': '#ccccccff'})
        self.assertNotIn('colors', tomllib.loads(self.studio.read_text()))
        self.assertEqual(list(self.directory.rglob('.candidate-*')), [])

    def test_palette_override_tracks_template_and_restores_without_cache(self):
        self.initial_theme()
        state = umbriel_studio.current()
        self.assertNotIn('colors.accent_primary', state['owned'])
        self.assertNotIn('colors.border.focused', state['owned'])
        self.assertIn('colors.background', state['owned'])
        self.save_studio({'colors': {'accent_primary': '#abcdef12'}})
        self.assertNotIn('accent_primary', tomllib.loads(self.theme.read_text())['colors'])
        updated = rendered('#111111ff', '#222222ff', '#333333ff').replace('#7aa3ffff', '#876543ff')
        umbriel_config.commit('theme', updated, reload=False)
        self.assertNotIn('accent_primary', tomllib.loads(self.theme.read_text())['colors'])
        self.assertEqual(tomllib.loads(self.studio.read_text())['colors']['accent_primary'], '#abcdef12')
        self.save_studio({})
        self.assertEqual(self.theme.read_text(), updated)

    def test_external_theme_suffix_still_owns_palette_and_border(self):
        external = self.root / 'personal' / 'hydra' / 'theme.toml'
        external.parent.mkdir(parents=True)
        external.write_text('[colors]\nerror = "#112233ff"\n[colors.border]\nouter = "#445566ff"\n')
        self.master.write_text('[include]\nfiles = [' + json.dumps(str(external)) + ']\n')
        state = umbriel_studio.current()
        for path in ('colors.error', 'colors.border.outer'):
            self.assertIn(str(external), state['owned'][path])
        with self.assertRaisesRegex(ValueError, 'controlada externamente'):
            self.save_studio({'colors': {'error': '#abcdef12'}})

    def test_failed_palette_save_restores_empty_master(self):
        self.master.write_text('')
        self.reload_failure['on'] = True
        with self.assertRaisesRegex(ValueError, 'reload refused'):
            self.save_studio({'colors': {'warning': '#abcdef12'}}, reload=True)
        self.assertEqual(self.master.read_bytes(), b'')
        self.assertFalse(self.studio.exists())

    def test_external_personal_border_owner_is_not_bypassed(self):
        personal = self.directory / 'personal.toml'
        personal.write_text('[colors.border]\nfocused = "#444444ff"\n')
        self.master.write_text('[include]\nfiles = ["personal.toml"]\n')
        umbriel_config.commit(
            'theme', rendered('#111111ff', '#222222ff', '#333333ff'), reload=False)
        before_master = self.master.read_bytes()
        before_theme = self.theme.read_bytes()
        before_personal = personal.read_bytes()

        state = umbriel_studio.current()
        with self.assertRaisesRegex(ValueError, 'controlada externamente'):
            umbriel_studio.save_state(
                {'colors': {'border': {'focused': '#abcdef12'}}},
                state['revision'], reload=False)

        self.assertEqual(self.master.read_bytes(), before_master)
        self.assertEqual(self.theme.read_bytes(), before_theme)
        self.assertEqual(personal.read_bytes(), before_personal)
        self.assertFalse(self.studio.exists())

    def test_reload_failure_rolls_back_theme_studio_and_master(self):
        self.initial_theme()
        self.cache_file.write_text(rendered('#999999ff', '#888888ff', '#777777ff'))
        before_master = self.master.read_bytes()
        before_theme = self.theme.read_bytes()
        self.assertFalse(self.studio.exists())

        self.reload_failure['on'] = True
        with self.assertRaisesRegex(ValueError, 'reload refused'):
            self.save_studio({'colors': {'border': {'focused': '#abcdef12'},
                                         'accent_primary': '#556677ff'}}, reload=True)

        self.assertEqual(self.master.read_bytes(), before_master)
        self.assertEqual(self.theme.read_bytes(), before_theme)
        self.assertFalse(self.studio.exists())
        self.assertEqual(list(self.directory.rglob('.candidate-*')), [])

    def test_concurrent_studio_edit_aborts_template_application(self):
        self.initial_theme()
        self.save_studio({'colors': {'border': {'focused': '#abcdef12'}}})
        before_master = self.master.read_bytes()
        before_theme = self.theme.read_bytes()
        before_studio = self.studio.read_bytes()
        self.mutate_studio['on'] = True

        with self.assertRaisesRegex(ValueError, 'changed during validation'):
            umbriel_config.commit(
                'theme', rendered('#aaaaaaff', '#bbbbbbff', '#ccccccff'), reload=False)

        self.assertEqual(self.master.read_bytes(), before_master)
        self.assertEqual(self.theme.read_bytes(), before_theme)
        self.assertNotEqual(self.studio.read_bytes(), before_studio)
        self.assertEqual(list(self.directory.rglob('.candidate-*')), [])

    def test_discover_payload_resolves_relative_shaders_and_preserves_fields(self):
        self.master.write_text('[include]\nfiles = ["effects.toml"]\n')
        effects = self.directory / 'effects.toml'
        effects.write_text(
            '[effects]\n'
            'border = "hydra-gradient-test"\n\n'
            '[effects.preset." hydra-gradient-test "]\n'
            'kind = "border"\n'
            'palette = true\n'
            'shader = "shaders/gradient.glsl"\n'
            'padding = 32\n'
            'speed = 2.5\n'
            'animated = false\n'
            'overlay = "soft"\n\n'
            '[effects.preset." hydra-gradient-test ".light]\n'
            'spread = 72\n'
            'intensity = 1.75\n'
            'threshold = 0.25\n\n'
            '[effects.preset.locked-other]\n'
            'kind = "window"\n'
            'shader = "other.glsl"\n'
            'palette = false\n')
        shader = self.directory / 'shaders' / 'gradient.glsl'
        shader.parent.mkdir()
        shader.write_text('// shader\n')

        payload = umbriel_appearance.discover_payload()

        self.assertEqual(payload['border'], 'hydra-gradient-test')
        by_name = {item['name']: item['preset'] for item in payload['presets']}
        self.assertEqual(set(by_name), {'hydra-gradient-test', 'locked-other'})
        preset = by_name['hydra-gradient-test']
        self.assertEqual(preset['shader'], str(shader.resolve()))
        self.assertEqual(preset['padding'], 32)
        self.assertEqual(preset['speed'], 2.5)
        self.assertIs(preset['animated'], False)
        self.assertEqual(preset['overlay'], 'soft')
        self.assertEqual(preset['light'], {
            'spread': 72, 'intensity': 1.75, 'threshold': 0.25})
        self.assertEqual(by_name['locked-other']['kind'], 'window')

    def test_discover_payload_resolves_included_bundled_gradient_asset(self):
        asset = (ROOT / 'Assets' / 'Umbriel' / 'Effects' / 'border' /
                 'hydra-gradient-perimeter' / 'effect.toml')
        self.master.write_text('[include]\nfiles = [' + json.dumps(str(asset)) + ']\n')

        payload = umbriel_appearance.discover_payload()

        by_name = {item['name']: item['preset'] for item in payload['presets']}
        preset = by_name['hydra-gradient-perimeter']
        self.assertEqual(preset['shader'], str((asset.parent / 'shader.glsl').resolve()))
        self.assertTrue(preset['shader'].endswith(
            '/Assets/Umbriel/Effects/border/hydra-gradient-perimeter/shader.glsl'))
        self.assertEqual(preset['padding'], 24)
        self.assertEqual(preset['speed'], 1.0)
        self.assertIs(preset['animated'], True)
        self.assertEqual(preset['light'], {
            'spread': 48, 'intensity': 1.0, 'threshold': 0.45})

    def test_draft_sync_command_is_rejected_without_touching_disk(self):
        config_home = self.root / 'cli-config'
        cache_home = self.root / 'cli-cache'
        theme = config_home / 'umbriel' / 'hydra' / 'theme.toml'
        theme.parent.mkdir(parents=True)
        theme.write_text(rendered('#111111ff', '#222222ff', '#333333ff'))
        cache_home.mkdir()
        env = dict(os.environ,
                   HOME=str(self.root),
                   XDG_CONFIG_HOME=str(config_home),
                   XDG_CACHE_HOME=str(cache_home),
                   HYDRA_CACHE_DIR=str(cache_home))
        result = subprocess.run(
            [sys.executable, str(SCRIPTS / 'umbriel_appearance.py'), 'sync',
             '["focused"]'],
            capture_output=True, text=True, env=env)
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(theme.read_text(),
                         rendered('#111111ff', '#222222ff', '#333333ff'))

    def test_missing_template_source_reports_actionable_error(self):
        env = dict(os.environ,
                   HOME=str(self.root),
                   XDG_CONFIG_HOME=str(self.root / 'cli-config'),
                   XDG_CACHE_HOME=str(self.cache),
                   HYDRA_CACHE_DIR=str(self.cache))
        result = subprocess.run(
            [sys.executable, str(SCRIPTS / 'umbriel_config.py'), 'theme',
             str(self.cache / 'missing.toml')],
            capture_output=True, text=True, env=env)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('template Umbriel', result.stderr)
        result = subprocess.run(
            ['bash', str(ROOT / 'Scripts/bash/template-apply.sh'), 'umbriel'],
            capture_output=True, text=True, env=env)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('template Umbriel', result.stderr)
        self.assertIn(str(self.cache / 'hydra' / 'umbriel-theme.toml'), result.stderr)


if __name__ == '__main__':
    unittest.main()
