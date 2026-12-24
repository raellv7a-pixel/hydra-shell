import os
from pathlib import Path
import sys
import tempfile
import unittest

SCRIPTS = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(SCRIPTS))
import umbriel_effects


def write_effect(root, kind, folder, shader, body=None):
    directory = root / kind / folder
    directory.mkdir(parents=True, exist_ok=True)
    if body is None:
        body = (
            f'[effects.preset.{folder}]\n'
            'kind = "border"\n'
            f'shader = {shader!r}\n'
            'palette = true\n'
        )
    (directory / 'effect.toml').write_text(body)
    return directory


class UmbrielEffectsTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)

    def test_catalog_exposes_bundled_hydra_gradients_separately(self):
        system = self.root / 'system'
        config = self.root / 'config'
        system.mkdir()
        config.mkdir()

        payload = umbriel_effects.catalog(
            system_dir=system, config_root=config,
            bundled_dir=umbriel_effects.DEFAULT_BUNDLED_DIR)

        self.assertTrue(payload['ok'])
        self.assertEqual(payload['installed'], [])
        self.assertTrue(payload['bundledAvailable'])
        names = {entry['name']: entry for entry in payload['bundled']}
        self.assertEqual(sorted(names), [
            'hydra-gradient-diagonal', 'hydra-gradient-horizontal',
            'hydra-gradient-perimeter', 'hydra-gradient-vertical'])
        for name, entry in names.items():
            with self.subTest(name=name):
                self.assertEqual(entry['source'], 'bundled')
                self.assertEqual(entry['kind'], 'border')
                self.assertTrue(entry['shaderExists'])
                self.assertEqual(entry['preset']['kind'], 'border')
                self.assertIs(entry['preset']['palette'], True)
                self.assertEqual(entry['preset']['padding'], 24)
                self.assertEqual(entry['preset']['speed'], 1.0)
                self.assertIs(entry['preset']['animated'], True)
                self.assertEqual(entry['preset']['light'], {
                    'spread': 48, 'intensity': 1.0, 'threshold': 0.45})
                shader = Path(entry['shader'])
                self.assertTrue(umbriel_effects._is_within(
                    shader, umbriel_effects.DEFAULT_BUNDLED_DIR))
                self.assertIn(name, str(shader))

    def test_installed_shaders_are_confined_to_trusted_tree(self):
        system = self.root / 'system'
        outside = self.root / 'outside.glsl'
        outside.write_text('// outside\n')
        write_effect(system, 'border', 'valid', 'shader.glsl')
        (system / 'border' / 'valid' / 'shader.glsl').write_text('// valid\n')
        write_effect(system, 'border', 'escape', '../../../outside.glsl')
        write_effect(system, 'border', 'absolute', str(outside))
        external = write_effect(self.root / 'other', 'border', 'external', 'shader.glsl')
        linked = system / 'border' / 'linked'
        linked.mkdir()
        (linked / 'effect.toml').symlink_to(external / 'effect.toml')
        write_effect(system, 'border', 'symlink', 'shader.glsl')
        os.symlink(outside, system / 'border' / 'symlink' / 'shader.glsl')
        write_effect(system, 'border', 'missing', 'missing.glsl')

        entries, diagnostics, available, root = umbriel_effects.discover_installed(system)

        self.assertTrue(available)
        self.assertEqual(root, system)
        by_name = {entry['name']: entry for entry in entries}
        self.assertEqual(sorted(by_name), ['missing', 'valid'])
        self.assertIs(by_name['valid']['shaderExists'], True)
        self.assertIs(by_name['missing']['shaderExists'], False)
        self.assertEqual(
            sum('outside the installed effects folder' in item['message']
                for item in diagnostics), 4)
        self.assertEqual(len(diagnostics), 4)

        bundled = self.root / 'bundled'
        write_effect(bundled, 'border', 'escape', '../../../outside.glsl')
        bundled_entries, bundled_diagnostics, available, _ = umbriel_effects.discover_bundled(bundled)
        self.assertTrue(available)
        self.assertEqual(bundled_entries, [])
        self.assertTrue(any('outside the bundled effects folder' in item['message']
                            for item in bundled_diagnostics))

    def test_preset_names_are_trimmed_and_collisions_skipped(self):
        system = self.root / 'system'
        directory = system / 'border' / 'mixed'
        directory.mkdir(parents=True)
        (directory / 'shader.glsl').write_text('// shader\n')
        (directory / 'effect.toml').write_text(
            '[effects.preset." padded "]\n'
            'kind = "border"\n'
            'shader = "shader.glsl"\n'
            'palette = true\n\n'
            '[effects.preset."dup"]\n'
            'kind = "border"\n'
            'shader = "shader.glsl"\n'
            'palette = true\n\n'
            '[effects.preset." dup "]\n'
            'kind = "border"\n'
            'shader = "shader.glsl"\n'
            'palette = true\n'
        )

        entries, diagnostics, available, _ = umbriel_effects.discover_installed(system)
        self.assertTrue(available)
        self.assertEqual([entry['name'] for entry in entries], ['dup', 'padded'])
        self.assertTrue(all(entry['name'] == entry['name'].strip() for entry in entries))
        self.assertTrue(any("duplicate preset 'dup'" in item['message']
                            for item in diagnostics))

        config = self.root / 'config'
        config.mkdir()
        (config / 'config.toml').write_text(
            '[include]\nfiles = ["included.toml"]\n')
        (config / 'included.toml').write_text(
            '[effects.preset." ext "]\n'
            'kind = "window"\n'
            'shader = "shader.glsl"\n'
            'palette = false\n'
            '[effects.preset.ext]\n'
            'kind = "window"\n'
            'shader = "other.glsl"\n'
        )
        external, warnings = umbriel_effects.discover_external(config, system)
        self.assertEqual([entry['name'] for entry in external], ['ext'])
        self.assertTrue(any("duplicate external preset 'ext'" in item['message']
                            for item in warnings))


if __name__ == '__main__':
    unittest.main()
