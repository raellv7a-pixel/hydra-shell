#!/usr/bin/env python3
"""Portal chooser UI bridge. The official backend retains all capture ownership."""
import json
import os
from pathlib import Path
import shutil
import signal
import socket
import struct
import subprocess
import sys
import tempfile
import uuid


def official_picker():
    found = shutil.which('umbriel-share-picker')
    if found:
        return found
    # Package manifests resolve distro-specific libexec locations without pinning one.
    for command in (['pacman', '-Ql', 'xdg-desktop-portal-umbriel'],
                    ['dpkg-query', '-L', 'xdg-desktop-portal-umbriel'],
                    ['rpm', '-ql', 'xdg-desktop-portal-umbriel']):
        if not shutil.which(command[0]):
            continue
        result = subprocess.run(command, capture_output=True, text=True, timeout=3)
        for line in result.stdout.splitlines():
            candidate = line.split()[-1] if line.split() else ''
            if Path(candidate).name == 'umbriel-share-picker' and os.access(candidate, os.X_OK):
                return candidate
    for prefix in ('/usr', '/usr/local'):
        for directory in ('libexec', 'lib'):
            candidate = f'{prefix}/{directory}/umbriel-share-picker'
            if os.access(candidate, os.X_OK):
                return candidate
    raise OSError('Official umbriel-share-picker is not installed')


def _nonempty_str(value):
    return isinstance(value, str) and bool(value)


def _strict_int(value):
    return type(value) is int


def validate_request(request):
    if not isinstance(request, dict) or type(request.get('multiple')) is not bool:
        raise ValueError('Invalid chooser request')
    if 'region' in request and type(request['region']) is not bool:
        raise ValueError('Invalid region flag')
    types = request.get('types')
    if not isinstance(types, list) or any(
            not isinstance(kind, str) or kind not in ('monitor', 'window') for kind in types):
        raise ValueError('Invalid source types')
    outputs, windows = request.get('outputs'), request.get('windows')
    if not isinstance(outputs, list) or not isinstance(windows, list):
        raise ValueError('Missing source list')
    names = set()
    for row in outputs:
        if (not isinstance(row, dict) or not _nonempty_str(row.get('name'))
                or not isinstance(row.get('title', ''), str)
                or any(not _strict_int(row[key]) or row[key] <= 0
                       for key in ('width', 'height') if key in row)
                or not isinstance(row.get('description', ''), str)
                or type(row.get('focused', False)) is not bool):
            raise ValueError('Invalid output source')
        if row['name'] in names:
            raise ValueError('Duplicate output source')
        names.add(row['name'])
    identifiers = set()
    for row in windows:
        if (not isinstance(row, dict) or not _nonempty_str(row.get('identifier'))
                or not isinstance(row.get('title', ''), str)
                or not isinstance(row.get('app_id', ''), str)):
            raise ValueError('Invalid window source')
        if row['identifier'] in identifiers:
            raise ValueError('Duplicate window source')
        identifiers.add(row['identifier'])
    return request


def validate_response(request, response):
    if not isinstance(response, dict):
        raise ValueError('Invalid chooser response')
    selections = response.get('selections')
    if not isinstance(selections, list) or (not request['multiple'] and len(selections) > 1):
        raise ValueError('Invalid selection count')
    # Legacy selections-only responses default to non-dynamic.
    dynamic = response.get('dynamic', False)
    if type(dynamic) is not bool:
        raise ValueError('Invalid dynamic flag')
    monitor_allowed = 'monitor' in request['types']
    allowed = {('monitor', row['name']) for row in request['outputs']} if monitor_allowed else set()
    if 'window' in request['types']:
        allowed |= {('window', row['identifier']) for row in request['windows']}
    region_allowed = monitor_allowed and request.get('region') is True
    seen = set()
    result = []
    for row in selections:
        if not isinstance(row, dict):
            raise ValueError('Invalid selection')
        kind = row.get('kind')
        if kind == 'monitor':
            value = row.get('output')
            if not isinstance(value, str) or ('monitor', value) not in allowed:
                raise ValueError('Unknown source')
            identity = ('monitor', value)
            normalized = {'kind': 'monitor', 'output': value}
        elif kind == 'window':
            value = row.get('identifier')
            if not isinstance(value, str) or ('window', value) not in allowed:
                raise ValueError('Unknown source')
            identity = ('window', value)
            normalized = {'kind': 'window', 'identifier': value}
        elif kind == 'region':
            if not region_allowed:
                raise ValueError('Region selection is not enabled')
            output = row.get('output')
            geometry = [row.get(key) for key in ('x', 'y', 'width', 'height')]
            if (not isinstance(output, str) or ('monitor', output) not in allowed
                    or any(not _strict_int(value) for value in geometry)
                    or geometry[0] < 0 or geometry[1] < 0
                    or geometry[2] <= 0 or geometry[3] <= 0):
                raise ValueError('Invalid region selection')
            x, y, width, height = geometry
            identity = ('region', output, x, y, width, height)
            normalized = {'kind': 'region', 'output': output,
                          'x': x, 'y': y, 'width': width, 'height': height}
        else:
            raise ValueError('Invalid selection kind')
        if identity in seen:
            raise ValueError('Duplicate source')
        seen.add(identity)
        result.append(normalized)
    if dynamic and (len(result) != 1 or result[0]['kind'] == 'region'):
        raise ValueError('Dynamic requires exactly one non-region source')
    return {'selections': result, 'dynamic': dynamic}


