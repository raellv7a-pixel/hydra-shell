"""Luciole 1.3 colors.toml contract for fixed and wallpaper-derived palettes."""
import json
import re
from importlib.util import find_spec
from pathlib import Path
import sys
import tomllib
import unittest

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / 'Scripts/python/src/theming'))
from lib.color import Color
from lib.material_spec import generate_spec_palette
from lib.renderer import TemplateRenderer
from lib.scheme import expand_predefined_scheme
from lib.tinted import apply_surface_tint

ROLES = {
    'primary', 'on_primary', 'primary_container', 'on_primary_container',
    'secondary', 'on_secondary', 'secondary_container', 'on_secondary_container',
    'tertiary', 'on_tertiary', 'tertiary_container', 'on_tertiary_container',
    'error', 'on_error', 'error_container', 'on_error_container',
    'surface', 'surface_container_low', 'surface_container',
    'surface_container_high', 'surface_container_highest',
    'on_surface', 'on_surface_variant', 'outline_variant',
    'hover', 'on_hover', 'shadow', 'scrim',
}
HEX = re.compile(r'^#[0-9a-fA-F]{6}$')


class LucioleTemplateTests(unittest.TestCase):
    def palettes(self):
        scheme = json.loads((ROOT / 'Assets/ColorScheme/Hydra-Glacier/Hydra-Glacier.json').read_text())
        # Fixed palette from the authored predefined scheme.
        yield 'predefined', {mode: expand_predefined_scheme(scheme[mode], mode)
                             for mode in ('dark', 'light')}
        # Dynamic palette from a wallpaper seed across both material specs/styles.
        specs = ('2021', '2025') if find_spec('materialyoucolor') else ('2021',)
        for spec in specs:
            for style in ('classic', 'tinted'):
                roles = {}
                for mode in ('dark', 'light'):
                    colors = generate_spec_palette([Color.from_hex('#1e88e5')], mode, 'tonal-spot', spec)
                    apply_surface_tint(colors, 'tonal-spot', style)
                    roles[mode] = colors
                yield f'{spec}-{style}', roles

    def render(self, roles, default_mode):
        renderer = TemplateRenderer(roles, default_mode=default_mode)
        output = renderer.render((ROOT / 'Assets/Templates/luciole.toml').read_text())
        self.assertEqual(renderer._error_count, 0)
        self.assertNotRegex(output, r'\{\{|<\*')
        return tomllib.loads(output)

    def test_three_complete_tables_for_fixed_and_dynamic_palettes(self):
        for source, roles in self.palettes():
            for default_mode in ('dark', 'light'):
                with self.subTest(source=source, default_mode=default_mode):
                    data = self.render(roles, default_mode)
                    self.assertEqual(set(data), {'colors', 'dark', 'light'})
                    for table in ('colors', 'dark', 'light'):
                        self.assertEqual(set(data[table]), ROLES, table)
                        for role, value in data[table].items():
                            self.assertRegex(value, HEX, f'{table}.{role}')
                    # [colors] follows the active mode; explicit tables keep their own mode.
                    for role in ROLES:
                        self.assertEqual(data['colors'][role], data[default_mode][role], role)
                        expected_role = {'hover': 'tertiary', 'on_hover': 'on_tertiary'}.get(role, role)
                        self.assertEqual(data['dark'][role].lower(), roles['dark'][expected_role].lower(), role)
                        self.assertEqual(data['light'][role].lower(), roles['light'][expected_role].lower(), role)
                    self.assertNotEqual(data['dark']['surface'].lower(), data['light']['surface'].lower())
                    self.assertEqual(data['colors']['hover'], roles[default_mode]['tertiary'])
                    self.assertEqual(data['colors']['on_hover'], roles[default_mode]['on_tertiary'])


if __name__ == '__main__':
    unittest.main()
