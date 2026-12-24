import os
from pathlib import Path
import selectors
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import hydra_share_picker as bridge


def sample_request():
    return {
        'multiple': False,
        'types': ['monitor', 'window'],
        'outputs': [{
            'name': 'DP-1',
            'title': 'Primary monitor',
            'width': 2560,
            'height': 1440,
            'description': 'DisplayPort',
            'focused': True,
        }],
        'windows': [{
            'identifier': 'opaque-window-id',
            'title': 'Terminal',
            'app_id': 'org.example.Terminal',
        }],
    }


class PickerContractTests(unittest.TestCase):
    def setUp(self):
        self.request = sample_request()
        self.monitor = {'kind': 'monitor', 'output': 'DP-1'}
        self.window = {'kind': 'window', 'identifier': 'opaque-window-id'}
        self.region = {'kind': 'region', 'output': 'DP-1',
                       'x': 10, 'y': 20, 'width': 300, 'height': 200}

    def test_request_schema_accepts_complete_sources_and_optional_region(self):
        self.assertEqual(bridge.validate_request(self.request), self.request)
        for region in (True, False):
            request = sample_request()
            request['region'] = region
            self.assertEqual(bridge.validate_request(request), request)

    def test_identity_only_sources_still_require_exact_identifiers(self):
        request = sample_request()
        request.update(outputs=[{'name': 'DP-1'}], windows=[{'identifier': 'opaque'}])
        bridge.validate_request(request)
        with self.assertRaises(ValueError):
            bridge.validate_response(request, {'selections': [{'kind': 'window', 'identifier': 'DP-1'}]})

    def test_request_rejects_non_bool_flags_and_bad_source_types(self):
        mutations = [
            lambda r: r.update(multiple=1),
            lambda r: r.update(region=1),
            lambda r: r.update(region='true'),
            lambda r: r.update(types='monitor'),
            lambda r: r.update(types=['region']),
            lambda r: r.update(outputs='DP-1'),
            lambda r: r.update(windows=None),
            lambda r: r['outputs'][0].update(name=''),
            lambda r: r['outputs'][0].update(title=None),
            lambda r: r['outputs'][0].update(width=True),
            lambda r: r['outputs'][0].update(height=1440.0),
            lambda r: r['outputs'][0].update(width=0),
            lambda r: r['outputs'][0].update(description=None),
            lambda r: r['outputs'][0].update(focused=1),
            lambda r: r['outputs'].append(dict(r['outputs'][0])),
            lambda r: r['windows'][0].update(identifier=''),
            lambda r: r['windows'][0].update(app_id=None),
            lambda r: r['windows'].append(dict(r['windows'][0])),
        ]
        for mutate in mutations:
            request = sample_request()
            mutate(request)
            with self.subTest(request=request), self.assertRaises(ValueError):
                bridge.validate_request(request)

    def test_selections_enforce_source_identity_counts_and_legacy_dynamic_default(self):
        response = bridge.validate_response(self.request, {'selections': [self.window]})
        self.assertEqual(response, {'selections': [self.window], 'dynamic': False})
        for rows in ([self.monitor, self.window],
                     [{'kind': 'monitor', 'output': 'missing'}],
                     [self.window, self.window],
                     [{'kind': 'monitor', 'output': ['not-a-hash']}]):
            with self.assertRaises(ValueError):
                bridge.validate_response(self.request, {'selections': rows})
        self.request['multiple'] = True
        self.assertEqual(bridge.validate_response(self.request, {'selections': [self.monitor, self.window]}),
                         {'selections': [self.monitor, self.window], 'dynamic': False})
        for rows in ([self.window, self.window], [self.monitor, self.monitor]):
            with self.assertRaises(ValueError):
                bridge.validate_response(self.request, {'selections': rows})
        self.request['types'] = ['monitor']
        with self.assertRaises(ValueError):
            bridge.validate_response(self.request, {'selections': [self.window]})
        for response in (None, [], {}, {'selections': 'DP-1'}, {'selections': [None]}):
            with self.assertRaises(ValueError):
                bridge.validate_response(sample_request(), response)

    def test_dynamic_is_strict_and_requires_one_non_region_source(self):
        self.assertEqual(bridge.validate_response(self.request, {'selections': []}),
                         {'selections': [], 'dynamic': False})
        self.assertEqual(bridge.validate_response(self.request, {'selections': [], 'dynamic': False}),
                         {'selections': [], 'dynamic': False})
        self.assertEqual(bridge.validate_response(
            self.request, {'selections': [self.monitor], 'dynamic': True}),
            {'selections': [self.monitor], 'dynamic': True})
        self.assertEqual(bridge.validate_response(
            self.request, {'selections': [self.window], 'dynamic': True}),
            {'selections': [self.window], 'dynamic': True})
        for dynamic in (1, 0, 'true', None):
            with self.assertRaises(ValueError):
                bridge.validate_response(self.request, {'selections': [self.window], 'dynamic': dynamic})
        for selections in ([], [self.monitor, self.window]):
            request = sample_request()
            request['multiple'] = True
            with self.assertRaises(ValueError):
                bridge.validate_response(request, {'selections': selections, 'dynamic': True})
        region_request = sample_request()
        region_request['region'] = True
        with self.assertRaises(ValueError):
            bridge.validate_response(region_request, {'selections': [self.region], 'dynamic': True})

    def test_region_requires_opt_in_monitor_and_strict_local_logical_integers(self):
        self.request['region'] = True
        self.assertEqual(bridge.validate_response(self.request, {'selections': [self.region]}),
                         {'selections': [self.region], 'dynamic': False})
        duplicate_request = sample_request()
        duplicate_request['region'] = True
        duplicate_request['multiple'] = True
        with self.assertRaises(ValueError):
            bridge.validate_response(duplicate_request, {'selections': [self.region, self.region]})
        request = sample_request()
        with self.assertRaises(ValueError):
            bridge.validate_response(request, {'selections': [self.region]})
        self.request['region'] = False
        with self.assertRaises(ValueError):
            bridge.validate_response(self.request, {'selections': [self.region]})
        request = sample_request()
        request['region'] = True
        request['types'] = ['window']
        with self.assertRaises(ValueError):
            bridge.validate_response(request, {'selections': [self.region]})

        self.request['region'] = True
        bad_regions = [
            {**self.region, 'output': 'missing'},
            {**self.region, 'x': True},
            {**self.region, 'y': 1.0},
            {**self.region, 'width': 0},
            {**self.region, 'height': -1},
            {**self.region, 'x': -1},
            {key: value for key, value in self.region.items() if key != 'height'},
        ]
        for region in bad_regions:
            with self.subTest(region=region), self.assertRaises(ValueError):
                bridge.validate_response(self.request, {'selections': [region]})

        # Output dimensions are physical metadata; logical coordinates are never rescaled or bounded by them.
        self.request['outputs'][0]['width'] = 100
        self.request['outputs'][0]['height'] = 100
        logical = {**self.region, 'x': 500, 'y': 400, 'width': 800, 'height': 600}
        self.assertEqual(bridge.validate_response(self.request, {'selections': [logical]}),
                         {'selections': [logical], 'dynamic': False})


