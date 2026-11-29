import base64
import os
from pathlib import Path
import subprocess
import tempfile
import unittest


class StageCarPlayIdentityTests(unittest.TestCase):
    def stage(self, destination, **values):
        env = {k: v for k, v in os.environ.items() if not k.startswith('BAGUETTE_CARPLAY_')}
        return subprocess.run(
            ['python3', str(Path(__file__).with_name('stage-carplay-identity.py')),
             '--destination', str(destination)], env=env | values, capture_output=True)

    def test_should_bundle_the_provided_identity_without_printing_its_bytes(self):
        with tempfile.TemporaryDirectory() as root:
            source, target = Path(root) / 'source', Path(root) / 'target'
            source.mkdir()
            for name in ('identity.pk8', 'certificate.p7b'):
                (source / name).write_bytes(b'private-test-material')
            result = self.stage(target, BAGUETTE_CARPLAY_BUNDLE_IDENTITY_DIR=str(source))
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual((target / 'identity.pk8').read_bytes(), b'private-test-material')
            self.assertEqual((target / 'certificate.p7b').read_bytes(), b'private-test-material')
            self.assertNotIn(b'private-test-material', result.stdout + result.stderr)

    def test_should_bundle_the_identity_provided_by_the_release_environment(self):
        with tempfile.TemporaryDirectory() as root:
            value = base64.b64encode(b'release-test-material').decode()
            result = self.stage(root, BAGUETTE_CARPLAY_IDENTITY_PK8_BASE64=value,
                                BAGUETTE_CARPLAY_CERTIFICATE_P7B_BASE64=value)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual((Path(root) / 'identity.pk8').read_bytes(), b'release-test-material')

    def test_should_leave_an_existing_bundle_unchanged_when_the_identity_is_incomplete(self):
        with tempfile.TemporaryDirectory() as root:
            target = Path(root)
            (target / 'identity.pk8').write_bytes(b'original')
            result = self.stage(target, BAGUETTE_CARPLAY_IDENTITY_PK8_BASE64='YQ==')
            self.assertNotEqual(result.returncode, 0)
            self.assertEqual((target / 'identity.pk8').read_bytes(), b'original')

    def test_should_build_without_an_identity_when_none_is_provided(self):
        with tempfile.TemporaryDirectory() as root:
            self.assertEqual(self.stage(root).returncode, 0)
            self.assertEqual(list(Path(root).iterdir()), [])


if __name__ == '__main__':
    unittest.main()
