from contextlib import redirect_stdout
import io
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

SCRIPTS = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(SCRIPTS))
import umbriel_config
import umbriel_includes


class UmbrielIncludesTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.directory = self.root / 'umbriel'
        self.directory.mkdir()
        patched = patch.object(umbriel_config, 'config_dir', return_value=self.directory)
        patched.start()
        self.addCleanup(patched.stop)
        self.reload_failure = {'on': False}
        self.reload_mutation = {'on': False}
        self.mutate_during_validation = {'on': False}
        self.calls = []
        real_run = subprocess.run

        def run(command, *args, **kwargs):
            self.assertIsInstance(command, list)
            self.assertFalse(kwargs.get('shell', False))
            self.calls.append(list(command))
            if command[:3] == ['umbriel', 'msg', 'config-reload']:
                if self.reload_failure['on']:
                    if self.reload_mutation['on'] and self.master.exists():
                        text = umbriel_includes._read_preserved(self.master)
                        self.master.write_text(text + '# external during reload\n')
                    return subprocess.CompletedProcess(command, 1, '', 'reload refused')
                return subprocess.CompletedProcess(command, 0, '', '')
            result = real_run(command, *args, **kwargs)
            if command[:3] == ['umbriel', 'config', 'validate'] and self.mutate_during_validation['on']:
                self.mutate_during_validation['on'] = False
                if self.master.exists():
                    text = umbriel_includes._read_preserved(self.master)
                    self.master.write_text(text + '# concurrent edit\n')
            return result

        runner = patch.object(subprocess, 'run', side_effect=run)
        runner.start()
        self.addCleanup(runner.stop)
        self.master = self.directory / 'config.toml'

    def write(self, name, text='# valid\n'):
        path = self.directory / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text)
        return path

    def validate(self, path=None):
        result = subprocess.run(
            ['umbriel', 'config', 'validate', '-c', str(path or self.master)],
            capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)

    def reload_calls(self):
        return [call for call in self.calls if call[:3] == ['umbriel', 'msg', 'config-reload']]

    def test_apply_preserves_unrelated_master_bytes_comments_and_validates(self):
        personal = self.write('personal.toml', '# personal\n[general]\nfocus_on_activate = true\n')
        extra = self.write('extra.toml')
        managed = self.write('hydra/studio.toml')
        master = self.write(
            'config.toml',
            '# user master\n'
            '[general]\n'
            'show_cheatsheet = false # inline keep\n'
            '\n'
            '[include]\n'
            'files = [\n'
            '  "personal.toml", # personal note\n'
            ']\n'
            '\n'
            '[include.optional]\n'
            'files = ["hydra/studio.toml", "missing.toml"]\n'
            '\n'
            '# footer comment\n'
            '[colors]\n'
            'background = "#101010ff"\n')
        before = master.read_bytes()
        state = umbriel_includes.current()
        self.assertTrue(state['editable'])
        self.assertEqual(state['unsupportedReason'], '')
        self.assertEqual([item['path'] for item in state['required']], ['personal.toml'])
        self.assertEqual([item['path'] for item in state['optional']],
                         ['hydra/studio.toml', 'missing.toml'])
        self.assertFalse(state['required'][0]['managed'])
        self.assertTrue(state['optional'][0]['managed'])
        self.assertTrue(state['optional'][0]['exists'])
        self.assertFalse(state['optional'][1]['exists'])
        self.assertEqual(personal.read_text(), '# personal\n[general]\nfocus_on_activate = true\n')
        saved = umbriel_includes.apply(
            ['personal.toml', 'extra.toml'],
            ['hydra/studio.toml', 'later.toml'],
            state['revision'])
        self.assertEqual([item['path'] for item in saved['required']],
                         ['personal.toml', 'extra.toml'])
        self.assertEqual([item['path'] for item in saved['optional']],
                         ['hydra/studio.toml', 'later.toml'])
        self.assertTrue(saved['required'][1]['exists'])
        self.assertFalse(saved['optional'][1]['exists'])
        self.assertNotEqual(saved['revision'], state['revision'])
        text = master.read_text()
        self.assertTrue(text.startswith(
            '# user master\n'
            '[general]\n'
            'show_cheatsheet = false # inline keep\n'
            '\n'
            '[include]\n'
            'files = '))
        self.assertIn('# personal note', text)
        self.assertTrue(text.endswith(
            '\n# footer comment\n'
            '[colors]\n'
            'background = "#101010ff"\n'))
        self.assertEqual(text.count('# personal note'), 1)
        self.assertEqual(len(self.reload_calls()), 1)
        self.assertEqual(list(self.directory.rglob('.includes-candidate-*')), [])
        self.assertEqual(extra.read_text(), '# valid\n')
        self.assertEqual(managed.read_text(), '# valid\n')
        self.assertNotEqual(master.read_bytes(), before)
        self.validate()

    def test_managed_paths_are_protected_against_removal_move_respelling_symlink_and_addition(self):
        self.write('hydra/studio.toml')
        self.write('personal.toml')
        master = self.write(
            'config.toml',
            '[include.optional]\n'
            'files = ["hydra/studio.toml"]\n')
        state = umbriel_includes.current()
        self.assertTrue(state['editable'])
        self.assertTrue(state['optional'][0]['managed'])
        before = master.read_bytes()
        invalid = [
            ([], [], 'Hydra-managed'),
            (['hydra/studio.toml'], [], 'Hydra-managed'),
            ([], ['./hydra/studio.toml'], 'Hydra-managed'),
            ([], ['hydra/studio.toml', 'hydra/settings.toml'], 'Hydra-managed'),
            ([], ['hydra/studio.toml', str(self.directory / 'hydra' / 'theme.toml')], 'Hydra-managed'),
        ]
        for required, optional, message in invalid:
            with self.subTest(required=required, optional=optional), self.assertRaisesRegex(ValueError, message):
                umbriel_includes.apply(required, optional, state['revision'], reload=False)
            self.assertEqual(master.read_bytes(), before)
        alias = self.root / 'alias.toml'
        os.symlink(self.directory / 'hydra' / 'studio.toml', alias)
        with self.assertRaisesRegex(ValueError, 'Hydra-managed'):
            umbriel_includes.apply([], ['hydra/studio.toml', str(alias)], state['revision'], reload=False)
        self.assertEqual(master.read_bytes(), before)
        saved = umbriel_includes.apply(
            [], ['hydra/studio.toml', 'personal.toml'], state['revision'], reload=False)
        self.assertEqual([item['path'] for item in saved['optional']],
                         ['hydra/studio.toml', 'personal.toml'])
        self.assertTrue(saved['optional'][0]['managed'])
        self.validate()

    def test_managed_symlink_leading_outside_remains_protected(self):
        outside = self.write('personal.toml')
        (self.directory / 'hydra').mkdir()
        (self.directory / 'hydra/studio.toml').symlink_to(outside)
        self.write('config.toml', '[include.optional]\nfiles = ["hydra/studio.toml"]\n')
        state = umbriel_includes.current()
        self.assertTrue(state['optional'][0]['managed'])
        with self.assertRaisesRegex(ValueError, 'Hydra-managed'):
            umbriel_includes.apply([], [], state['revision'], reload=False)

    def test_symlink_nested_includes_follow_declaring_directory(self):
        target = self.write('elsewhere/target.toml', '[include]\nfiles = ["child.toml"]\n')
        (self.directory / 'alias.toml').symlink_to(target)
        self.write('config.toml', '[include]\nfiles = ["alias.toml"]\n')
        self.write('child.toml')
        before = umbriel_includes.current()['revision']
        self.write('elsewhere/child.toml')
        self.assertEqual(before, umbriel_includes.current()['revision'])
        self.write('child.toml', '# changed\n')
        self.assertNotEqual(before, umbriel_includes.current()['revision'])

    def test_cli_reads_large_optional_list_from_stdin(self):
        paths = [('a' * 150 + '/') * 2 + str(index) + '.toml' for index in range(450)]
        self.write('config.toml', '[include.optional]\nfiles = ' + json.dumps(paths) + '\n')
        revision = umbriel_includes.current()['revision']
        payload = json.dumps({'optional': paths}) + '\n'
        output = io.StringIO()
        with patch.object(sys, 'argv', ['umbriel_includes.py', 'apply', '-', revision]), \
                patch.object(sys, 'stdin', io.StringIO(payload)), redirect_stdout(output):
            umbriel_includes.main()
        self.assertEqual([row['path'] for row in json.loads(output.getvalue())['optional']], paths)

    def test_new_entry_validation_duplicates_control_chars_self_include_and_shell_literal(self):
        self.write('extra.toml')
        self.write('folder/marker.toml')
        self.master.write_text('[general]\nshow_cheatsheet = false\n')
        state = umbriel_includes.current()
        before = self.master.read_bytes()
        invalid = [
            ([''], [], 'must not be empty'),
            (['  '], [], 'whitespace'),
            (['bad\nname'], [], 'control characters'),
            (['bad\x7fname'], [], 'control characters'),
            (['a' * (umbriel_includes.MAX_PATH_LENGTH + 1)], [], 'too long'),
            (['config.toml'], [], 'cannot include itself'),
            (['./config.toml'], [], 'cannot include itself'),
            (['folder'], [], 'is a directory'),
            (['missing-required.toml'], [], 'Required include file does not exist'),
            (['extra.toml'], ['./extra.toml'], 'Duplicate include path'),
            (['extra.toml', 'extra.toml'], [], 'Duplicate include path'),
            ([], ['extra.toml', 'extra.toml'], 'Duplicate include path'),
        ]
        for required, optional, message in invalid:
            with self.subTest(required=required, optional=optional), self.assertRaisesRegex(ValueError, message):
                umbriel_includes.apply(required, optional, state['revision'], reload=False)
            self.assertEqual(self.master.read_bytes(), before)
        saved = umbriel_includes.apply([], ['absent.toml'], state['revision'], reload=False)
        self.assertEqual(saved['optional'][0]['path'], 'absent.toml')
        self.assertFalse(saved['optional'][0]['exists'])
        self.validate()
        marker = self.root / 'pwned'
        state = umbriel_includes.current()
        payload = '$(touch ' + str(marker) + ').toml'
        before_calls = len(self.reload_calls())
        saved = umbriel_includes.apply([], ['absent.toml', payload], state['revision'], reload=False)
        self.assertEqual(saved['optional'][1]['path'], payload)
        self.assertFalse(marker.exists())
        self.assertEqual(len(self.reload_calls()), before_calls)
        self.validate()

    def test_unsupported_inline_and_invalid_include_shapes_are_read_only_or_rejected(self):
        self.write('personal.toml')
        self.write(
            'config.toml',
            'include = { files = ["personal.toml"] }\n'
            '[general]\n'
            'show_cheatsheet = false\n')
        state = umbriel_includes.current()
        self.assertFalse(state['editable'])
        self.assertIn('include.files', state['unsupportedReason'])
        self.assertEqual([item['path'] for item in state['required']], ['personal.toml'])
        before = self.master.read_bytes()
        with self.assertRaisesRegex(ValueError, 'Unsupported include syntax in config.toml: include.files'):
            umbriel_includes.apply(['personal.toml', 'other.toml'], [], state['revision'], reload=False)
        self.assertEqual(self.master.read_bytes(), before)
        self.write('extra.toml')
        self.master.write_text(
            '[include]\n'
            'optional = {}\n'
            'files = ["personal.toml"]\n')
        state = umbriel_includes.current()
        self.assertFalse(state['editable'])
        self.assertIn('include.optional', state['unsupportedReason'])
        with self.assertRaisesRegex(ValueError, 'Unsupported include syntax in config.toml: include.optional'):
            umbriel_includes.apply(['personal.toml'], ['extra.toml'], state['revision'], reload=False)
        self.assertEqual(self.master.read_text().count('optional = {}'), 1)
        for text, message in [
            ('[general]\nnot valid toml = [\n', 'not valid TOML'),
            ('[include]\nfiles = "not-a-list"\n', 'string array'),
            ('[include.optional]\nfiles = [1]\n', 'string array'),
        ]:
            with self.subTest(text=text):
                self.master.write_text(text)
                with self.assertRaisesRegex(ValueError, message):
                    umbriel_includes.current()

    def test_preflight_native_validation_failure_preserves_master_and_never_reloads(self):
        self.write('config.toml', '[general]\nshow_cheatsheet = false\n')
        bad = self.write('bad.toml', '[general]\nnot_a_real_option = true\n')
        before = self.master.read_bytes()
        state = umbriel_includes.current()
        calls_before = len(self.reload_calls())
        with self.assertRaises(ValueError):
            umbriel_includes.apply(['bad.toml'], [], state['revision'])
        self.assertEqual(self.master.read_bytes(), before)
        self.assertEqual(len(self.reload_calls()), calls_before)
        self.assertEqual(list(self.directory.rglob('.includes-candidate-*')), [])
        self.assertTrue(bad.exists())

    def test_stale_revision_and_change_during_validation_abort_without_writing(self):
        personal = self.write('personal.toml')
        self.master.write_text(
            '[general]\n'
            'show_cheatsheet = false\n'
            '[include.optional]\n'
            'files = ["personal.toml"]\n')
        state = umbriel_includes.current()
        external = self.master.read_text() + '# external\n'
        self.master.write_text(external)
        before_calls = len(self.reload_calls())
        with self.assertRaisesRegex(ValueError, 'changed since it was read'):
            umbriel_includes.apply([], ['personal.toml', 'later.toml'], state['revision'])
        self.assertEqual(self.master.read_text(), external)
        self.assertEqual(len(self.reload_calls()), before_calls)
        state = umbriel_includes.current()
        personal.write_text('# changed included file\n')
        with self.assertRaisesRegex(ValueError, 'changed since it was read'):
            umbriel_includes.apply([], ['personal.toml', 'later.toml'], state['revision'])
        self.assertEqual(self.master.read_text(), external)
        state = umbriel_includes.current()
        self.mutate_during_validation['on'] = True
        with self.assertRaisesRegex(ValueError, 'changed during validation'):
            umbriel_includes.apply([], ['personal.toml', 'later.toml'], state['revision'])
        self.assertIn('# concurrent edit\n', self.master.read_text())
        self.assertEqual(len(self.reload_calls()), before_calls)
        self.assertEqual(list(self.directory.rglob('.includes-candidate-*')), [])

    def test_reload_failure_restores_master_and_absent_master_is_removed(self):
        self.write('personal.toml')
        original = (
            '[general]\n'
            'show_cheatsheet = false\n'
            '[include.optional]\n'
            'files = ["personal.toml"]\n')
        self.master.write_text(original)
        state = umbriel_includes.current()
        self.reload_failure['on'] = True
        with self.assertRaisesRegex(ValueError, 'reload refused'):
            umbriel_includes.apply([], ['personal.toml', 'later.toml'], state['revision'])
        self.assertEqual(self.master.read_text(), original)
        self.assertEqual(list(self.directory.rglob('.includes-candidate-*')), [])
        self.reload_failure['on'] = False
        saved = umbriel_includes.apply([], ['personal.toml', 'later.toml'], state['revision'])
        self.assertEqual([item['path'] for item in saved['optional']], ['personal.toml', 'later.toml'])
        self.validate()
        restored = umbriel_includes.apply([], ['personal.toml'], saved['revision'])
        self.assertEqual([item['path'] for item in restored['optional']], ['personal.toml'])
        self.assertEqual(self.master.read_text(), original)
        self.validate()
        self.master.unlink()
        fresh = umbriel_includes.current()
        self.assertEqual(fresh['required'], [])
        self.assertEqual(fresh['optional'], [])
        self.reload_failure['on'] = True
        with self.assertRaisesRegex(ValueError, 'reload refused'):
            umbriel_includes.apply([], ['absent.toml'], fresh['revision'])
        self.assertFalse(self.master.exists())
        self.reload_failure['on'] = False
        created = umbriel_includes.apply([], ['absent.toml'], fresh['revision'])
        self.assertTrue(self.master.exists())
        self.assertEqual([item['path'] for item in created['optional']], ['absent.toml'])
        self.validate()
        state = umbriel_includes.current()
        self.reload_failure['on'] = True
        self.reload_mutation['on'] = True
        with self.assertRaisesRegex(ValueError, 'leaving it untouched'):
            umbriel_includes.apply([], ['absent.toml', 'later.toml'], state['revision'])
        text = self.master.read_text()
        self.assertIn('later.toml', text)
        self.assertIn('# external during reload', text)
        self.validate()
        self.reload_failure['on'] = False
        self.reload_mutation['on'] = False

    def test_insert_after_complete_multiline_value_or_implied_parent(self):
        for text in ("[include]\nnote = '''\nhello\n# tail'''\n# next\n",
                     "[include.meta]\nnote = 'hello'\n"):
            with self.subTest(text=text):
                data = umbriel_includes._parse(text)
                plan = umbriel_includes._edit_plan(text, data)
                result = umbriel_includes._render_master(text, data, plan, ['extra.toml'], [], '\n')
                expected = umbriel_includes._parse(text)
                expected['include']['files'] = ['extra.toml']
                self.assertEqual(umbriel_includes._parse(result), expected)

    def test_insert_missing_sections_and_clear_lists_preserve_master_prefix(self):
        self.write('personal.toml')
        self.write('extra.toml')
        original = (
            '[general]\n'
            'show_cheatsheet = false\n'
            '\n'
            '[include.optional]\n'
            'files = ["personal.toml"]\n')
        self.master.write_text(original)
        state = umbriel_includes.current()
        saved = umbriel_includes.apply(['extra.toml'], ['personal.toml'], state['revision'], reload=False)
        self.assertTrue(self.master.read_text().startswith(original))
        self.assertEqual([item['path'] for item in saved['required']], ['extra.toml'])
        self.assertEqual([item['path'] for item in saved['optional']], ['personal.toml'])
        self.assertEqual(self.master.read_text(), original + '\n[include]\nfiles = ["extra.toml"]\n')
        self.validate()
        self.master.write_text(
            '[include]\n'
            '# keep this note\n')
        state = umbriel_includes.current()
        saved = umbriel_includes.apply(['extra.toml'], [], state['revision'], reload=False)
        self.assertEqual([item['path'] for item in saved['required']], ['extra.toml'])
        text = self.master.read_text()
        self.assertIn('# keep this note', text)
        self.assertIn('files = ["extra.toml"]', text)
        self.validate()
        state = umbriel_includes.current()
        saved = umbriel_includes.apply([], [], state['revision'], reload=False)
        text = self.master.read_text()
        self.assertIn('# keep this note', text)
        self.assertIn('files = []', text)
        self.validate()
        unchanged = self.master.read_text()
        umbriel_includes.apply([], [], saved['revision'], reload=False)
        self.assertEqual(self.master.read_text(), unchanged)

    def test_order_only_reorder_rewrites_master_in_new_order(self):
        self.write('personal.toml')
        self.write('extra.toml')
        self.master.write_text('[include]\nfiles = ["personal.toml", "extra.toml"]\n')
        state = umbriel_includes.current()
        self.assertTrue(state['editable'])
        saved = umbriel_includes.apply(
            ['extra.toml', 'personal.toml'], [], state['revision'], reload=False)
        self.assertEqual([item['path'] for item in saved['required']],
                         ['extra.toml', 'personal.toml'])
        self.assertNotEqual(saved['revision'], state['revision'])
        files_line = next(
            line for line in self.master.read_text().splitlines() if line.startswith('files'))
        self.assertLess(files_line.index('"extra.toml"'), files_line.index('"personal.toml"'))
        self.validate()

    def test_symlinked_master_is_refused(self):
        target = self.write('real.toml', '[general]\nshow_cheatsheet = false\n')
        os.symlink(target, self.master)
        with self.assertRaisesRegex(ValueError, 'symlinked'):
            umbriel_includes.current()
        with self.assertRaisesRegex(ValueError, 'symlinked'):
            umbriel_includes.apply([], [], None, reload=False)
        self.assertEqual(target.read_text(), '[general]\nshow_cheatsheet = false\n')


if __name__ == '__main__':
    unittest.main()