class IpcArgsTests(unittest.TestCase):
    def test_override_and_own_checkout_instance_are_used(self):
        with patch.dict(os.environ, {'HYDRA_SHARE_PICKER_CONFIG_PATH': '/tmp/isolated-shell'}):
            self.assertEqual(bridge.ipc_args(), ['qs', '-p', '/tmp/isolated-shell'])
        with patch.dict(os.environ, {}, clear=True):
            self.assertEqual(bridge.ipc_args(),
                             ['qs', '-p', str(Path(bridge.__file__).resolve().parents[2])])


class FallbackCancellationTests(unittest.TestCase):
    def test_fallback_preserves_request_and_portal_pid_without_signalling_other_processes(self):
        with tempfile.TemporaryDirectory() as temporary:
            directory = Path(temporary)
            stopped = directory / 'stopped'
            picker = directory / 'picker'
            picker.write_text(
                '#!' + sys.executable + '\n'
                'import os, signal, sys\n'
                'from pathlib import Path\n'
                'def stop(*args):\n'
                f'    Path({str(stopped)!r}).write_text("terminated")\n'
                '    sys.exit(0)\n'
                'signal.signal(signal.SIGTERM, stop)\n'
                'print(os.getpid(), sys.stdin.buffer.read().decode(), flush=True)\n'
                'signal.pause()\n')
            picker.chmod(0o700)
            other = subprocess.Popen([sys.executable, '-c', 'import time; time.sleep(30)'])
            helper = subprocess.Popen(
                [sys.executable, '-c',
                 'import signal, sys; import hydra_share_picker as bridge; '
                 'signal.signal(signal.SIGTERM, lambda *_: sys.exit(1)); '
                 f'bridge.official_picker = lambda: {str(picker)!r}; '
                 'bridge.fallback(b"request")'],
                cwd=Path(bridge.__file__).parent,
                stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
            try:
                with selectors.DefaultSelector() as ready:
                    ready.register(helper.stdout, selectors.EVENT_READ)
                    self.assertTrue(ready.select(timeout=5), 'Picker never became ready')
                self.assertEqual(helper.stdout.readline().strip(), f'{helper.pid} request')
                helper.terminate()
                helper.communicate(timeout=4)
                self.assertEqual(helper.returncode, 0)
                self.assertEqual(stopped.read_text(), 'terminated')
                self.assertIsNone(other.poll())
            finally:
                # These Popen handles are the only signal targets owned by this test.
                for process in (helper, other):
                    if process.poll() is None:
                        process.terminate()
                        try:
                            process.wait(timeout=2)
                        except subprocess.TimeoutExpired:
                            process.kill()
                            process.wait()
                helper.stdout.close()
                helper.stderr.close()


if __name__ == '__main__':
    unittest.main()
