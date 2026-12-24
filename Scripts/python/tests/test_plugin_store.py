import json
from pathlib import Path
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import plugin_store as store


class PluginStoreTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.dest = Path(tmp.name) / 'a1b2c3:clock'
        self.stage = Path(tmp.name) / 'staging' / 'clock'
        self.stage.mkdir(parents=True)
        self.dest.mkdir()
        (self.dest / 'obsolete.qml').write_text('previous')
        (self.dest / 'settings.json').write_text('{"custom":true}')
        (self.stage / 'settings.json').write_text('{}')
        (self.stage / 'Main.qml').write_text('import QtQuick\nItem {}')
        self.manifest = dict(id='clock', version='2.0.0', author='Hydra', name='Clock',
                             description='Clock', entryPoints={'main': 'Main.qml'})
        self.write_manifest()

    def write_manifest(self, **changes):
        (self.stage / 'manifest.json').write_text(json.dumps(self.manifest | changes))

    def update(self, accept):
        store.publish(self.stage, self.dest, 'clock', '2.0.0', True, accept)

    def previous_intact(self):
        self.assertEqual((self.dest / 'obsolete.qml').read_text(), 'previous')
        self.assertFalse((self.dest / 'Main.qml').exists())
        self.assertEqual((self.dest / 'settings.json').read_text(), '{"custom":true}')

    def test_exchange_removes_stale_files_but_keeps_user_settings(self):
        self.update(lambda manifest: manifest == self.manifest)
        self.assertTrue((self.dest / 'Main.qml').is_file())
        self.assertFalse((self.dest / 'obsolete.qml').exists())
        self.assertEqual((self.dest / 'settings.json').read_text(), '{"custom":true}')

    def test_rejected_activation_restores_entire_old_directory(self):
        def reject(manifest):
            self.assertTrue((self.dest / 'Main.qml').is_file())
            (self.dest / 'settings.json').write_text('{}')
            return False

        with self.assertRaisesRegex(ValueError, 'activation rejected'):
            self.update(reject)
        self.previous_intact()

    def test_invalid_manifest_never_replaces_installed_copy(self):
        for changes in ({'id': 'other'}, {'version': '3.0.0'}, {'entryPoints': {}},
                        {'entryPoints': {'main': 'missing.qml'}}, {'entryPoints': {'main': '../Main.qml'}}):
            with self.subTest(changes=changes):
                self.write_manifest(**changes)
                with self.assertRaises(ValueError):
                    self.update(self.fail)
                self.previous_intact()

    def test_symlink_and_invalid_json_are_rejected_before_exchange(self):
        (self.stage / 'manifest.json').write_text('{')
        with self.assertRaises(ValueError):
            self.update(self.fail)
        self.write_manifest()
        (self.stage / 'link').symlink_to(self.dest / 'settings.json')
        with self.assertRaises(ValueError):
            self.update(self.fail)
        self.previous_intact()

    def test_new_install_never_overwrites_an_existing_folder(self):
        with self.assertRaises(ValueError):
            store.publish(self.stage, self.dest, 'clock', '', False, self.fail)
        self.previous_intact()
        fresh = self.dest.with_name('clock')
        store.publish(self.stage, fresh, 'clock', '', False, lambda manifest: True)
        self.assertTrue((fresh / 'Main.qml').is_file())
        self.assertFalse((fresh / 'settings.json').exists())

    def test_invalid_sources_and_ids_stop_before_checkout(self):
        for url in ('file:///tmp/catalog', 'http://example.org/plugins', 'https://example.org/../plugins',
                    'https://example.org/bad name', 'https://user@example.org/repo'):
            with self.subTest(url=url), self.assertRaisesRegex(ValueError, 'HTTPS'):
                store.checkout(url, self.stage)
        for plugin in ('', '../clock', 'a/b', '--option', 'bad name'):
            with self.subTest(plugin=plugin), self.assertRaisesRegex(ValueError, 'plugin ID'):
                store.checkout('https://example.org/plugins', self.stage, plugin)
