#!/usr/bin/env python3
"""Timed confirmation journal for advanced Umbriel Studio output changes."""
import copy
import fcntl
import json
import math
import os
from pathlib import Path
import signal
import subprocess
import sys
import tempfile
import time
import tomllib
import uuid

import umbriel_config


DEFAULT_CONFIRM_SECONDS = 15
JOURNAL_NAME = '.studio-output-transaction.json'
LOCK_NAME = '.studio-output.lock'
_ABSENT = object()


def _now():
    return time.time()


def _owner_pid():
    return os.getppid()


def journal_path(directory=None):
    root = Path(directory) if directory is not None else umbriel_config.config_dir()
    return root / 'hydra' / JOURNAL_NAME


def _lock(directory):
    path = Path(directory) / 'hydra' / LOCK_NAME
    if path.is_symlink():
        raise ValueError('Recusando usar o bloqueio da transação de saída como link simbólico')
    path.parent.mkdir(parents=True, exist_ok=True)
    handle = path.open('a')
    fcntl.flock(handle, fcntl.LOCK_EX)
    return handle


def _pid_alive(pid):
    try:
        pid = int(pid)
    except (TypeError, ValueError):
        return False
    if pid <= 0:
        return False
    try:
        os.kill(pid, 0)
    except ProcessLookupError:
        return False
    except PermissionError:
        pass
    except OSError:
        return False
    try:
        stat = Path('/proc/' + str(pid) + '/stat').read_text()
        if stat.rsplit(')', 1)[1].split()[0] == 'Z':
            return False
    except (OSError, IndexError):
        pass
    return True


def _same(left, right):
    if left is _ABSENT or right is _ABSENT:
        return left is right
    return json.dumps(left, ensure_ascii=False, sort_keys=True, separators=(',', ':')) == \
        json.dumps(right, ensure_ascii=False, sort_keys=True, separators=(',', ':'))


def _read_journal(directory):
    path = journal_path(directory)
    if not path.exists():
        return None
    try:
        data = json.loads(path.read_text(encoding='utf8'))
    except (OSError, json.JSONDecodeError) as error:
        raise ValueError('Diário de confirmação de saída inválido: ' + str(error))
    if not isinstance(data, dict):
        raise ValueError('Diário de confirmação de saída inválido')
    return data


def _write_journal(directory, journal):
    path = journal_path(directory)
    path.parent.mkdir(parents=True, exist_ok=True)
    temp = None
    try:
        with tempfile.NamedTemporaryFile(mode='w', encoding='utf8', dir=path.parent,
                                         prefix='.studio-output-', suffix='.json',
                                         delete=False) as stream:
            temp = Path(stream.name)
            json.dump(journal, stream, ensure_ascii=False, sort_keys=True)
            stream.flush()
            os.fsync(stream.fileno())
        os.replace(temp, path)
        temp = None
    finally:
        if temp is not None:
            temp.unlink(missing_ok=True)


def _delete_journal(directory):
    journal_path(directory).unlink(missing_ok=True)


def _expired(journal):
    return _now() >= float(journal.get('deadline', 0))


def _should_recover(journal):
    # The writer holds the output lock through confirmation setup. Seeing
    # "applying" after acquiring that lock means the writer was interrupted.
    return (journal.get('status') == 'applying' or _expired(journal)
            or not _pid_alive(journal.get('ownerPid', 0)))


def _prune_tables(value):
    if not isinstance(value, dict):
        return copy.deepcopy(value)
    result = {}
    for key, child in value.items():
        if isinstance(child, dict):
            child = _prune_tables(child)
            if not child:
                continue
        result[key] = child
    return result


def _output_map(draft):
    if not isinstance(draft, dict):
        return {}
    value = draft.get('output')
    if not isinstance(value, dict):
        return {}
    return _prune_tables(value)


def _owned_path(directory):
    return Path(directory) / 'hydra' / 'studio.toml'


def _read_owned_draft(directory):
    path = _owned_path(directory)
    if path.is_symlink():
        raise ValueError('Recusando ler configuração Umbriel por link simbólico')
    if not path.exists():
        return {}
    text = path.read_text(encoding='utf8')
    if not text.strip():
        return {}
    return tomllib.loads(text)


def _changed_outputs(base, applied):
    names = sorted(set(base) | set(applied))
    result = []
    for name in names:
        if not _same(base.get(name, _ABSENT), applied.get(name, _ABSENT)):
            result.append(str(name))
    return result


