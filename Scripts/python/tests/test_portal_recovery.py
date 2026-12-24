import json
import os
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import portal_picker_config as config


class PortalRecoveryTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.environment = patch.dict(os.environ, {
            'XDG_CONFIG_HOME': self.temporary.name + '/config',
            'XDG_STATE_HOME': self.temporary.name + '/state',
        })
        self.environment.start()
        self.addCleanup(self.environment.stop)
        self.path, self.record = config.paths()
        self.fallback = patch.object(config, 'official_picker', return_value='/official/picker')
        self.fallback.start()
        self.addCleanup(self.fallback.stop)

    def write(self, content):
        self.path.parent.mkdir(parents=True, exist_ok=True)
        self.path.write_text(content, encoding='utf-8', newline='')

    def enable(self):
        return config.set_enabled(True, config.snapshot()[0]['revision'])

    def disable(self):
        return config.set_enabled(False, config.snapshot()[0]['revision'])

    def test_missing_file_is_removed_again_after_disable(self):
        self.assertFalse(self.path.exists())
        enabled = self.enable()
        self.assertTrue(enabled['enabled'])
        self.assertTrue(self.path.exists())
        self.assertTrue(self.record.exists())
        disabled = self.disable()
        self.assertFalse(disabled['enabled'])
        self.assertFalse(self.path.exists())
        self.assertFalse(self.record.exists())
        self.assertFalse(self.path.parent.exists())

    def test_exact_bytes_restored_for_layout_edge_cases(self):
        originals = [
            '',
            '# top comment\n[screenshot]\ncmd = "shot"\n',
            '[screenshot]\ncmd = "shot"',
            '[screenshot]\r\ncmd = "shot"\r\n',
            '[screencast]\nmax_fps = 30 # keep\n',
            '[screencast]\r\nmax_fps = 30 # keep\r\n',
            '[screencast]',
            '[screencast] # note',
            '[screencast] # note\nmax_fps = 30',
            'screencast.chooser_cmd = "old" # dotted\n[screenshot]\ncmd = "shot"',
            '[screencast]\nchooser_cmd = "old" # mine\n[screenshot]\ncmd = "shot"\n',
            '[screencast]\r\nchooser_cmd = "old" # mine\r\n[screenshot]\r\ncmd = "shot"\r\n',
        ]
        for original in originals:
            with self.subTest(original=original):
                if self.path.exists():
                    self.path.unlink()
                if self.record.exists():
                    self.record.unlink()
                self.write(original)
                before = self.path.read_bytes()
                enabled = self.enable()
                self.assertTrue(enabled['enabled'])
                self.assertIn('chooser_cmd', self.path.read_text(encoding='utf-8'))
                self.disable()
                self.assertEqual(self.path.read_bytes(), before)
                self.assertFalse(self.record.exists())

    def test_crlf_configuration_stays_crlf_while_enabled(self):
        self.write('[screenshot]\r\ncmd = "shot"\r\n')
        self.enable()
        data = self.path.read_bytes()
        self.assertNotIn(b'\n', data.replace(b'\r\n', b''))
        self.assertIn(b'chooser_cmd', data)
        self.disable()
        self.assertEqual(self.path.read_bytes(), b'[screenshot]\r\ncmd = "shot"\r\n')

    def test_comments_and_inline_comment_survive_enable(self):
        original = '# personal\n[screencast]\nmax_fps = 30 # fps\nchooser_cmd = "old" # keep\n# tail\n'
        self.write(original)
        self.enable()
        enabled = self.path.read_text(encoding='utf-8')
        for expected in ('# personal', 'max_fps = 30 # fps', '# keep', '# tail'):
            self.assertIn(expected, enabled)
        self.disable()
        self.assertEqual(self.path.read_text(encoding='utf-8'), original)

    def test_external_changes_to_other_keys_are_preserved(self):
        self.write('[screencast]\nmax_fps = 25\n[screenshot]\ncmd = "shot"\n')
        enabled = self.enable()
        updated = self.path.read_text(encoding='utf-8').replace('max_fps = 25', 'max_fps = 60')
        updated += '[extra]\nvalue = 1\n'
        self.write(updated)
        with self.assertRaises(ValueError):
            config.set_enabled(False, enabled['revision'])
        state = config.snapshot()[0]
        self.assertFalse(state['externallyChanged'])
        config.set_enabled(False, state['revision'])
        final = self.path.read_text(encoding='utf-8')
        self.assertIn('max_fps = 60', final)
        self.assertIn('[extra]\nvalue = 1\n', final)
        self.assertNotIn('chooser_cmd', final)

    def test_external_change_inside_created_section_is_preserved(self):
        self.write('[screenshot]\ncmd = "shot"\n')
        self.enable()
        text = self.path.read_text(encoding='utf-8')
        installed_line = 'chooser_cmd = ' + json.dumps(config.command(), ensure_ascii=False) + '\n'
        self.assertIn(installed_line, text)
        self.write(text.replace(installed_line, installed_line + 'max_fps = 60\n'))
        state = config.snapshot()[0]
        config.set_enabled(False, state['revision'])
        final = self.path.read_text(encoding='utf-8')
        self.assertIn('[screencast]', final)
        self.assertIn('max_fps = 60', final)
        self.assertNotIn('chooser_cmd', final)
        self.assertIn('[screenshot]\ncmd = "shot"\n', final)

    def test_external_chooser_conflict_is_never_overwritten(self):
        self.write('[screencast]\nchooser_cmd = "custom"\n')
        self.enable()
        self.write('[screencast]\nchooser_cmd = "external-picker"\n')
        external = self.path.read_bytes()
        state = config.snapshot()[0]
        self.assertTrue(state['externallyChanged'])
        with self.assertRaises(ValueError):
            config.set_enabled(False, state['revision'])
        with self.assertRaises(ValueError):
            config.set_enabled(True, state['revision'])
        self.assertEqual(self.path.read_bytes(), external)

    def test_same_value_comment_edit_is_treated_as_conflict(self):
        self.write('[screencast]\nchooser_cmd = "old" # original\n')
        self.enable()
        text = self.path.read_text(encoding='utf-8')
        self.write(text.replace('# original', '# edited externally'))
        external = self.path.read_bytes()
        state = config.snapshot()[0]
        self.assertTrue(state['externallyChanged'])
        with self.assertRaises(ValueError):
            config.set_enabled(False, state['revision'])
        self.assertEqual(self.path.read_bytes(), external)

    def test_legacy_record_without_placement_restores_statement(self):
        original = '[screencast]\nmax_fps = 25\nchooser_cmd = "legacy-picker" # keep\n'
        statement = 'chooser_cmd = "legacy-picker" # keep\n'
        self.write(original)
        self.record.parent.mkdir(parents=True, exist_ok=True)
        self.write(config.replace(original, config.command()))
        self.record.write_text(json.dumps({
            'installed': config.command(),
            'previous': 'legacy-picker',
            'statement': statement,
        }), encoding='utf-8')
        state = config.snapshot()[0]
        self.assertTrue(state['enabled'])
        config.set_enabled(False, state['revision'])
        self.assertEqual(self.path.read_text(encoding='utf-8'), original)
        self.assertFalse(self.record.exists())

    def test_legacy_record_without_statement_restores_value(self):
        self.record.parent.mkdir(parents=True, exist_ok=True)
        self.write('[screencast]\nchooser_cmd = ' + json.dumps(config.command()) + ' # keep\r\n')
        self.record.write_text(json.dumps({
            'installed': config.command(),
            'previous': 'legacy-picker',
        }), encoding='utf-8')
        state = config.snapshot()[0]
        self.assertTrue(state['enabled'])
        config.set_enabled(False, state['revision'])
        self.assertEqual(self.path.read_bytes(),
                         b'[screencast]\nchooser_cmd = "legacy-picker" # keep\r\n')

    def test_legacy_enabled_without_record_refuses_to_guess_previous(self):
        self.write('[screencast]\nchooser_cmd = ' + json.dumps(config.command()) + '\n')
        before = self.path.read_bytes()
        state = config.snapshot()[0]
        self.assertTrue(state['enabled'])
        with self.assertRaises(ValueError):
            config.set_enabled(False, state['revision'])
        self.assertEqual(self.path.read_bytes(), before)

    def test_interrupted_disable_state_is_cleaned_without_touching_config(self):
        original = '[screencast]\nchooser_cmd = "custom"\n'
        self.write(original)
        self.record.parent.mkdir(parents=True, exist_ok=True)
        self.record.write_text(json.dumps({
            'installed': config.command(),
            'previous': 'custom',
            'statement': 'chooser_cmd = "custom"\n',
            'placement': 'statement',
        }), encoding='utf-8')
        state = config.snapshot()[0]
        self.assertFalse(state['enabled'])
        self.assertFalse(state['externallyChanged'])
        config.set_enabled(False, state['revision'])
        self.assertEqual(self.path.read_text(encoding='utf-8'), original)
        self.assertFalse(self.record.exists())

    def test_symlinked_files_are_refused_without_following(self):
        target = Path(self.temporary.name) / 'target'
        target.write_text('[screencast]\nmax_fps = 1\n', encoding='utf-8')
        self.path.parent.mkdir(parents=True, exist_ok=True)
        self.path.symlink_to(target)
        state = config.snapshot()[0]
        self.assertTrue(state['externallyChanged'])
        with self.assertRaises(ValueError):
            config.set_enabled(True, state['revision'])
        self.assertTrue(self.path.is_symlink())
        self.assertEqual(target.read_text(encoding='utf-8'), '[screencast]\nmax_fps = 1\n')
        self.path.unlink()

        self.record.parent.mkdir(parents=True, exist_ok=True)
        record_target = Path(self.temporary.name) / 'record-target'
        record_target.write_text('{"installed": "x", "previous": null}', encoding='utf-8')
        self.record.symlink_to(record_target)
        self.write('[screencast]\n')
        state = config.snapshot()[0]
        self.assertTrue(state['externallyChanged'])
        with self.assertRaises(ValueError):
            config.set_enabled(True, state['revision'])
        self.assertEqual(record_target.read_text(encoding='utf-8'), '{"installed": "x", "previous": null}')
        self.record.unlink()

        self.write('[screencast]\n')
        lock_target = Path(self.temporary.name) / 'lock-target'
        lock_target.write_text('keep\n', encoding='utf-8')
        self.record.with_suffix('.lock').symlink_to(lock_target)
        state = config.snapshot()[0]
        with self.assertRaises(ValueError):
            config.set_enabled(True, state['revision'])
        self.assertEqual(lock_target.read_text(encoding='utf-8'), 'keep\n')

    def test_failed_enable_write_rolls_back_record(self):
        original = '[screencast]\nmax_fps = 25\n'
        self.write(original)
        real_atomic = config.atomic

        def fail_config(target, content):
            if Path(target) == self.path:
                raise OSError('simulated write failure')
            return real_atomic(target, content)

        with patch.object(config, 'atomic', side_effect=fail_config):
            with self.assertRaises(OSError):
                config.set_enabled(True, config.snapshot()[0]['revision'])
        self.assertFalse(self.record.exists())
        self.assertEqual(self.path.read_text(encoding='utf-8'), original)

    def test_failed_disable_write_keeps_enabled_state_consistent(self):
        original = '[screencast]\nmax_fps = 25\n'
        self.write(original)
        enabled = self.enable()
        enabled_text = self.path.read_text(encoding='utf-8')
        record_text = self.record.read_text(encoding='utf-8')
        real_atomic = config.atomic

        def fail_config(target, content):
            if Path(target) == self.path:
                raise OSError('simulated write failure')
            return real_atomic(target, content)

        with patch.object(config, 'atomic', side_effect=fail_config):
            with self.assertRaises(OSError):
                config.set_enabled(False, enabled['revision'])
        self.assertEqual(self.path.read_text(encoding='utf-8'), enabled_text)
        self.assertEqual(self.record.read_text(encoding='utf-8'), record_text)
        state = config.snapshot()[0]
        self.assertTrue(state['enabled'])
        self.assertFalse(state['externallyChanged'])


if __name__ == '__main__':
    unittest.main()
