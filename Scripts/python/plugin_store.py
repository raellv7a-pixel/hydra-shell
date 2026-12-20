#!/usr/bin/env python3
"""Fetch a Hydra catalog or stage a plugin until the shell accepts it."""
import json
import os
from pathlib import Path
import re
import select
import shutil
import subprocess
import sys
import tempfile


PLUGIN_ID = re.compile(r'[A-Za-z0-9][A-Za-z0-9_.-]*')
SOURCE = re.compile(r'https://[A-Za-z0-9][A-Za-z0-9.-]*(?::[0-9]{1,5})?(?:/[A-Za-z0-9_~.-]+)+/?')


def checkout(url, repo, plugin=None):
    if not SOURCE.fullmatch(url) or any(part in ('.', '..') for part in url.split('/')):
        raise ValueError('Invalid HTTPS plugin source')
    if plugin is not None and not PLUGIN_ID.fullmatch(plugin):
        raise ValueError('Invalid plugin ID')
    env = dict(os.environ, GIT_TERMINAL_PROMPT='0', GIT_ALLOW_PROTOCOL='https')
    subprocess.run(['git', 'clone', '--filter=blob:none', '--sparse', '--depth=1', '--quiet',
                    '--', url, repo], env=env, check=True)
    if plugin:
        subprocess.run(['git', '-C', repo, 'sparse-checkout', 'set', '--', plugin], env=env, check=True)


def validate(candidate, plugin, version):
    if candidate.is_symlink() or not candidate.is_dir() or any(p.is_symlink() for p in candidate.rglob('*')):
        raise ValueError('Missing plugin directory or symbolic link in plugin')
    manifest = json.loads((candidate / 'manifest.json').read_text(encoding='utf-8'))
    if not isinstance(manifest, dict) or manifest.get('id') != plugin:
        raise ValueError('Plugin ID does not match request')
    if not all(manifest.get(k) for k in ('name', 'author', 'description')):
        raise ValueError('Incomplete plugin manifest')
    actual = manifest.get('version')
    if not isinstance(actual, str) or not re.fullmatch(r'[0-9]+\.[0-9]+\.[0-9]+', actual) or (version and version != actual):
        raise ValueError('Invalid or unexpected plugin version')
    entries = manifest.get('entryPoints')
    if not isinstance(entries, dict) or not entries:
        raise ValueError('Missing plugin entry points')
    for path in entries.values():
        if not isinstance(path, str) or Path(path).is_absolute() or '..' in Path(path).parts or not (candidate / path).is_file():
            raise ValueError('Invalid or missing plugin entry point')
    return manifest


def exchange(a, b):
    # Both directories live on the same filesystem. Never fall back to copying.
    subprocess.run(['mv', '--exchange', '--no-copy', '-T', '--', a, b], check=True)


class RecoveryRequired(Exception):
    """Do not clean the last copy of an installation if rollback itself failed."""


def publish(candidate, dest, plugin, version, update, accept):
    manifest = validate(candidate, plugin, version)
    settings = candidate / 'settings.json'
    settings.unlink(missing_ok=True)
    if dest.is_symlink() or dest.exists() != update:
        raise ValueError('Plugin destination changed; refresh the catalog')
    if update:
        old = dest / 'settings.json'
        if old.is_symlink():
            raise ValueError('Refusing symbolic link for plugin settings')
        if old.exists():
            shutil.copy2(old, settings)
        exchange(candidate, dest)
    else:
        candidate.rename(dest)
    accepted = False
    try:
        accepted = accept(manifest)
        if not accepted:
            raise ValueError('Plugin activation rejected')
    finally:
        if not accepted:
            if update:
                try:
                    exchange(candidate, dest)
                except (OSError, subprocess.CalledProcessError) as error:
                    raise RecoveryRequired(f'Previous version retained at {candidate}') from error
            else:
                dest.rename(candidate)


def confirm(manifest):
    print(json.dumps(manifest, allow_nan=False), flush=True)
    ready, _, _ = select.select([sys.stdin], [], [], 60)
    return bool(ready) and sys.stdin.readline() == 'accept\n'


def main(args):
    if len(args) == 1:
        with tempfile.TemporaryDirectory() as tmp:
            repo = Path(tmp) / 'repo'
            checkout(args[0], repo)
            registry = repo / 'registry.json'
            if registry.is_symlink():
                raise ValueError('Invalid catalog')
            print(registry.read_text(encoding='utf-8'))
        return

    url, plugin, directory, key, version, mode = args
    if not PLUGIN_ID.fullmatch(plugin) or not re.fullmatch(r'(?:[a-f0-9]{6}:)?' + re.escape(plugin), key):
        raise ValueError('Invalid plugin destination')
    root = Path(directory)
    root.mkdir(parents=True, exist_ok=True)
    tmp = Path(tempfile.mkdtemp(dir=root, prefix='.install-'))
    keep = False
    try:
        repo = tmp / 'repo'
        checkout(url, repo, plugin)
        publish(repo / plugin, root / key, plugin, version, mode == 'update', confirm)
    except RecoveryRequired:
        keep = True
        raise
    finally:
        if not keep:
            shutil.rmtree(tmp, ignore_errors=True)


if __name__ == '__main__':
    try:
        main(sys.argv[1:])
    except (OSError, ValueError, subprocess.CalledProcessError, RecoveryRequired) as error:
        sys.exit(str(error))