def ipc_args():
    # Target this checkout's own shell instance, never another running instance.
    path = os.environ.get('HYDRA_SHARE_PICKER_CONFIG_PATH')
    if path:
        return ['qs', '-p', path]
    return ['qs', '-p', str(Path(__file__).resolve().parents[2])]


def choose(request):
    runtime = os.environ.get('XDG_RUNTIME_DIR', '')
    info = os.stat(runtime)
    if not Path(runtime).is_absolute() or info.st_uid != os.getuid() or info.st_mode & 0o077:
        raise OSError('A private XDG_RUNTIME_DIR is required')
    with tempfile.TemporaryDirectory(prefix='hydra-share-', dir=runtime) as temporary:
        path = str(Path(temporary) / 'chooser.sock')
        token = uuid.uuid4().hex
        with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as listener:
            listener.bind(path)
            os.chmod(path, 0o600)
            listener.listen(1)
            listener.settimeout(3)
            result = subprocess.run(ipc_args() + ['ipc', 'call', 'screenshare', 'open', path, token],
                                    capture_output=True, text=True, timeout=2)
            if result.returncode or result.stdout.strip() != 'ok':
                raise OSError('Hydra did not accept the request')
            with listener.accept()[0] as connection:
                _, uid, _ = struct.unpack('3i', connection.getsockopt(socket.SOL_SOCKET, socket.SO_PEERCRED, 12))
                if uid != os.getuid():
                    raise OSError('Unexpected chooser peer')
                # The portal can kill a chooser without running Python cleanup.
                # The accepted connection no longer needs a filesystem name.
                os.unlink(path)
                os.rmdir(temporary)
                connection.settimeout(6)
                connection.sendall((json.dumps({'token': token, 'request': request}) + '\n').encode())
                buffered = b''
                while True:
                    chunk = connection.recv(65536)
                    if not chunk:
                        raise OSError('Hydra disconnected before selecting')
                    buffered += chunk
                    if len(buffered) > 1024 * 1024:
                        raise ValueError('Chooser response too large')
                    while b'\n' in buffered:
                        line, buffered = buffered.split(b'\n', 1)
                        message = json.loads(line)
                        if not isinstance(message, dict) or message.get('token') != token:
                            raise ValueError('Wrong chooser request token')
                        if message.get('alive') is True:
                            continue
                        return validate_response(request, message)


def fallback(raw):
    # Keep the PID the portal owns, even when it forcibly cancels the chooser.
    picker = official_picker()
    with os.fdopen(os.memfd_create('hydra-chooser'), 'w+b') as request:
        request.write(raw)
        request.seek(0)
        os.dup2(request.fileno(), 0)
    os.execv(picker, [picker])


def main():
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(1))
    signal.signal(signal.SIGINT, lambda *_: sys.exit(1))
    raw = sys.stdin.buffer.read()
    request = validate_request(json.loads(raw))
    try:
        response = choose(request)
    except (OSError, ValueError, subprocess.SubprocessError) as error:
        print('hydra-share-picker: ' + str(error) + '; using official picker', file=sys.stderr)
        return fallback(raw)
    print(json.dumps(response, separators=(',', ':')), flush=True)
    return 0


if __name__ == '__main__':
    try:
        sys.exit(main())
    except (OSError, ValueError, subprocess.SubprocessError) as error:
        print('hydra-share-picker: ' + str(error), file=sys.stderr)
        sys.exit(1)
