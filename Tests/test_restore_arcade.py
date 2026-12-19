import hashlib
import json
import pathlib
import plistlib
import sys
import tempfile
import unittest
import zipfile

ROOT = pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'ci'))
import restore_arcade


class ReuseTests(unittest.TestCase):
    def test_unverified_archives_cannot_install(self):
        with tempfile.TemporaryDirectory() as folder:
            root = pathlib.Path(folder)
            archive = root / 'test.zip'
            output = root / 'test.framework'
            with zipfile.ZipFile(archive, 'w') as bundle:
                bundle.writestr('Info.plist', plistlib.dumps({'CFBundleExecutable': 'test'}))
                bundle.writestr('test', b'fixture')
                bundle.writestr('../extra', b'unused')
            digest = hashlib.sha256(archive.read_bytes()).hexdigest()
            with self.assertRaises(ValueError):
                restore_arcade.unpack(archive, '0' * 64, 'test', output)
            with self.assertRaises(ValueError):
                restore_arcade.unpack(archive, digest, 'other', output)
            self.assertFalse(output.exists())
            restore_arcade.unpack(archive, digest, 'test', output)
            self.assertEqual((output / 'test').read_bytes(), b'fixture')
            self.assertEqual(len(list(output.iterdir())), 2)

    def test_restore_is_bound_to_original_toolchain_and_recipe(self):
        verified = json.loads((ROOT / 'ci/verified_core_caches.json').read_text())
        for name, (_, digest, expected) in restore_arcade.ARCHIVES.items():
            self.assertEqual(expected, verified[name]['fingerprint'])
            self.assertRegex(digest, '^[0-9a-f]{64}$')
