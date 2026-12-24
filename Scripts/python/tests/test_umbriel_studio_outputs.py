import json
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
import umbriel_studio_outputs as outputs


class UmbrielStudioOutputTransactionTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.directory = Path(self.temp.name) / 'umbriel'
        self.directory.mkdir()
        patched = patch.object(umbriel_config, 'config_dir', return_value=self.directory)
        patched.start()
        self.addCleanup(patched.stop)
        self.reload_failure = {'on': False}
        self.reloads = []
        real_run = subprocess.run

        def run(command, *args, **kwargs):
            if command[:3] == ['umbriel', 'msg', 'config-reload']:
                self.reloads.append(command)
                if self.reload_failure['on']:
                    return subprocess.CompletedProcess(command, 1, '', 'reload refused')
                return subprocess.CompletedProcess(command, 0, '', '')
            return real_run(command, *args, **kwargs)

        runner = patch.object(umbriel_config.subprocess, 'run', side_effect=run)
        runner.start()
        self.addCleanup(runner.stop)
        self.master = self.directory / 'config.toml'
        self.owned = self.directory / 'hydra' / 'studio.toml'
        self.journal = outputs.journal_path(self.directory)
        self.real_spawn_watchdog = outputs._spawn_watchdog
        watchdog = patch.object(outputs, '_spawn_watchdog', return_value=424242)
        watchdog.start()
        self.addCleanup(watchdog.stop)

    def save_base(self, draft):
        state = umbriel_studio.current()
        return umbriel_studio.save_state(draft, state['revision'], reload=True)

    def save_with_confirmation(self, draft, revision):
        return umbriel_studio.save_interactive(draft, revision, reload=True)

    def expire_journal(self):
        journal = outputs._read_journal(self.directory)
        journal['deadline'] = outputs._now() - 1
        outputs._write_journal(self.directory, journal)

    def external_save(self, draft):
        umbriel_config.commit('studio', umbriel_studio.generate_toml(draft), reload=False)

    def test_output_save_requires_real_confirmation_and_confirm_keeps_changes(self):
        self.master.write_text('[general]\nshow_cheatsheet = false\n')
        state = umbriel_studio.current()
        draft = {
            'layout': {'mode': 'dwindle'},
            'output': {'DP-1': {'hdr': 'on'}},
        }
        before_reloads = len(self.reloads)
        saved = self.save_with_confirmation(draft, state['revision'])
        self.assertEqual(saved['draft'], draft)
        pending = saved['outputTransaction']
        self.assertIsNotNone(pending)
        self.assertEqual(pending['state'], 'confirming')
        self.assertEqual(pending['changedOutputs'], ['DP-1'])
        self.assertEqual(pending['remainingSeconds'], 15)
        self.assertAlmostEqual(pending['expiresAt'] - outputs._now(), 15.0, delta=1.0)
        self.assertTrue(self.journal.exists())
        self.assertEqual(len(self.reloads), before_reloads + 1)

        confirmed = umbriel_studio.confirm_output()
        self.assertIsNone(confirmed['outputTransaction'])
        self.assertEqual(confirmed['draft'], draft)
        self.assertFalse(self.journal.exists())
        self.assertEqual(len(self.reloads), before_reloads + 1)

        layout_only = umbriel_studio.save_interactive(
            {'layout': {'mode': 'master'}, 'output': {'DP-1': {'hdr': 'on'}}},
            confirmed['revision'], reload=True)
        self.assertIsNone(layout_only['outputTransaction'])
        self.assertFalse(self.journal.exists())

    def test_empty_output_table_interactive_save_has_no_transaction(self):
        self.master.write_text('[general]\nshow_cheatsheet = false\n')
        state = umbriel_studio.current()
        saved = umbriel_studio.save_interactive(
            {'layout': {'mode': 'dwindle'}, 'output': {'DP-1': {}}},
            state['revision'], reload=True)
        self.assertIsNone(saved['outputTransaction'])
        self.assertFalse(self.journal.exists())
        self.assertEqual(saved['draft'], {'layout': {'mode': 'dwindle'}})

    def test_timeout_rolls_back_output_and_preserves_external_changes(self):
        base = {'layout': {'mode': 'dwindle'}, 'output': {'DP-1': {'hdr': 'off'}}}
        saved_base = self.save_base(base)
        applied = {
            'layout': {'mode': 'dwindle', 'gap': 12},
            'output': {'DP-1': {'hdr': 'on'}},
        }
        pending = self.save_with_confirmation(applied, saved_base['revision'])
        self.assertTrue(pending['outputTransaction']['active'])
        external = umbriel_studio.current()['draft']
        external['layout']['gap'] = 20
        external['output']['DP-1']['vrr'] = 'always'
        external['output']['DP.2'] = {'hdr': 'on'}
        self.external_save(external)
        self.expire_journal()
        before_reloads = len(self.reloads)
        recovered = umbriel_studio.current()
        self.assertIsNone(recovered['outputTransaction'])
        self.assertFalse(self.journal.exists())
        draft = recovered['draft']
        self.assertEqual(draft['layout'], {'mode': 'dwindle', 'gap': 20})
        self.assertEqual(draft['output']['DP-1'], {'hdr': 'off', 'vrr': 'always'})
        self.assertEqual(draft['output']['DP.2'], {'hdr': 'on'})
        self.assertEqual(len(self.reloads), before_reloads + 1)
        validate = subprocess.run(
            ['umbriel', 'config', 'validate', '-c', str(self.master)],
            capture_output=True, text=True)
        self.assertEqual(validate.returncode, 0, validate.stderr + validate.stdout)
        self.assertEqual(tomllib.loads(self.owned.read_text()), draft)

    def test_crash_recovery_removes_new_output_and_preserves_external_addition(self):
        saved_base = self.save_base({'layout': {'mode': 'scrolling'}})
        applied = {
            'layout': {'mode': 'scrolling'},
            'output': {'DP-1': {'hdr': 'on'}},
        }
        self.save_with_confirmation(applied, saved_base['revision'])
        self.assertTrue(self.journal.exists())
        external = umbriel_studio.current()['draft']
        external['output']['DP.2'] = {'hdr': 'on'}
        self.external_save(external)
        before_reloads = len(self.reloads)
        with patch.object(outputs, '_pid_alive', return_value=False):
            recovered = umbriel_studio.recover_output()
        self.assertTrue(recovered['recovered'])
        self.assertIsNone(recovered['state']['outputTransaction'])
        self.assertFalse(self.journal.exists())
        self.assertEqual(recovered['state']['draft'], {
            'layout': {'mode': 'scrolling'},
            'output': {'DP.2': {'hdr': 'on'}},
        })
        self.assertEqual(len(self.reloads), before_reloads + 1)

    def test_timeout_removes_new_output_leaf_but_keeps_external_sibling(self):
        self.save_with_confirmation(
            {'output': {'DP-1': {'hdr': 'on'}}}, umbriel_studio.current()['revision'])
        self.external_save({'output': {'DP-1': {'hdr': 'on', 'vrr': 'always'}}})
        self.expire_journal()
        recovered = umbriel_studio.current()
        self.assertIsNone(recovered['outputTransaction'])
        self.assertEqual(recovered['draft'], {'output': {'DP-1': {'vrr': 'always'}}})

    def test_rollback_remerges_external_write_between_snapshot_and_commit(self):
        base = self.save_base({'output': {'DP-1': {'hdr': 'off'}}})
        self.save_with_confirmation(
            {'output': {'DP-1': {'hdr': 'on'}}}, base['revision'])
        commit = umbriel_config.commit
        external = {'layout': {'gap': 17}, 'output': {'DP-1': {'hdr': 'on', 'vrr': 'always'}}}

        def race(kind, content, **kwargs):
            if not raced[0]:
                raced[0] = True
                commit('studio', umbriel_studio.generate_toml(external), reload=False)
            return commit(kind, content, **kwargs)

        raced = [False]
        with patch.object(umbriel_config, 'commit', side_effect=race):
            recovered = umbriel_studio.rollback_output()
        self.assertIsNone(recovered['outputTransaction'])
        self.assertEqual(recovered['draft'], {
            'layout': {'gap': 17}, 'output': {'DP-1': {'hdr': 'off', 'vrr': 'always'}}})

    def test_crash_recovery_keeps_external_edit_to_same_output_leaf(self):
        saved_base = self.save_base({'output': {'DP-1': {'hdr': 'off'}}})
        self.save_with_confirmation(
            {'output': {'DP-1': {'hdr': 'on'}}}, saved_base['revision'])
        self.external_save({'output': {'DP-1': {'hdr': 'auto'}}})
        with patch.object(outputs, '_pid_alive', return_value=False):
            recovered = umbriel_studio.recover_output()
        self.assertTrue(recovered['recovered'])
        self.assertEqual(recovered['state']['draft'], {'output': {'DP-1': {'hdr': 'auto'}}})

    def test_removed_output_rollback_restores_previous_output_and_keeps_external_output(self):
        saved_base = self.save_base({'output': {'DP-1': {'hdr': 'off'}}})
        pending = self.save_with_confirmation(
            {'layout': {'mode': 'scrolling'}}, saved_base['revision'])
        self.assertEqual(pending['outputTransaction']['changedOutputs'], ['DP-1'])
        external = umbriel_studio.current()['draft']
        external['output'] = {'DP.2': {'tearing': True}}
        self.external_save(external)
        self.expire_journal()
        recovered = umbriel_studio.current()
        self.assertIsNone(recovered['outputTransaction'])
        self.assertEqual(recovered['draft'], {
            'layout': {'mode': 'scrolling'},
            'output': {
                'DP-1': {'hdr': 'off'},
                'DP.2': {'tearing': True},
            },
        })

    def test_expired_confirmation_rolls_back_instead_of_keeping(self):
        saved_base = self.save_base({'output': {'DP-1': {'hdr': 'off'}}})
        self.save_with_confirmation(
            {'output': {'DP-1': {'hdr': 'on'}}}, saved_base['revision'])
        self.expire_journal()
        before_reloads = len(self.reloads)
        confirmed = umbriel_studio.confirm_output()
        self.assertIsNone(confirmed['outputTransaction'])
        self.assertEqual(confirmed['draft'], {'output': {'DP-1': {'hdr': 'off'}}})
        self.assertFalse(self.journal.exists())
        self.assertEqual(len(self.reloads), before_reloads + 1)

    def test_rollback_failure_keeps_journal_and_retry_restores(self):
        saved_base = self.save_base({'output': {'DP-1': {'hdr': 'off'}}})
        self.save_with_confirmation(
            {'output': {'DP-1': {'hdr': 'on'}}}, saved_base['revision'])
        self.reload_failure['on'] = True
        failed = umbriel_studio.rollback_output()
        self.assertEqual(failed['outputTransaction']['state'], 'rollback_failed')
        self.assertIn('reload refused', failed['outputTransaction']['error'])
        self.assertTrue(self.journal.exists())
        self.assertEqual(tomllib.loads(self.owned.read_text()),
                         {'output': {'DP-1': {'hdr': 'on'}}})
        self.reload_failure['on'] = False
        retried = umbriel_studio.rollback_output()
        self.assertIsNone(retried['outputTransaction'])
        self.assertEqual(retried['draft'], {'output': {'DP-1': {'hdr': 'off'}}})
        self.assertFalse(self.journal.exists())

    def test_pending_transaction_blocks_other_studio_saves(self):
        saved = self.save_with_confirmation(
            {'output': {'DP-1': {'hdr': 'on'}}}, umbriel_studio.current()['revision'])
        before_owned = self.owned.read_bytes()
        for interactive in (False, True):
            with self.subTest(interactive=interactive), \
                    self.assertRaisesRegex(ValueError, 'pendentes antes de salvar'):
                draft = {'layout': {'gap': 4}}
                if interactive:
                    umbriel_studio.save_interactive(draft, saved['revision'])
                else:
                    umbriel_studio.save_state(draft, saved['revision'])
        self.assertEqual(self.owned.read_bytes(), before_owned)
        self.assertTrue(self.journal.exists())
        self.assertEqual(outputs._output_map(umbriel_studio.current()['draft']),
                         {'DP-1': {'hdr': 'on'}})

    def test_failed_output_commit_leaves_no_journal(self):
        self.master.write_text('[general]\nshow_cheatsheet = false\n')
        state = umbriel_studio.current()
        before_master = self.master.read_bytes()
        self.reload_failure['on'] = True
        with self.assertRaisesRegex(ValueError, 'reload refused'):
            umbriel_studio.save_interactive(
                {'output': {'DP-1': {'hdr': 'on'}}}, state['revision'])
        self.assertFalse(self.journal.exists())
        self.assertEqual(self.master.read_bytes(), before_master)
        self.assertFalse(self.owned.exists())

    def test_output_rollback_translations_are_complete_in_en_en_gb_and_pt(self):
        expected = {
            'title', 'countdown', 'outputs', 'keep-action', 'rollback-action',
            'failed-title', 'failed-body', 'failed-unknown', 'retry-action',
        }
        for language in ('en', 'en-GB', 'pt'):
            data = json.loads((ROOT / 'Assets' / 'Translations' / (language + '.json')).read_text())
            section = data.get('panels', {}).get('umbriel', {}).get('output-rollback')
            with self.subTest(language=language):
                self.assertIsInstance(section, dict)
                self.assertEqual(set(section), expected)
                for key, value in section.items():
                    self.assertIsInstance(value, str, key)
                    self.assertTrue(value.strip(), key)

    def test_spawn_watchdog_starts_detached_helper_process(self):
        process = type('Process', (), {'pid': 321})()
        with patch.object(outputs, '_spawn_watchdog', new=self.real_spawn_watchdog), \
                patch.object(outputs.subprocess, 'Popen', return_value=process) as popen:
            self.assertEqual(outputs._spawn_watchdog(self.directory, 'session-1'), 321)
        command = popen.call_args.args[0]
        kwargs = popen.call_args.kwargs
        self.assertEqual(command[0], sys.executable or 'python3')
        self.assertEqual(command[1], str(Path(outputs.__file__).resolve()))
        self.assertEqual(command[2:], ['watch', str(self.directory), 'session-1'])
        self.assertTrue(kwargs['start_new_session'])
        self.assertTrue(kwargs['close_fds'])
        self.assertIs(kwargs['stdin'], subprocess.DEVNULL)
        self.assertIs(kwargs['stdout'], subprocess.DEVNULL)
        self.assertIs(kwargs['stderr'], subprocess.DEVNULL)

    def test_output_save_records_session_and_marks_watchdog_pid(self):
        with patch.object(outputs, '_spawn_watchdog', return_value=12345) as spawn:
            saved = self.save_with_confirmation(
                {'output': {'DP-1': {'hdr': 'on'}}},
                umbriel_studio.current()['revision'])
        journal = outputs._read_journal(self.directory)
        self.assertTrue(journal['sessionId'])
        self.assertEqual(journal['watchdogPid'], 12345)
        spawn.assert_called_once_with(self.directory, journal['sessionId'])
        self.assertEqual(saved['outputTransaction']['state'], 'confirming')
        umbriel_studio.confirm_output()
        self.assertFalse(self.journal.exists())

    def test_watchdog_spawn_failure_never_applies_output(self):
        base = self.save_base({'output': {'DP-1': {'hdr': 'off'}}})
        before_reloads = len(self.reloads)
        with patch.object(outputs, '_spawn_watchdog', side_effect=OSError('boom')):
            with self.assertRaisesRegex(ValueError, 'vigilante de reversão'):
                self.save_with_confirmation(
                    {'output': {'DP-1': {'hdr': 'on'}}}, base['revision'])
        self.assertFalse(self.journal.exists())
        state = umbriel_studio.current()
        self.assertIsNone(state['outputTransaction'])
        self.assertEqual(state['draft'], {'output': {'DP-1': {'hdr': 'off'}}})
        self.assertEqual(len(self.reloads), before_reloads)

    def test_confirmation_journal_write_error_restores_output(self):
        base = self.save_base({'output': {'DP-1': {'hdr': 'off'}}})
        write = outputs._write_journal

        def fail_confirmation(directory, journal):
            if journal['status'] == 'confirming':
                raise OSError('journal unavailable')
            write(directory, journal)

        with patch.object(outputs, '_write_journal', side_effect=fail_confirmation):
            with self.assertRaisesRegex(OSError, 'journal unavailable'):
                self.save_with_confirmation(
                    {'output': {'DP-1': {'hdr': 'on'}}}, base['revision'])
        self.assertFalse(self.journal.exists())
        self.assertEqual(tomllib.loads(self.owned.read_text()), base['draft'])

    def test_interrupted_apply_has_armed_watchdog_and_recovers_before_deadline(self):
        base = self.save_base({'output': {'DP-1': {'hdr': 'off'}}})
        commit = umbriel_config.commit
        sessions = []

        def arm(directory, session):
            sessions.append(session)
            return 12345

        def interrupt(*args, **kwargs):
            commit(*args, **kwargs)
            raise SystemExit

        with patch.object(outputs, '_spawn_watchdog', side_effect=arm), \
                patch.object(umbriel_config, 'commit', side_effect=interrupt), \
                self.assertRaises(SystemExit):
            self.save_with_confirmation(
                {'output': {'DP-1': {'hdr': 'on'}}}, base['revision'])
        self.assertEqual(tomllib.loads(self.owned.read_text())['output']['DP-1']['hdr'], 'on')
        with patch.object(outputs.time, 'sleep', side_effect=AssertionError('waiting for timeout')):
            outputs._watch(umbriel_studio, self.directory, sessions[0])
        self.assertFalse(self.journal.exists())
        self.assertEqual(tomllib.loads(self.owned.read_text()), base['draft'])

    def test_watchdog_rolls_back_at_deadline_without_ui(self):
        base = self.save_base({'output': {'DP-1': {'hdr': 'off'}}})
        pending = self.save_with_confirmation(
            {'output': {'DP-1': {'hdr': 'on'}}}, base['revision'])
        self.assertEqual(pending['outputTransaction']['state'], 'confirming')
        session = outputs._read_journal(self.directory)['sessionId']
        self.expire_journal()
        before_reloads = len(self.reloads)
        self.assertEqual(outputs._watch(umbriel_studio, self.directory, session), 0)
        self.assertFalse(self.journal.exists())
        self.assertEqual(tomllib.loads(self.owned.read_text()),
                         {'output': {'DP-1': {'hdr': 'off'}}})
        self.assertEqual(len(self.reloads), before_reloads + 1)

    def test_watchdog_rolls_back_when_owner_process_disappears(self):
        base = self.save_base({'output': {'DP-1': {'hdr': 'off'}}})
        self.save_with_confirmation(
            {'output': {'DP-1': {'hdr': 'on'}}}, base['revision'])
        session = outputs._read_journal(self.directory)['sessionId']
        with patch.object(outputs, '_pid_alive', return_value=False):
            self.assertEqual(outputs._watch(umbriel_studio, self.directory, session), 0)
        self.assertFalse(self.journal.exists())
        self.assertEqual(tomllib.loads(self.owned.read_text()),
                         {'output': {'DP-1': {'hdr': 'off'}}})

    def test_watchdog_ignores_other_sessions(self):
        base = self.save_base({'output': {'DP-1': {'hdr': 'off'}}})
        self.save_with_confirmation(
            {'output': {'DP-1': {'hdr': 'on'}}}, base['revision'])
        self.assertEqual(outputs._watch(umbriel_studio, self.directory, 'other-session'), 0)
        journal = outputs._read_journal(self.directory)
        self.assertIsNotNone(journal)
        self.assertEqual(journal['status'], 'confirming')
        self.assertEqual(tomllib.loads(self.owned.read_text()),
                         {'output': {'DP-1': {'hdr': 'on'}}})

    def test_confirm_state_error_keeps_journal_for_timeout_rollback(self):
        base = self.save_base({'output': {'DP-1': {'hdr': 'off'}}})
        self.save_with_confirmation(
            {'output': {'DP-1': {'hdr': 'on'}}}, base['revision'])
        with patch.object(outputs, '_state_with_journal',
                          side_effect=ValueError('state unavailable')):
            with self.assertRaisesRegex(ValueError, 'state unavailable'):
                umbriel_studio.confirm_output()
        journal = outputs._read_journal(self.directory)
        self.assertIsNotNone(journal)
        self.assertEqual(journal['status'], 'confirming')
        self.assertEqual(tomllib.loads(self.owned.read_text()),
                         {'output': {'DP-1': {'hdr': 'on'}}})
        self.expire_journal()
        recovered = umbriel_studio.current()
        self.assertIsNone(recovered['outputTransaction'])
        self.assertFalse(self.journal.exists())
        self.assertEqual(recovered['draft'], {'output': {'DP-1': {'hdr': 'off'}}})

    def test_three_way_merge_distinguishes_bool_int_and_preserves_current_conflict(self):
        absent = outputs._ABSENT
        self.assertEqual(
            outputs._merge_three_way({'flag': True}, {'flag': 1}, {'flag': 1}),
            {'flag': True})
        self.assertEqual(
            outputs._merge_three_way(absent, {'value': 'applied'}, {'value': 'external'}),
            {'value': 'external'})
        self.assertEqual(
            outputs._merge_three_way({'keep': 1, 'drop': 2},
                                     {'keep': 1},
                                     {'keep': 1, 'external': 3}),
            {'keep': 1, 'drop': 2, 'external': 3})


if __name__ == '__main__':
    unittest.main()
