import os
from pathlib import Path
import socket
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import umbriel_effects as effects
import umbriel_effects_tryon as tryon


class EffectRestoreTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        # Never let a failure path contact an installed compositor.
        environment = patch.dict(os.environ, {'PATH': str(self.root), 'UMBRIEL_SOCKET': '', 'WAYLAND_DISPLAY': ''})
        environment.start()
        self.addCleanup(environment.stop)
        self.master = self.root / 'config.toml'
        self.master.write_text('')
        self.wrapper = self.root / 'tryon-current.toml'
        self.wrapper.write_text('')
        self.state = {'active': True, 'sessionId': 'current', 'deadline': 0,
                      'originalConfig': str(self.master), 'wrapper': str(self.wrapper)}

    def test_failed_restore_keeps_wrapper_and_recovery_record(self):
        tryon._write_state(self.root, self.state)
        with self.assertRaisesRegex(tryon.TryOnError, 'not installed'):
            tryon.stop(state_root=self.root, session_id='current')
        pending = tryon._read_state(self.root)
        self.assertTrue(pending['active'])
        self.assertIn('not installed', pending['restoreError'])
        self.assertNotIn('restoredAt', pending)
        self.assertTrue(self.wrapper.is_file())

    def test_stale_stop_does_not_restore_another_tryon(self):
        tryon._write_state(self.root, self.state)
        with self.assertRaisesRegex(tryon.TryOnError, 'Another temporary'):
            tryon.stop(state_root=self.root, session_id='previous')
        self.assertEqual(tryon._read_state(self.root), self.state)
        self.assertTrue(self.wrapper.is_file())

    def test_corrupt_journal_does_not_trigger_orphan_cleanup(self):
        tryon._state_file(self.root).write_text('{')
        with self.assertRaises(tryon.TryOnError):
            tryon.status(state_root=self.root)
        self.assertTrue(self.wrapper.is_file())

    def test_reused_socket_is_not_a_restore_target(self):
        path = str(self.root / 'compositor.sock')
        with socket.socket(socket.AF_UNIX) as first, socket.socket(socket.AF_UNIX) as second:
            first.bind(path)
            self.state['socketIdentity'] = tryon._socket_identity(path)
            tryon._write_state(self.root, self.state)
            os.rename(path, self.root / 'old.sock')
            second.bind(path)
            result = tryon.status(state_root=self.root)
        self.assertFalse(result['active'])
        self.assertEqual(result['reason'], 'session-ended')
        self.assertIsNone(result['restoredAt'])
        self.assertFalse(self.wrapper.exists())

    def test_owned_slot_in_include_cannot_be_overridden(self):
        self.master.write_text('[include]\nfiles = ["external.toml"]\n')
        (self.root / 'external.toml').write_text('[effects]\nscreen_cast = "off"\n')
        with self.assertRaisesRegex(tryon.TryOnError, 'controlled by external.toml'):
            tryon.start({'name': 'demo', 'kind': 'screen', 'slot': 'screen_cast'},
                        config_root=self.root, state_root=self.root, system_dir=self.root)

    def test_no_false_success_for_failed_or_unreadable_validation(self):
        for code, payload in [(1, {'valid': True}), (0, None), (0, {}), (0, {'valid': 'false'}),
                              (0, {'valid': True, 'diagnostics': [{'severity': 'error'}]})]:
            with self.subTest(code=code, payload=payload):
                self.assertFalse(effects._validation_passed(code, payload))
        self.assertTrue(effects._validation_passed(0, {'valid': True, 'diagnostics': [{'severity': 'warning'}]}))
