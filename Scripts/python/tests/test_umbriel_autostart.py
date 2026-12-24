import io
import json
import os
import shutil
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from contextlib import redirect_stdout
from unittest.mock import patch

SCRIPTS = Path(__file__).resolve().parents[1]
ROOT = SCRIPTS.parents[1]
sys.path.insert(0, str(SCRIPTS))
import umbriel_autostart
import umbriel_config


PROVISIONED_MASTER = (
    '# user master\n'
    '[general]\n'
    'show_cheatsheet = false # inline keep\n'
    'autostart = [\n'
    '  "notify-send ready", # user command\n'
    '  "qs -c hydra-shell -d", # Hydra keybind provisioning\n'
    ']\n'
    '\n'
    '[include]\n'
    'files = ["personal.toml"]\n'
    '\n'
    '[colors]\n'
    'background = "#101010ff"\n'
)


class UmbrielAutostartTests(unittest.TestCase):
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
        self.mutate_include_during_validation = {'on': False, 'path': None, 'text': ''}
        self.calls = []
        self.master = self.directory / 'config.toml'
        self.write('personal.toml', '[general]\nfocus_on_activate = true\n')
        real_run = subprocess.run

        def run(command, *args, **kwargs):
            self.assertIsInstance(command, list)
            self.assertFalse(kwargs.get('shell', False))
            self.calls.append(list(command))
            if command[:3] == ['umbriel', 'msg', 'config-reload']:
                if self.reload_failure['on']:
                    if self.reload_mutation['on'] and self.master.exists():
                        text = self.master.read_text()
                        self.master.write_text(text + '# external during reload\n')
                    return subprocess.CompletedProcess(command, 1, '', 'reload refused')
                return subprocess.CompletedProcess(command, 0, '', '')
            result = real_run(command, *args, **kwargs)
            if command[:3] == ['umbriel', 'config', 'validate'] and self.mutate_during_validation['on']:
                self.mutate_during_validation['on'] = False
                if self.master.exists():
                    text = self.master.read_text()
                    self.master.write_text(text + '# concurrent edit\n')
            if command[:3] == ['umbriel', 'config', 'validate'] and self.mutate_include_during_validation['on']:
                self.mutate_include_during_validation['on'] = False
                target = self.mutate_include_during_validation['path']
                if target is not None:
                    target.write_text(self.mutate_include_during_validation['text'])
            return result

        runner = patch.object(subprocess, 'run', side_effect=run)
        runner.start()
        self.addCleanup(runner.stop)

    def write(self, name, text):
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

    def validate_calls(self):
        return [call for call in self.calls if call[:3] == ['umbriel', 'config', 'validate']]

    def assert_no_staging_left(self):
        self.assertEqual(list(self.directory.rglob('.*candidate*')), [])

    def test_state_detects_only_hydra_provisioned_master_autostart(self):
        self.master.write_text(PROVISIONED_MASTER)
        state = umbriel_autostart.current()
        self.assertTrue(state['provisioned'])
        self.assertTrue(state['editable'])
        self.assertEqual(state['commands'], ['notify-send ready', 'qs -c hydra-shell -d'])
        self.assertEqual(state['protected'], ['qs -c hydra-shell -d'])
        self.assertEqual(state['masterFile'], str(self.master))
        self.assertEqual(state['configDir'], str(self.directory))
        self.assertEqual(state['unsupportedReason'], '')

        self.master.write_text('[general]\nautostart = ["notify-send ready"]\n')
        state = umbriel_autostart.current()
        self.assertFalse(state['provisioned'])
        self.assertFalse(state['editable'])

        self.master.write_text('[general]\nshow_cheatsheet = false\n')
        state = umbriel_autostart.current()
        self.assertFalse(state['provisioned'])
        self.assertFalse(state['editable'])
        self.assertEqual(state['commands'], [])
        self.assertEqual(state['protected'], [])

    def test_canonical_runtime_autostart_is_protected_like_legacy(self):
        from umbriel_keybinds import hydra_autostart_command
        command = hydra_autostart_command()
        self.master.write_text(
            '# user master\n[general]\nautostart = [\n'
            '  "notify-send ready",\n'
            '  ' + json.dumps(command, ensure_ascii=False) + ',\n'
            ']\n')
        state = umbriel_autostart.current()
        self.assertTrue(state['provisioned'])
        self.assertTrue(state['editable'])
        self.assertEqual(state['protected'], [command])
        before = self.master.read_bytes()
        with self.assertRaisesRegex(ValueError, 'must be preserved'):
            umbriel_autostart.apply(['notify-send ready'], state['revision'], reload=False)
        self.assertEqual(self.master.read_bytes(), before)
        with self.assertRaisesRegex(ValueError, 'cannot be added or changed'):
            umbriel_autostart.apply(['notify-send ready', command, command + ' --x'],
                                    state['revision'], reload=False)
        self.assertEqual(self.master.read_bytes(), before)
        saved = umbriel_autostart.apply(['notify-send ready', command, 'foot --server'], state['revision'])
        self.assertEqual(saved['commands'], ['notify-send ready', command, 'foot --server'])
        self.assertIn('foot --server', self.master.read_text())
        self.validate()

    def test_apply_preserves_hydra_entry_unrelated_toml_and_validates(self):
        self.master.write_text(PROVISIONED_MASTER)
        personal = self.directory / 'personal.toml'
        personal_before = personal.read_text()
        state = umbriel_autostart.current()
        saved = umbriel_autostart.apply(
            ['notify-send ready', 'qs -c hydra-shell -d', 'foot --server'],
            state['revision'])
        self.assertEqual(saved['commands'], [
            'notify-send ready', 'qs -c hydra-shell -d', 'foot --server'])
        self.assertEqual(saved['protected'], ['qs -c hydra-shell -d'])
        self.assertNotEqual(saved['revision'], state['revision'])
        text = self.master.read_text()
        self.assertTrue(text.startswith(
            '# user master\n'
            '[general]\n'
            'show_cheatsheet = false # inline keep\n'
            'autostart = '))
        self.assertTrue(text.endswith(
            '\n\n[include]\n'
            'files = ["personal.toml"]\n'
            '\n[colors]\n'
            'background = "#101010ff"\n'))
        self.assertIn('# user command', text)
        self.assertIn('# Hydra keybind provisioning', text)
        self.assertEqual(text.count('"qs -c hydra-shell -d"'), 1)
        self.assertEqual(personal.read_text(), personal_before)
        self.assertEqual(len(self.validate_calls()), 1)
        self.assertEqual(len(self.reload_calls()), 1)
        self.assert_no_staging_left()
        self.validate()

        restored = umbriel_autostart.apply(
            ['notify-send ready', 'qs -c hydra-shell -d'], saved['revision'])
        self.assertEqual(restored['commands'], ['notify-send ready', 'qs -c hydra-shell -d'])
        self.assertEqual(len(self.reload_calls()), 2)
        self.validate()

    def test_apply_rejects_removing_changing_or_adding_hydra_entries(self):
        self.master.write_text(PROVISIONED_MASTER)
        state = umbriel_autostart.current()
        before = self.master.read_bytes()
        cases = [
            ([], 'must be preserved'),
            (['notify-send ready'], 'must be preserved'),
            (['notify-send ready', 'qs -c hydra-shell -d --changed'], 'must be preserved'),
            (['notify-send ready', 'qs -c hydra-shell -d', 'qs -c hydra-shell -x'],
             'cannot be added or changed'),
        ]
        for commands, message in cases:
            with self.subTest(commands=commands), self.assertRaisesRegex(ValueError, message):
                umbriel_autostart.apply(commands, state['revision'], reload=False)
            self.assertEqual(self.master.read_bytes(), before)
        self.assertEqual(self.reload_calls(), [])
        self.assert_no_staging_left()

    def test_apply_validates_command_list_shape_and_characters(self):
        self.master.write_text(PROVISIONED_MASTER)
        state = umbriel_autostart.current()
        before = self.master.read_bytes()
        cases = [
            (['notify-send ready', 'qs -c hydra-shell -d', ''], 'must not be empty'),
            (['notify-send ready', 'qs -c hydra-shell -d', ' foot'], 'whitespace'),
            (['notify-send ready', 'qs -c hydra-shell -d', 'bad\ncmd'], 'control'),
            (['notify-send ready', 'qs -c hydra-shell -d', 'bad\x7fcmd'], 'control'),
            (['notify-send ready', 'qs -c hydra-shell -d', 'x' * (umbriel_autostart.MAX_COMMAND_LENGTH + 1)],
             'too long'),
            (['notify-send ready', 'qs -c hydra-shell -d', 'notify-send ready'], 'Duplicate'),
            (['notify-send ready', 'qs -c hydra-shell -d', 7], 'string array'),
            ('notify-send ready', 'string array'),
        ]
        for commands, message in cases:
            with self.subTest(commands=commands), self.assertRaisesRegex(ValueError, message):
                umbriel_autostart.apply(commands, state['revision'], reload=False)
            self.assertEqual(self.master.read_bytes(), before)
        self.assertEqual(self.reload_calls(), [])

    @unittest.skipUnless(shutil.which('node'), 'Node required to execute the QML JavaScript helper')
    def test_client_autostart_validation_limits_match_producer(self):
        logic = ROOT / 'Modules' / 'Panels' / 'Settings' / 'Tabs' / 'Umbriel' / 'UmbrielGeneralLogic.js'
        runner = (
            "const fs=require('fs'),vm=require('vm');"
            "const ctx=vm.createContext({});"
            "vm.runInContext(fs.readFileSync(process.argv[1],'utf8').replace(/^\\.pragma library\\s*/,''),ctx);"
            "console.log(JSON.stringify(vm.runInContext(process.argv[2],ctx)));"
        )
        max_commands = umbriel_autostart.MAX_COMMANDS
        max_length = umbriel_autostart.MAX_COMMAND_LENGTH
        result = json.loads(subprocess.check_output([
            'node', '-e', runner, str(logic),
            "({"
            " lastAllowed: canAddAutostartCommand(%d),"
            " atLimit: canAddAutostartCommand(%d),"
            " maxLengthOk: validateAutostartCommand('x'.repeat(%d)).ok,"
            " astral: validateAutostartCommand(String.fromCodePoint(0x10400).repeat(%d)).ok,"
            " dotted: validateEnvironmentName('MY.DOTTED.NAME').ok,"
            " overLength: (() => { const r = validateAutostartCommand('x'.repeat(%d)); return [r.ok, r.reason]; })(),"
            " blank: (() => { const r = validateAutostartCommand('   '); return [r.ok, r.reason]; })()"
            "})" % (max_commands - 1, max_commands, max_length, max_length, max_length + 1)
        ], text=True))
        self.assertTrue(result['lastAllowed'])
        self.assertFalse(result['atLimit'])
        self.assertTrue(result['maxLengthOk'])
        self.assertTrue(result['astral'])
        self.assertTrue(result['dotted'])
        self.assertEqual(result['overLength'], [False, 'too-long'])
        self.assertEqual(result['blank'], [False, 'empty'])

    def test_invalid_protected_duplicates_are_read_only(self):
        self.master.write_text(PROVISIONED_MASTER.replace('notify-send ready', 'qs -c hydra-shell -d'))
        state = umbriel_autostart.current()
        self.assertFalse(state['editable'])
        self.assertIn('Duplicate', state['unsupportedReason'])

    def test_cli_reads_large_command_list_from_stdin(self):
        self.master.write_text(PROVISIONED_MASTER)
        commands = ['qs -c hydra-shell -d'] + ['echo ' + str(i) + 'x' * 4000 for i in range(34)]
        revision = umbriel_autostart.current()['revision']
        output = io.StringIO()
        with patch.object(sys, 'argv', ['umbriel_autostart.py', 'apply', '-', revision]), \
                patch.object(sys, 'stdin', io.StringIO(json.dumps({'commands': commands}) + '\n')), \
                redirect_stdout(output):
            umbriel_autostart.main()
        self.assertEqual(umbriel_autostart.current()['commands'], commands)

    def test_unprovisioned_or_unsupported_master_is_never_edited(self):
        self.master.write_text('[general]\nautostart = ["notify-send ready"]\n')
        before = self.master.read_bytes()
        state = umbriel_autostart.current()
        self.assertFalse(state['provisioned'])
        with self.assertRaisesRegex(ValueError, 'not Hydra-provisioned'):
            umbriel_autostart.apply(['notify-send ready', 'qs -c hydra-shell -d'], state['revision'])
        self.assertEqual(self.master.read_bytes(), before)

        self.master.write_text(
            'general = { autostart = ["qs -c hydra-shell -d"], show_cheatsheet = false }\n')
        before = self.master.read_bytes()
        state = umbriel_autostart.current()
        self.assertTrue(state['provisioned'])
        self.assertFalse(state['editable'])
        self.assertEqual(state['unsupportedReason'], 'general.autostart')
        with self.assertRaisesRegex(ValueError, 'Unsupported autostart syntax'):
            umbriel_autostart.apply(['qs -c hydra-shell -d', 'foot'], state['revision'])
        self.assertEqual(self.master.read_bytes(), before)

        self.master.write_text('[general]\nautostart = "qs -c hydra-shell -d"\n')
        state = umbriel_autostart.current()
        self.assertFalse(state['provisioned'])
        self.assertFalse(state['editable'])
        self.assertIn('string array', state['unsupportedReason'])

    def test_external_include_ownership_is_never_bypassed(self):
        self.write('personal.toml', '[general]\nautostart = ["personal command"]\n')
        self.master.write_text(PROVISIONED_MASTER)
        before = self.master.read_bytes()
        state = umbriel_autostart.current()
        self.assertTrue(state['provisioned'])
        self.assertFalse(state['editable'])
        self.assertIn('personal.toml', state['unsupportedReason'])
        with self.assertRaisesRegex(ValueError, 'Unsupported autostart syntax'):
            umbriel_autostart.apply(
                ['notify-send ready', 'qs -c hydra-shell -d', 'foot'], state['revision'])
        self.assertEqual(self.master.read_bytes(), before)
        self.assertEqual(self.reload_calls(), [])

        self.write('personal.toml', '[general]\nfocus_on_activate = true\n')
        state = umbriel_autostart.current()
        self.assertTrue(state['editable'])

    def test_studio_owned_autostart_is_external_owner(self):
        self.write('hydra/studio.toml', '[general]\nautostart = ["studio command"]\n')
        self.master.write_text(
            PROVISIONED_MASTER + '\n[include.optional]\nfiles = ["hydra/studio.toml"]\n')
        before = self.master.read_bytes()
        state = umbriel_autostart.current()
        self.assertTrue(state['provisioned'])
        self.assertFalse(state['editable'])
        self.assertIn('hydra/studio.toml', state['unsupportedReason'])
        with self.assertRaisesRegex(ValueError, 'Unsupported autostart syntax'):
            umbriel_autostart.apply(
                ['notify-send ready', 'qs -c hydra-shell -d', 'foot'], state['revision'])
        self.assertEqual(self.master.read_bytes(), before)
        self.assertEqual(self.reload_calls(), [])

    def test_unverified_include_owner_is_read_only(self):
        self.master.write_text(PROVISIONED_MASTER)
        self.write('personal.toml', '[general]\nfocus_on_activate = true\nbroken = [\n')
        state = umbriel_autostart.current()
        self.assertFalse(state['editable'])
        self.assertIn('unverified include ownership', state['unsupportedReason'])

    def test_include_change_adding_owner_during_validation_aborts_without_writing(self):
        self.master.write_text(PROVISIONED_MASTER)
        state = umbriel_autostart.current()
        self.assertTrue(state['editable'])
        before = self.master.read_bytes()
        self.mutate_include_during_validation.update({
            'on': True,
            'path': self.directory / 'personal.toml',
            'text': '[general]\nfocus_on_activate = true\nautostart = ["external"]\n',
        })
        with self.assertRaisesRegex(ValueError, 'changed during validation'):
            umbriel_autostart.apply(
                ['notify-send ready', 'qs -c hydra-shell -d', 'foot'], state['revision'])
        self.assertEqual(self.master.read_bytes(), before)
        self.assertEqual(self.reload_calls(), [])

    def test_owner_added_immediately_after_first_snapshot_blocks_default_apply(self):
        import umbriel_studio
        self.master.write_text(PROVISIONED_MASTER)
        ownership = umbriel_studio.studio_ownership

        def scan(*args, **kwargs):
            result = ownership(*args, **kwargs)
            self.write('personal.toml', '[general]\nautostart = ["external"]\n')
            return result

        with patch.object(umbriel_studio, 'studio_ownership', side_effect=scan):
            with self.assertRaisesRegex(ValueError, 'changed during validation'):
                umbriel_autostart.apply(['qs -c hydra-shell -d', 'foot'], reload=False)
        self.assertEqual(self.master.read_text(), PROVISIONED_MASTER)

    def test_include_content_change_invalidates_revision(self):
        self.master.write_text(PROVISIONED_MASTER)
        state = umbriel_autostart.current()
        self.write('personal.toml', '[general]\nfocus_on_activate = false\n')
        before = self.master.read_bytes()
        with self.assertRaisesRegex(ValueError, 'changed since it was read'):
            umbriel_autostart.apply(
                ['notify-send ready', 'qs -c hydra-shell -d', 'foot'], state['revision'])
        self.assertEqual(self.master.read_bytes(), before)
        self.assertEqual(self.reload_calls(), [])

    def test_limits_noop_and_cli_payload_contract(self):
        self.master.write_text(PROVISIONED_MASTER)
        state = umbriel_autostart.current()
        too_many = ['notify-send ready', 'qs -c hydra-shell -d'] + [
            'command-' + str(index) for index in range(umbriel_autostart.MAX_COMMANDS)
        ]
        before = self.master.read_bytes()
        with self.assertRaisesRegex(ValueError, 'Too many autostart commands'):
            umbriel_autostart.apply(too_many, state['revision'], reload=False)
        self.assertEqual(self.master.read_bytes(), before)
        calls_before = len(self.reload_calls())
        unchanged = umbriel_autostart.apply(list(state['commands']), state['revision'])
        self.assertEqual(unchanged['commands'], state['commands'])
        self.assertEqual(len(self.reload_calls()), calls_before)

        with patch.object(sys, 'argv', ['umbriel_autostart.py', 'state']):
            output = io.StringIO()
            with redirect_stdout(output):
                umbriel_autostart.main()
        payload = json.loads(output.getvalue())
        self.assertEqual(payload['commands'], state['commands'])

        updated = ['notify-send ready', 'qs -c hydra-shell -d', 'foot']
        with patch.object(sys, 'argv', [
                'umbriel_autostart.py', 'apply', json.dumps({'commands': updated}),
                payload['revision']]):
            output = io.StringIO()
            with redirect_stdout(output):
                umbriel_autostart.main()
        saved = json.loads(output.getvalue())
        self.assertEqual(saved['commands'], updated)

        bad_cases = [
            ('{"commands": ["notify-send ready", "qs -c hydra-shell -d"], "extra": true}',
             'Unexpected autostart payload fields'),
            ('{}', 'requires commands'),
            ('"bad"', 'must be an object'),
        ]
        for payload_text, message in bad_cases:
            with self.subTest(payload=payload_text), patch.object(sys, 'argv', [
                    'umbriel_autostart.py', 'apply', payload_text, saved['revision']]):
                with self.assertRaisesRegex(ValueError, message):
                    umbriel_autostart.main()

    def test_preflight_native_validation_failure_preserves_master_and_never_reloads(self):
        bad = self.write('bad.toml', '[general]\nnot_a_real_option = true\n')
        self.master.write_text(
            '[general]\n'
            'autostart = ["notify-send ready", "qs -c hydra-shell -d"]\n'
            '[include]\n'
            'files = ["bad.toml"]\n')
        before = self.master.read_bytes()
        state = umbriel_autostart.current()
        with self.assertRaises(ValueError):
            umbriel_autostart.apply(
                ['notify-send ready', 'qs -c hydra-shell -d', 'foot'], state['revision'])
        self.assertEqual(self.master.read_bytes(), before)
        self.assertEqual(self.reload_calls(), [])
        self.assert_no_staging_left()
        self.assertTrue(bad.exists())

    def test_stale_revision_and_change_during_validation_abort_without_writing(self):
        self.master.write_text(PROVISIONED_MASTER)
        state = umbriel_autostart.current()
        external = self.master.read_text() + '# external\n'
        self.master.write_text(external)
        with self.assertRaisesRegex(ValueError, 'changed since it was read'):
            umbriel_autostart.apply(
                ['notify-send ready', 'qs -c hydra-shell -d', 'foot'], state['revision'])
        self.assertEqual(self.master.read_text(), external)
        self.assertEqual(self.reload_calls(), [])

        state = umbriel_autostart.current()
        self.mutate_during_validation['on'] = True
        with self.assertRaisesRegex(ValueError, 'changed during validation'):
            umbriel_autostart.apply(
                ['notify-send ready', 'qs -c hydra-shell -d', 'foot'], state['revision'])
        self.assertIn('# concurrent edit\n', self.master.read_text())
        self.assertEqual(self.reload_calls(), [])
        self.assert_no_staging_left()

    def test_reload_failure_restores_master_and_keeps_external_change_untouched(self):
        self.master.write_text(PROVISIONED_MASTER)
        original = self.master.read_text()
        state = umbriel_autostart.current()
        self.reload_failure['on'] = True
        with self.assertRaisesRegex(ValueError, 'reload refused'):
            umbriel_autostart.apply(
                ['notify-send ready', 'qs -c hydra-shell -d', 'foot'], state['revision'])
        self.assertEqual(self.master.read_text(), original)
        self.assert_no_staging_left()
        self.validate()

        self.reload_failure['on'] = False
        saved = umbriel_autostart.apply(
            ['notify-send ready', 'qs -c hydra-shell -d', 'foot'], state['revision'])
        self.assertEqual(saved['commands'][-1], 'foot')
        self.assertEqual(len(self.reload_calls()), 2)
        state = umbriel_autostart.current()
        self.reload_failure['on'] = True
        self.reload_mutation['on'] = True
        with self.assertRaisesRegex(ValueError, 'leaving it untouched'):
            umbriel_autostart.apply(
                ['notify-send ready', 'qs -c hydra-shell -d', 'bar'], state['revision'])
        text = self.master.read_text()
        self.assertIn('"bar"', text)
        self.assertIn('# external during reload\n', text)
        self.validate()
        self.reload_failure['on'] = False
        self.reload_mutation['on'] = False

    def test_crlf_and_single_line_autostart_stay_in_place(self):
        original = (
            '[general]\r\n'
            'autostart = ["notify-send ready", "qs -c hydra-shell -d"]\r\n'
            '# footer comment\r\n'
            '[colors]\r\n'
            'background = "#101010ff"\r\n')
        self.master.write_bytes(original.encode('utf-8'))
        state = umbriel_autostart.current()
        saved = umbriel_autostart.apply(
            ['notify-send ready', 'qs -c hydra-shell -d', 'foot'], state['revision'])
        self.assertEqual(saved['commands'][-1], 'foot')
        raw = self.master.read_bytes().decode('utf-8')
        self.assertIn(
            '[general]\r\n'
            'autostart = ["notify-send ready", "qs -c hydra-shell -d", "foot"]\r\n'
            '# footer comment\r\n'
            '[colors]\r\n'
            'background = "#101010ff"\r\n',
            raw)
        self.validate()

    def test_symlinked_master_and_lock_are_refused(self):
        real = self.write('real.toml', PROVISIONED_MASTER)
        os.symlink(real, self.master)
        with self.assertRaisesRegex(ValueError, 'symlinked'):
            umbriel_autostart.current()
        with self.assertRaisesRegex(ValueError, 'symlinked'):
            umbriel_autostart.apply(
                ['notify-send ready', 'qs -c hydra-shell -d', 'foot'], None)
        self.assertEqual(real.read_text(), PROVISIONED_MASTER)
        self.master.unlink()
        self.master.write_text(PROVISIONED_MASTER)
        victim = self.write('victim.txt', 'keep me\n')
        lock = self.directory / 'hydra' / '.config.lock'
        lock.parent.mkdir(parents=True, exist_ok=True)
        os.symlink(victim, lock)
        with self.assertRaisesRegex(ValueError, 'symlinked'):
            umbriel_autostart.apply(
                ['notify-send ready', 'qs -c hydra-shell -d', 'foot'], None)
        self.assertEqual(victim.read_text(), 'keep me\n')

    def test_autostart_translations_cover_all_locales(self):
        sections = {}
        for locale in ('en', 'en-GB', 'pt'):
            data = json.loads((ROOT / 'Assets' / 'Translations' / (locale + '.json')).read_text())
            section = data['panels']['umbriel']['autostart']
            self.assertIsInstance(section, dict)
            self.assertTrue(section)
            for key, value in section.items():
                self.assertIsInstance(value, str)
                self.assertNotEqual(value.strip(), '', locale + '.' + key)
            sections[locale] = set(section)
        self.assertEqual(sections['en'], sections['en-GB'])
        self.assertEqual(sections['en'], sections['pt'])
        required = {
            'description', 'security-note', 'protected-title',
            'protected-description', 'protected-badge', 'protected-error',
            'empty', 'pending-hint', 'refresh', 'revert', 'undo', 'apply',
            'confirm-apply-title', 'confirm-apply-body', 'confirm-apply-action',
            'confirm-undo-title', 'confirm-undo-body', 'confirm-undo-action',
            'cancel', 'saved', 'restored', 'loading', 'working', 'unavailable',
            'read-only', 'load-failed', 'apply-failed', 'reload-failed',
            'change-add', 'change-remove', 'change-order', 'change-more',
            'change-none', 'studio-busy-hint',
        }
        self.assertTrue(required.issubset(sections['en']), sorted(required - sections['en']))

    def test_autostart_limit_translations_cover_all_locales(self):
        sections = {}
        for locale in ('en', 'en-GB', 'pt'):
            data = json.loads((ROOT / 'Assets' / 'Translations' / (locale + '.json')).read_text())
            section = data['panels']['umbriel']['autostart-validation']
            self.assertIsInstance(section, dict)
            self.assertTrue(section)
            for key, value in section.items():
                self.assertIsInstance(value, str)
                self.assertNotEqual(value.strip(), '', locale + '.' + key)
            sections[locale] = set(section)
        self.assertEqual(sections['en'], sections['en-GB'])
        self.assertEqual(sections['en'], sections['pt'])
        self.assertEqual(sections['en'], {'too-long', 'too-many'})


if __name__ == '__main__':
    unittest.main()