def _merge_three_way(base, applied, current):
    if _same(applied, current):
        return copy.deepcopy(base) if base is not _ABSENT else _ABSENT
    if _same(applied, base):
        return copy.deepcopy(current) if current is not _ABSENT else _ABSENT
    if base is _ABSENT and isinstance(applied, dict):
        base = {}
    if applied is _ABSENT and isinstance(base, dict):
        applied = {}
    if isinstance(base, dict) and isinstance(applied, dict) and isinstance(current, dict):
        result = {}
        for key in sorted(set(base) | set(applied) | set(current)):
            value = _merge_three_way(base.get(key, _ABSENT),
                                     applied.get(key, _ABSENT),
                                     current.get(key, _ABSENT))
            if value is not _ABSENT:
                result[key] = value
        return result
    return copy.deepcopy(current) if current is not _ABSENT else _ABSENT


def _output_payload(journal):
    if not journal:
        return None
    status = str(journal.get('status', 'confirming'))
    deadline = float(journal.get('deadline', 0))
    remaining = max(0, math.ceil(deadline - _now()))
    if status == 'rollback_failed':
        state = 'rollback_failed'
        remaining = 0
    else:
        state = 'confirming'
    return {
        'active': True,
        'state': state,
        'expiresAt': deadline,
        'remainingSeconds': remaining,
        'timeoutSeconds': journal.get('timeout', DEFAULT_CONFIRM_SECONDS),
        'changedOutputs': list(journal.get('changedOutputs') or []),
        'error': str(journal.get('lastError') or '') if state == 'rollback_failed' else '',
    }


def _apply_rollback(studio, journal):
    base = journal.get('baseOutput')
    applied = journal.get('appliedOutput')
    base_map = base if isinstance(base, dict) else {}
    applied_map = applied if isinstance(applied, dict) else {}
    snapshot = studio._read_state()
    for attempt in range(2):
        updated = snapshot['draft']
        current_map = _output_map(updated)
        if journal.get('status') == 'applying' and _same(current_map, base_map):
            return
        merged = _merge_three_way(base_map, applied_map, current_map)
        if merged:
            updated['output'] = merged
        else:
            updated.pop('output', None)
        studio.validate_draft(updated)
        content = studio.generate_toml(updated)
        try:
            umbriel_config.commit('studio', content, reload=True,
                                  expected_revision=snapshot['revision'])
            return
        except ValueError:
            # A direct config writer uses a different lock. Re-merge once
            # against a newer snapshot; repeated contention keeps the journal.
            if attempt:
                raise
            latest = studio._read_state()
            if latest['revision'] == snapshot['revision']:
                raise
            snapshot = latest


def _attempt_rollback(studio, directory, journal):
    try:
        _apply_rollback(studio, journal)
    except Exception as error:
        failed = dict(journal)
        failed['status'] = 'rollback_failed'
        failed['lastError'] = str(error)
        _write_journal(directory, failed)
        return False
    _delete_journal(directory)
    return True


def _state_with_journal(studio, directory, journal):
    state = studio._read_state()
    state['outputTransaction'] = _output_payload(journal)
    return state


def _spawn_watchdog(directory, session_id):
    process = subprocess.Popen(
        [sys.executable or 'python3', str(Path(__file__).resolve()),
         'watch', str(Path(directory)), str(session_id)],
        stdin=subprocess.DEVNULL,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        start_new_session=True,
        close_fds=True)
    return int(process.pid)


def _watch(studio, directory, session_id):
    if not session_id:
        return 1
    directory = Path(directory)
    while True:
        if not journal_path(directory).exists():
            return 0
        lock = _lock(directory)
        delay = 0.5
        try:
            journal = _read_journal(directory)
            if not journal or str(journal.get('sessionId') or '') != session_id:
                return 0
            status = str(journal.get('status', 'confirming'))
            if status not in ('applying', 'confirming'):
                return 0
            now = _now()
            deadline = float(journal.get('deadline', 0))
            if now >= deadline or _should_recover(journal):
                _attempt_rollback(studio, directory, journal)
                return 0
            delay = min(0.5, max(0.05, deadline - now))
        finally:
            lock.close()
        time.sleep(delay)


def current(studio):
    directory = umbriel_config.config_dir()
    lock = _lock(directory)
    try:
        journal = _read_journal(directory)
        if journal and _should_recover(journal):
            _attempt_rollback(studio, directory, journal)
            journal = _read_journal(directory)
        return _state_with_journal(studio, directory, journal)
    finally:
        lock.close()


