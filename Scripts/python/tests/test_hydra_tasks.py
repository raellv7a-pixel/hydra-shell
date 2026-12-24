import contextlib
import io
import json
import os
from pathlib import Path
import stat
import sys
import tempfile
import unittest
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import hydra_tasks as tasks


def invoke(argv, vault, stdin=None):
    out = io.StringIO()
    err = io.StringIO()
    stack = [contextlib.redirect_stdout(out), contextlib.redirect_stderr(err)]
    patches = []
    if stdin is not None:
        patches.append(mock.patch.object(sys, 'stdin', io.StringIO(stdin)))
    for patch in patches:
        patch.start()
    try:
        with contextlib.ExitStack() as inner:
            for redirect in stack:
                inner.enter_context(redirect)
            code = tasks.run(argv, vault)
    finally:
        for patch in reversed(patches):
            patch.stop()
    text = out.getvalue().strip()
    try:
        data = json.loads(text) if text else None
    except json.JSONDecodeError:
        data = text
    return code, data, err.getvalue()


class HydraTasksTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.vault = Path(tmp.name) / 'vault'

    def test_task_lifecycle_is_durable_and_private(self):
        code, data, _ = invoke(['tasks', '--json'], self.vault)
        self.assertEqual(code, 0)
        self.assertEqual(data, [])

        code, created, _ = invoke([
            'task', 'create', 'Criar módulo de tarefas',
            '--objective', 'Persistir continuidade',
            '--evidence', 'teste inicial',
            '--constraint', 'somente stdlib',
            '--next', 'rodar testes',
        ], self.vault)
        self.assertEqual(code, 0)
        self.assertEqual(created['id'], 'T-0001')
        self.assertEqual(created['state'], 'open')
        self.assertEqual(created['objective'], 'Persistir continuidade')
        self.assertEqual(created['evidence'], ['teste inicial'])
        self.assertEqual(created['constraints'], ['somente stdlib'])
        self.assertEqual(created['next_steps'], ['rodar testes'])

        code, listed, _ = invoke(['tasks', '--json'], self.vault)
        self.assertEqual(code, 0)
        self.assertEqual(listed, [{'id': 'T-0001', 'title': 'Criar módulo de tarefas', 'state': 'open'}])

        code, updated, _ = invoke([
            'task', 'update', 'T-0001',
            '--evidence', 'segunda evidência',
            '--change', 'hydra_tasks.py',
            '--result', 'parcial',
            'next=validar integração',
        ], self.vault)
        self.assertEqual(code, 0)
        self.assertEqual(updated['evidence'], ['teste inicial', 'segunda evidência'])
        self.assertEqual(updated['changes'], ['hydra_tasks.py'])
        self.assertEqual(updated['results'], ['parcial'])
        self.assertEqual(updated['next_steps'], ['rodar testes', 'validar integração'])

        code, interrupted, _ = invoke(['task', 'interromper', 'T-0001', '--reason', 'aguardando VM'], self.vault)
        self.assertEqual(code, 0)
        self.assertEqual(interrupted['state'], 'interrupted')
        self.assertEqual(interrupted['interruption_reason'], 'aguardando VM')

        code, resumed, _ = invoke(['resume', 'T-0001', 'continuar daqui'], self.vault)
        self.assertEqual(code, 0)
        self.assertEqual(resumed['state'], 'in_progress')
        self.assertTrue(resumed['resumed'])
        self.assertEqual(resumed['resume_count'], 1)
        self.assertEqual(resumed['resume_text'], 'continuar daqui')
        self.assertEqual(resumed['handoff']['objective'], 'Persistir continuidade')
        self.assertEqual(resumed['handoff']['resume_text'], 'continuar daqui')
        self.assertEqual(resumed['handoff']['next_steps'], ['rodar testes', 'validar integração'])

        code, finished, _ = invoke(['task', 'finish', 'T-0001', '--result', 'concluído'], self.vault)
        self.assertEqual(code, 0)
        self.assertEqual(finished['state'], 'done')
        self.assertIn('concluído', finished['results'])

        code, listed, _ = invoke(['tasks', '--json'], self.vault)
        self.assertEqual(listed[0]['state'], 'done')

        # Durability: a fresh invocation reads the same vault.
        code, again, _ = invoke(['tasks', '--json'], self.vault)
        self.assertEqual(code, 0)
        self.assertEqual(again, listed)

        self.assertEqual(stat.S_IMODE(self.vault.stat().st_mode), 0o700)
        for name in ('tasks.json', 'events.jsonl'):
            path = self.vault / name
            self.assertEqual(stat.S_IMODE(path.stat().st_mode), 0o600, name)

    def test_english_and_portuguese_synonyms(self):
        code, created, _ = invoke(['tarefa', 'criar', 'Tarefa em português'], self.vault)
        self.assertEqual(code, 0)
        self.assertEqual(created['state'], 'open')
        code, task, _ = invoke(['tarefa', 'atualizar', created['id'], 'objetivo=Validar'], self.vault)
        self.assertEqual(code, 0)
        self.assertEqual(task['objective'], 'Validar')
        code, task, _ = invoke(['tarefa', 'concluir', created['id'], 'resultado=feito'], self.vault)
        self.assertEqual(code, 0)
        self.assertEqual(task['state'], 'done')
        self.assertIn('feito', task['results'])

    def test_fact_versioning_acceptance_and_invalidation(self):
        code, first, _ = invoke(['remember', '--key', 'shell', 'Hydra usa QML'], self.vault)
        self.assertEqual(code, 0)
        self.assertEqual(first['id'], 'F-0001')
        self.assertEqual(first['status'], 'pending')
        self.assertEqual(first['version'], 1)

        code, accepted, _ = invoke(['accept', first['id']], self.vault)
        self.assertEqual(code, 0)
        self.assertEqual(accepted['status'], 'accepted')
        self.assertEqual(accepted['invalidated'], [])

        code, second, _ = invoke(['remember', '--key', 'shell', 'Hydra usa QML e Python'], self.vault)
        self.assertEqual(code, 0)
        self.assertEqual(second['version'], 2)
        self.assertEqual(second['supersedes'], first['id'])
        self.assertEqual(second['status'], 'pending')

        # Previous accepted version stays active until the new one is accepted.
        code, facts, _ = invoke(['list', '--json'], self.vault)
        self.assertEqual([fact['status'] for fact in facts], ['accepted', 'pending'])

        code, accepted2, _ = invoke(['accept', second['id']], self.vault)
        self.assertEqual(code, 0)
        self.assertEqual(accepted2['status'], 'accepted')
        self.assertEqual(accepted2['invalidated'], [first['id']])

        code, facts, _ = invoke(['list', '--json'], self.vault)
        by_id = {fact['id']: fact for fact in facts}
        self.assertEqual(by_id[first['id']]['status'], 'invalidated')
        self.assertEqual(by_id[first['id']]['invalidated_by'], second['id'])
        self.assertEqual(by_id[second['id']]['status'], 'accepted')

        code, active, _ = invoke(['list', '--accepted'], self.vault)
        self.assertEqual([fact['id'] for fact in active], [second['id']])

        code, invalid, _ = invoke(['invalidate', second['id']], self.vault)
        self.assertEqual(code, 0)
        self.assertEqual(invalid['status'], 'invalidated')

        code, pending, _ = invoke(['list', '--pending'], self.vault)
        self.assertEqual(pending, [])

    def test_journal_and_tamper_evidence(self):
        code, entry, _ = invoke(['journal', 'add', 'primeiro registro'], self.vault)
        self.assertEqual(code, 0)
        self.assertEqual(entry['id'], 'J-0001')
        self.assertEqual(entry['seq'], 1)
        self.assertEqual(len(entry['hash']), 64)

        code, entries, _ = invoke(['journal', 'list'], self.vault)
        self.assertEqual(code, 0)
        self.assertEqual(len(entries), 1)
        self.assertEqual(entries[0]['text'], 'primeiro registro')

        code, report, _ = invoke(['verify'], self.vault)
        self.assertEqual(code, 0)
        self.assertTrue(report['ok'])
        self.assertEqual(report['journal'], 1)
        self.assertEqual(report['events'], 1)

        report = tasks.verify_events(self.vault)
        self.assertTrue(report['ok'])

        events_path = self.vault / 'events.jsonl'
        lines = events_path.read_text(encoding='utf-8').splitlines()
        tampered = json.loads(lines[0])
        tampered['data']['text'] = 'alterado'
        lines[0] = json.dumps(tampered)
        events_path.write_text('\n'.join(lines) + '\n', encoding='utf-8')
        code, report, _ = invoke(['journal', '--verify'], self.vault)
        self.assertNotEqual(code, 0)
        self.assertFalse(report['ok'])
        self.assertTrue(any('hash' in error for error in report['errors']))

    def test_journal_chain_detects_tampering(self):
        invoke(['journal', 'add', 'um'], self.vault)
        invoke(['journal', 'add', 'dois'], self.vault)
        path = self.vault / 'journal.json'
        data = json.loads(path.read_text(encoding='utf-8'))
        data['entries'][0]['text'] = 'mexido'
        path.write_text(json.dumps(data), encoding='utf-8')
        code, report, _ = invoke(['journal', '--verify'], self.vault)
        self.assertNotEqual(code, 0)
        self.assertFalse(report['ok'])
        self.assertTrue(any('journal' in error for error in report['errors']))

    def test_ask_is_read_only_and_selects_local_context(self):
        invoke(['remember', '--key', 'needle', 'agulha local no paiol'], self.vault)
        code, fact, _ = invoke(['accept', 'F-0001'], self.vault)
        self.assertEqual(code, 0)
        invoke(['task', 'create', 'Outra tarefa', '--objective', 'não relacionada'], self.vault)
        invoke(['journal', 'add', 'nota comum'], self.vault)
        (self.vault / 'notes.md').write_text('documento sobre agulha local', encoding='utf-8')

        before = {}
        for path in sorted(self.vault.rglob('*')):
            if path.is_file():
                info = path.stat()
                before[str(path.relative_to(self.vault))] = (info.st_mtime_ns, info.st_size)

        code, answer, _ = invoke(['ask', '--json', 'agulha local'], self.vault)
        self.assertEqual(code, 0)
        self.assertTrue(answer['read_only'])
        self.assertTrue(answer['local_only'])
        self.assertIn('facts', answer['sources'])
        self.assertIn('files', answer['sources'])
        self.assertIn('agulha local', answer['answer'])

        # Default output is useful plain text in the selected language, not JSON.
        with mock.patch.dict(os.environ, {'HYDRA_LANG': 'pt'}, clear=False):
            code, text, _ = invoke(['ask', 'agulha local'], self.vault)
        self.assertEqual(code, 0)
        self.assertIsInstance(text, str)
        self.assertIn('Consulta local', text)
        self.assertIn('agulha local', text)

        after = {}
        for path in sorted(self.vault.rglob('*')):
            if path.is_file():
                info = path.stat()
                after[str(path.relative_to(self.vault))] = (info.st_mtime_ns, info.st_size)
        self.assertEqual(before, after)

    def test_ask_prefers_accepted_fact_and_returns_late_matching_line(self):
        docs = self.vault / "docs"
        docs.mkdir(parents=True)
        (docs / "services.md").write_text("monitor.service\n" * 250 + "monitor de teste: HDMI\n")
        (docs / "desktop.md").write_text("/home/tester/.config/umbriel\n")
        invoke(["remember", "--key", "display", "monitor de teste: 1280x800"], self.vault)
        invoke(["accept", "F-0001"], self.vault)
        code, result, _ = invoke(["ask", "--json", "monitor de teste"], self.vault)
        self.assertEqual(code, 0)
        self.assertEqual(result["matches"][0]["source"], "facts")
        self.assertIn("monitor de teste: HDMI", result["answer"])
        self.assertNotIn("/home/tester", result["answer"])
        self.assertNotIn("monitor.service", result["answer"])

    def test_ask_searches_docs_accepted_memory_and_tasks_but_filters_secrets(self):
        (self.vault / 'docs').mkdir(parents=True)
        (self.vault / 'docs' / 'guia.md').write_text(
            'needle na documentação do cofre\n'
            'password: hunter2-super-secret\n'
            'api_key=sk-abcdefghijklmnop\n'
            '-----BEGIN PRIVATE KEY-----\nABCsecret\n-----END PRIVATE KEY-----\n',
            encoding='utf-8',
        )
        invoke(['remember', '--key', 'cfg', 'needle pendente não aceita'], self.vault)
        invoke(['remember', '--key', 'ok', 'needle fato aceito'], self.vault)
        invoke(['accept', 'F-0002'], self.vault)
        invoke(['task', 'create', 'needle tarefa local'], self.vault)

        code, answer, _ = invoke(['ask', '--json', 'needle'], self.vault)
        self.assertEqual(code, 0)
        self.assertIn('files', answer['sources'])
        self.assertIn('facts', answer['sources'])
        self.assertIn('tasks', answer['sources'])
        self.assertIn('needle na documentação', answer['answer'])
        self.assertIn('needle fato aceito', answer['answer'])
        self.assertIn('needle tarefa local', answer['answer'])
        self.assertNotIn('pendente não aceita', answer['answer'])
        for secret in ('hunter2-super-secret', 'sk-abcdefghijklmnop', 'ABCsecret'):
            self.assertNotIn(secret, answer['answer'])

        code, secret_answer, _ = invoke(['ask', '--json', 'hunter2-super-secret'], self.vault)
        self.assertEqual(code, 0)
        self.assertEqual(secret_answer['matches'], [])

    def test_ask_on_missing_vault_creates_nothing(self):
        code, answer, _ = invoke(['ask', '--json', 'nada'], self.vault)
        self.assertEqual(code, 0)
        self.assertEqual(answer['matches'], [])
        self.assertFalse(self.vault.exists())
        with mock.patch.dict(os.environ, {'HYDRA_LANG': 'en'}, clear=False):
            code, text, _ = invoke(['ask', 'nada'], self.vault)
        self.assertEqual(code, 0)
        self.assertIsInstance(text, str)
        self.assertIn('No local matches', text)
        self.assertFalse(self.vault.exists())

    def test_agent_confirmation_is_required_before_any_transfer(self):
        code, data, err = invoke(['agent', '--agent', 'omp', 'olá'], self.vault, stdin='n\n')
        self.assertEqual(code, 1)
        self.assertIsNone(data)
        self.assertIn('not confirmed', err)
        self.assertFalse((self.vault / 'agents').exists())
        self.assertFalse((self.vault / 'events.jsonl').exists())

    def test_agent_adapters_use_real_commands_without_shell_and_separate_chats(self):
        fake_dir = self.vault.parent / 'bin'
        fake_dir.mkdir()
        log_dir = self.vault.parent / 'logs'
        log_dir.mkdir()
        for name in tasks.AGENT_IDS:
            script = fake_dir / name
            script.write_text(
                '#!/bin/sh\n'
                'printf "%s\\n" "$@" > "' + str(log_dir / name) + '"\n',
                encoding='utf-8',
            )
            script.chmod(0o755)
        marker = self.vault.parent / 'injected'
        payload = f'olá $(touch {marker}) `touch {marker}`'
        env_base = {
            'PATH': f'{fake_dir}:{os.environ.get("PATH", "/usr/bin:/bin")}',
            'HYDRA_LANG': 'en',
        }
        env_base.pop('HYDRA_AGENT_MODEL', None)
        env_base.pop('HYDRA_AGENT_MODEL_OMP', None)

        with mock.patch.dict(os.environ, env_base, clear=False):
            for name in tasks.AGENT_IDS:
                for key in ('HYDRA_AGENT_MODEL', 'HYDRA_AGENT_MODEL_' + name.upper()):
                    os.environ.pop(key, None)
            code, summary, _ = invoke(['agent', payload, '--agent', 'omp', '--yes', '--save-chat', '--model', 'modelo-x'], self.vault)
            self.assertEqual(code, 0, summary)
            self.assertEqual(summary['agent'], 'omp')
            self.assertEqual(summary['model'], 'modelo-x')
            self.assertEqual(summary['exit_code'], 0)
            argv = (log_dir / 'omp').read_text(encoding='utf-8').splitlines()
            self.assertEqual(argv[:3], ['--model', 'modelo-x', '--'])
            self.assertEqual(argv[3], payload)
            self.assertFalse(marker.exists())

            # User model preferences are forwarded when --model is omitted.
            prefs = self.vault / 'preferences.json'
            prefs.write_text(json.dumps({'models': {'codex': 'pref-model'}}), encoding='utf-8')
            code, summary, _ = invoke(['agent', '--agent', 'codex', '--yes', '--save-chat', 'outra mensagem'], self.vault)
            self.assertEqual(code, 0, summary)
            self.assertEqual(summary['model'], 'pref-model')
            argv = (log_dir / 'codex').read_text(encoding='utf-8').splitlines()
            self.assertEqual(argv[:3], ['--model', 'pref-model', '--'])
            self.assertEqual(argv[3], 'outra mensagem')

            code, summary, _ = invoke(['agent', '--agent', 'hermes', '--yes', '--save-chat', 'mensagem hermes'], self.vault)
            self.assertEqual(code, 0, summary)
            self.assertEqual((log_dir / 'hermes').read_text(encoding='utf-8').splitlines(),
                             ['chat', '-q', 'mensagem hermes'])

            code, summary, _ = invoke(['agent', '--agent', 'claude', '--yes', '--save-chat', 'mensagem claude'], self.vault)
            self.assertEqual(code, 0, summary)
            self.assertEqual((log_dir / 'claude').read_text(encoding='utf-8').splitlines(),
                             ['--', 'mensagem claude'])

            code, summary, _ = invoke(['agent', '--agent', 'opencode', '--yes', '--save-chat', 'mensagem opencode'], self.vault)
            self.assertEqual(code, 0, summary)
            self.assertEqual((log_dir / 'opencode').read_text(encoding='utf-8').splitlines(),
                             ['--prompt', 'mensagem opencode'])

        # Chats are stored separately per agent and never mixed.
        omp_chat = (self.vault / 'agents' / 'omp' / 'chat.jsonl').read_text(encoding='utf-8')
        codex_chat = (self.vault / 'agents' / 'codex' / 'chat.jsonl').read_text(encoding='utf-8')
        self.assertIn(payload, omp_chat)
        self.assertNotIn('outra mensagem', omp_chat)
        self.assertIn('outra mensagem', codex_chat)
        self.assertNotIn(payload, codex_chat)
        for path in (self.vault / 'agents' / 'omp' / 'chat.jsonl',):
            self.assertEqual(stat.S_IMODE(path.stat().st_mode), 0o600)

        code, report, _ = invoke(['verify'], self.vault)
        self.assertEqual(code, 0)
        self.assertTrue(report['ok'])

    def test_agent_task_handoff_includes_durable_context(self):
        fake_dir = self.vault.parent / 'bin'
        fake_dir.mkdir()
        log = self.vault.parent / 'omp.log'
        script = fake_dir / 'omp'
        script.write_text('#!/bin/sh\nprintf "%s\\n" "$@" > "' + str(log) + '"\n', encoding='utf-8')
        script.chmod(0o755)
        invoke(['task', 'create', 'Continuar', '--objective', 'Objetivo durável', '--next', 'passo final'], self.vault)
        with mock.patch.dict(os.environ, {'PATH': f'{fake_dir}:{os.environ.get("PATH", "/usr/bin:/bin")}'}, clear=False):
            for key in ('HYDRA_AGENT_MODEL', 'HYDRA_AGENT_MODEL_OMP'):
                os.environ.pop(key, None)
            code, summary, _ = invoke(['agent', '--agent', 'omp', '--yes', '--task', 'T-0001', 'continue'], self.vault)
        self.assertEqual(code, 0, summary)
        raw = log.read_text(encoding='utf-8')
        self.assertTrue(raw.startswith('--\ncontinue\n\n'))
        self.assertIn('Objetivo durável', raw)
        self.assertIn('passo final', raw)

    def test_unknown_agent_and_missing_binary_never_spawn(self):
        code, _, err = invoke(['agent', '--agent', 'desconhecido', '--yes', 'oi'], self.vault)
        self.assertEqual(code, 2)
        self.assertIn('Unknown agent', err)
        with mock.patch.dict(os.environ, {'PATH': '/nonexistent', 'HYDRA_LANG': 'en'}, clear=False):
            code, _, err = invoke(['agent', '--agent', 'omp', '--yes', 'oi'], self.vault)
        self.assertEqual(code, 2)
        self.assertIn('not found', err)
        self.assertFalse((self.vault / 'agents').exists())

    def test_agent_has_no_transcript_by_default_and_lists_updated_tasks(self):
        fake_dir = self.vault.parent / 'bin'
        fake_dir.mkdir(exist_ok=True)
        script = fake_dir / 'omp'
        script.write_text('#!/bin/sh\nexit 0\n', encoding='utf-8')
        script.chmod(0o755)
        with mock.patch.dict(os.environ, {'PATH': f'{fake_dir}:{os.environ.get("PATH", "/usr/bin:/bin")}',
                                          'HYDRA_LANG': 'en'}, clear=False):
            code, summary, _ = invoke(['agent', '--agent', 'omp', '--yes', 'sem transcrição'], self.vault)
        self.assertEqual(code, 0, summary)
        self.assertFalse(summary['transcript'])
        self.assertIsNone(summary['chat'])
        self.assertFalse((self.vault / 'agents').exists())
        self.assertTrue((self.vault / 'events.jsonl').is_file())
        events = (self.vault / 'events.jsonl').read_text(encoding='utf-8')
        self.assertNotIn('sem transcrição', events)

        invoke(['task', 'create', 'Listar contratos'], self.vault)
        code, listed, _ = invoke(['tasks', '--json'], self.vault)
        self.assertEqual(code, 0)
        self.assertEqual(listed, [{'id': 'T-0001', 'title': 'Listar contratos', 'state': 'open'}])
        code, text, _ = invoke(['tasks'], self.vault)
        self.assertEqual(code, 0)
        self.assertIn('T-0001 [open] Listar contratos', text)

    def test_agent_without_flag_offers_interactive_selection_and_preview(self):
        fake_dir = self.vault.parent / 'bin'
        fake_dir.mkdir(exist_ok=True)
        log = self.vault.parent / 'omp-selected.log'
        script = fake_dir / 'omp'
        script.write_text(
            '#!/bin/sh\nprintf "%s\\n" "$@" > "' + str(log) + '"\n',
            encoding='utf-8',
        )
        script.chmod(0o755)
        env = {
            'PATH': f'{fake_dir}:{os.environ.get("PATH", "/usr/bin:/bin")}',
            'HYDRA_LANG': 'en',
        }
        with mock.patch.dict(os.environ, env, clear=False):
            for key in ('HYDRA_AGENT', 'HYDRA_AGENT_MODEL', 'HYDRA_AGENT_MODEL_OMP'):
                os.environ.pop(key, None)
            # Deny after selecting: preview must show the context and nothing is sent.
            code, data, err = invoke(['agent', 'mensagem interativa'], self.vault, stdin='1\nn\n')
            self.assertEqual(code, 1, err)
            self.assertIsNone(data)
            self.assertIn('Choose the agent', err)
            self.assertIn('Context', err)
            self.assertIn('mensagem interativa', err)
            self.assertFalse(log.exists())
            self.assertFalse((self.vault / 'agents').exists())

            # Confirm the selection: agent receives the prompt.
            code, summary, err = invoke(['agent', 'mensagem interativa'], self.vault, stdin='1\ny\n')
            self.assertEqual(code, 0, err)
            self.assertEqual(summary['agent'], 'omp')
            argv = log.read_text(encoding='utf-8').splitlines()
            self.assertEqual(argv, ['--', 'mensagem interativa'])

    def test_agent_confirmation_preview_shows_task_context(self):
        invoke(['task', 'create', 'Retomar', '--objective', 'Objetivo privado',
                '--next', 'passo importante'], self.vault)
        code, data, err = invoke(['agent', 'continuar', '--agent', 'omp', '--task', 'T-0001'],
                                 self.vault, stdin='n\n')
        self.assertEqual(code, 1)
        self.assertIsNone(data)
        self.assertIn('Transfer context preview', err)
        self.assertIn('T-0001', err)
        self.assertIn('Objetivo privado', err)
        self.assertIn('passo importante', err)
        self.assertIn('continuar', err)
        events = (self.vault / 'events.jsonl').read_text(encoding='utf-8')
        self.assertNotIn('agent.transfer', events)

    def test_chat_is_separate_from_vault_tasks_and_memory(self):
        fake_dir = self.vault.parent / 'bin'
        fake_dir.mkdir(exist_ok=True)
        log = self.vault.parent / 'omp-chat.log'
        script = fake_dir / 'omp'
        script.write_text(
            '#!/bin/sh\nprintf "%s\\n" "$@" > "' + str(log) + '"\n',
            encoding='utf-8',
        )
        script.chmod(0o755)
        (self.vault / 'docs').mkdir(parents=True)
        (self.vault / 'docs' / 'privado.md').write_text('conteudo secreto do cofre', encoding='utf-8')
        invoke(['remember', '--key', 'k', 'memoria privada'], self.vault)
        invoke(['journal', 'add', 'diario privado'], self.vault)
        invoke(['task', 'create', 'Tarefa privada', '--objective', 'objetivo privado'], self.vault)

        snapshot = {name: (self.vault / name).read_bytes()
                    for name in ('facts.json', 'journal.json', 'tasks.json', 'events.jsonl')}
        env = {
            'PATH': f'{fake_dir}:{os.environ.get("PATH", "/usr/bin:/bin")}',
            'HYDRA_LANG': 'en',
        }
        with mock.patch.dict(os.environ, env, clear=False):
            for key in ('HYDRA_AGENT', 'HYDRA_AGENT_MODEL', 'HYDRA_AGENT_MODEL_OMP'):
                os.environ.pop(key, None)
            code, summary, err = invoke(
                ['chat', '--agent', 'omp', '--task', 'T-0001', '--yes', 'conversa solta'],
                self.vault,
            )
        self.assertEqual(code, 0, err)
        argv = log.read_text(encoding='utf-8').splitlines()
        self.assertEqual(argv, ['--', 'conversa solta'])
        argv_text = '\n'.join(argv).lower()
        for forbidden in ('privado', 'secreto', 'sandbox', 'memoria', 'objetivo'):
            self.assertNotIn(forbidden, argv_text)
        for name, payload in snapshot.items():
            self.assertEqual((self.vault / name).read_bytes(), payload, name)
        self.assertFalse((self.vault / 'agents').exists())

        # Chat data never surfaces through local ask either.
        with mock.patch.dict(os.environ, {'HYDRA_LANG': 'en'}, clear=False):
            code, answer, _ = invoke(['ask', '--json', 'conversa solta'], self.vault)
        self.assertEqual(code, 0)
        self.assertEqual(answer['matches'], [])

        # Transcript remains explicit opt-in and does not touch memory.
        with mock.patch.dict(os.environ, env, clear=False):
            code, summary, err = invoke(
                ['chat', '--agent', 'omp', '--yes', '--save-chat', 'conversa salva'],
                self.vault,
            )
        self.assertEqual(code, 0, err)
        self.assertTrue(summary['transcript'])
        for name, payload in snapshot.items():
            self.assertEqual((self.vault / name).read_bytes(), payload, name)
        self.assertTrue((self.vault / 'agents' / 'omp' / 'chat.jsonl').is_file())


if __name__ == '__main__':
    unittest.main()
