import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import umbriel_devices


PROC_FIXTURE = '''I: Bus=0019 Vendor=0000 Product=0001 Version=0000
N: Name="Power Button"
P: Phys=PNP0C0C/button/input0
S: Sysfs=/devices/platform/PNP0C0C:00/input/input0
H: Handlers=kbd event0
B: PROP=0
B: EV=3
B: KEY=8000 10000000000000 0

I: Bus=0003 Vendor=046d Product=c52b Version=0111
N: Name="Logitech USB Receiver"
P: Phys=usb-0000:00:14.0-1/input0
S: Sysfs=/devices/usb/input/input1
H: Handlers=sysrq kbd leds event1
B: PROP=0
B: EV=120013
B: KEY=100000000000007 ff9f207ac14057ff febeffdfffefffff fffffffffffffffe
B: REL=0

I: Bus=0003 Vendor=046d Product=c52b Version=0111
N: Name="Logitech USB Receiver"
P: Phys=usb-0000:00:14.0-1/input1
S: Sysfs=/devices/usb/input/input2
H: Handlers=mouse0 event2
B: PROP=0
B: EV=17
B: KEY=ffff0000 0 0 0 0
B: REL=1943

I: Bus=0018 Vendor=04f3 Product=3132 Version=0100
N: Name="ELAN Touchpad"
P: Phys=i2c-ELAN0001:00
S: Sysfs=/devices/i2c/input/input3
H: Handlers=mouse0 event3
B: PROP=5
B: EV=1b
B: KEY=e520 10000 0 0 0 0
B: ABS=260800011000003

I: Bus=0019 Vendor=0000 Product=0005 Version=0000
N: Name="Video Bus"
P: Phys=LNXVIDEO/video/input0
S: Sysfs=/devices/platform/video/input/input4
H: Handlers=event4
B: PROP=0
B: EV=3
B: KEY=3e000b00000000 0 0 0 0 0 0
'''


class UmbrielDevicesTests(unittest.TestCase):
    def test_proc_parser_handles_quotes_and_handles_missing_event(self):
        entries = umbriel_devices.parse_proc_devices(PROC_FIXTURE)
        self.assertEqual(len(entries), 5)
        self.assertEqual(entries[0]['name'], 'Power Button')
        self.assertEqual(entries[0]['event'], 'event0')
        self.assertEqual(entries[1]['handlers'], ['sysrq', 'kbd', 'leds', 'event1'])
        self.assertEqual(entries[1]['vendor'], '046d')
        self.assertEqual(entries[3]['name'], 'ELAN Touchpad')

    def test_proc_fallback_inventory_merges_combo_receiver_and_skips_noise(self):
        with tempfile.TemporaryDirectory() as temp_dir:
            root = Path(temp_dir)
            proc = root / 'proc/bus/input/devices'
            proc.parent.mkdir(parents=True)
            proc.write_text(PROC_FIXTURE, encoding='utf-8')
            devices = umbriel_devices.collect(root=root, udev_lookup=lambda _path: None)
        names = [device['name'] for device in devices]
        self.assertEqual(names, ['ELAN Touchpad', 'Logitech USB Receiver'])
        touchpad = devices[0]
        self.assertEqual(touchpad['type'], 'touchpad')
        self.assertEqual(touchpad['types'], ['touchpad'])
        self.assertEqual(touchpad['path'], '/dev/input/event3')
        receiver = devices[1]
        self.assertEqual(receiver['types'], ['mouse', 'keyboard'])
        self.assertEqual(receiver['type'], 'mouse')
        self.assertEqual(receiver['paths'], ['/dev/input/event1', '/dev/input/event2'])
        self.assertNotIn('Power Button', names)
        self.assertNotIn('Video Bus', names)

    def test_udev_classes_use_exact_libinput_names_and_skip_joysticks(self):
        props = {
            'ID_INPUT': '1',
            'ID_INPUT_TOUCHPAD': '1',
            'ID_INPUT_MOUSE': '1',
        }
        self.assertEqual(umbriel_devices.classes_from_udev(props), ['touchpad', 'mouse'])
        self.assertEqual(umbriel_devices.classes_from_udev({
            'ID_INPUT': '1', 'ID_INPUT_JOYSTICK': '1'
        }), [])
        self.assertEqual(umbriel_devices.classes_from_udev({
            'ID_INPUT': '1', 'ID_INPUT_KEYBOARD': '1'
        }), ['keyboard'])

    def test_collect_uses_sysfs_name_and_udev_without_root(self):
        with tempfile.TemporaryDirectory() as temp_dir:
            root = Path(temp_dir)
            event = root / 'dev/input/event7'
            event.parent.mkdir(parents=True)
            event.write_text('', encoding='utf-8')
            name_path = root / 'sys/class/input/event7/device/name'
            name_path.parent.mkdir(parents=True)
            name_path.write_text('Acme Split Keyboard\n', encoding='utf-8')
            lookups = {
                event: {
                    'ID_INPUT': '1',
                    'ID_INPUT_KEYBOARD': '1',
                    'ID_BUS': 'usb',
                    'ID_VENDOR_ID': '1234',
                    'ID_MODEL_ID': '5678',
                }
            }
            devices = umbriel_devices.collect(
                root=root,
                udev_lookup=lambda path: lookups.get(path),
                proc_path=root / 'proc/missing'
            )
        self.assertEqual(devices, [{
            'name': 'Acme Split Keyboard',
            'type': 'keyboard',
            'types': ['keyboard'],
            'path': '/dev/input/event7',
            'paths': ['/dev/input/event7'],
            'handlers': [],
            'vendor': '1234',
            'product': '5678',
            'bus': 'usb',
        }])

    def test_empty_inventory_is_valid_json_payload(self):
        with tempfile.TemporaryDirectory() as temp_dir:
            root = Path(temp_dir)
            devices = umbriel_devices.collect(root=root, udev_lookup=lambda _path: None)
        self.assertEqual(devices, [])


if __name__ == '__main__':
    unittest.main()