def _ensure_no_pending_locked(studio, directory):
    journal = _read_journal(directory)
    if not journal:
        return
    if _should_recover(journal):
        _attempt_rollback(studio, directory, journal)
        if _read_journal(directory) is not None:
            raise ValueError('Não foi possível reverter a confirmação de saída pendente antes de salvar')
        return
    raise ValueError('Confirme ou reverta as alterações de saída pendentes antes de salvar')


def ensure_no_pending(studio):
    directory = umbriel_config.config_dir()
    lock = _lock(directory)
    try:
        _ensure_no_pending_locked(studio, directory)
    finally:
        lock.close()


def save(studio, draft, expected_revision=None, reload=True,
         output_confirmation=False, timeout=None):
    studio.validate_draft(draft)
    content = studio.generate_toml(draft)
    directory = umbriel_config.config_dir()
    lock = _lock(directory)
    try:
        _ensure_no_pending_locked(studio, directory)
        if not output_confirmation:
            umbriel_config.commit('studio', content, reload=reload,
                                  expected_revision=expected_revision)
            return _state_with_journal(studio, directory, None)
        base_map = _output_map(_read_owned_draft(directory))
        applied_map = _output_map(draft)
        if _same(base_map, applied_map):
            umbriel_config.commit('studio', content, reload=reload,
                                  expected_revision=expected_revision)
            return _state_with_journal(studio, directory, None)
        seconds = DEFAULT_CONFIRM_SECONDS if timeout is None else float(timeout)
        session_id = uuid.uuid4().hex
        now = _now()
        pending = {
            'version': 1,
            'sessionId': session_id,
            'created': now,
            'deadline': now + seconds,
            'timeout': seconds,
            'ownerPid': _owner_pid(),
            'status': 'applying',
            'lastError': '',
            'baseOutput': base_map,
            'appliedOutput': applied_map,
            'changedOutputs': _changed_outputs(base_map, applied_map),
            'watchdogPid': 0,
        }
        _write_journal(directory, pending)
        try:
            pending['watchdogPid'] = _spawn_watchdog(directory, session_id)
        except OSError as error:
            _delete_journal(directory)
            raise ValueError('Não foi possível iniciar o vigilante de reversão de saída: '
                             + str(error)) from None
        try:
            umbriel_config.commit('studio', content, reload=reload,
                                  expected_revision=expected_revision)
        except Exception:
            _delete_journal(directory)
            raise
        pending['status'] = 'confirming'
        pending['deadline'] = _now() + seconds
        try:
            _write_journal(directory, pending)
            return _state_with_journal(studio, directory, pending)
        except Exception:
            _attempt_rollback(studio, directory, pending)
            raise
    finally:
        lock.close()


def confirm(studio):
    directory = umbriel_config.config_dir()
    lock = _lock(directory)
    try:
        journal = _read_journal(directory)
        if not journal:
            return _state_with_journal(studio, directory, None)
        if _should_recover(journal):
            _attempt_rollback(studio, directory, journal)
            return _state_with_journal(studio, directory, _read_journal(directory))
        if str(journal.get('status')) != 'confirming':
            raise ValueError('A reversão das alterações de saída precisa ser concluída antes de confirmar')
        state = _state_with_journal(studio, directory, None)
        _delete_journal(directory)
        return state
    finally:
        lock.close()


def rollback(studio):
    directory = umbriel_config.config_dir()
    lock = _lock(directory)
    try:
        journal = _read_journal(directory)
        if not journal:
            return _state_with_journal(studio, directory, None)
        _attempt_rollback(studio, directory, journal)
        return _state_with_journal(studio, directory, _read_journal(directory))
    finally:
        lock.close()


def recover(studio):
    directory = umbriel_config.config_dir()
    lock = _lock(directory)
    try:
        journal = _read_journal(directory)
        if not journal:
            return {'recovered': False}
        recovered = False
        if _should_recover(journal):
            recovered = _attempt_rollback(studio, directory, journal)
        journal = _read_journal(directory)
        state = _state_with_journal(studio, directory, journal)
        return {'recovered': recovered and journal is None, 'state': state}
    finally:
        lock.close()


def _main(argv):
    if len(argv) == 4 and argv[1] == 'watch':
        directory = Path(argv[2])
        umbriel_config.config_dir = lambda: directory
        import umbriel_studio
        signal.signal(signal.SIGHUP, signal.SIG_IGN)
        return _watch(umbriel_studio, directory, argv[3])
    print('usage: umbriel_studio_outputs.py watch <config-dir> <session>', file=sys.stderr)
    return 2


if __name__ == '__main__':
    raise SystemExit(_main(sys.argv))
