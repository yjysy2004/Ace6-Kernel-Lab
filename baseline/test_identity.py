import json
import unittest

from features import IDENTITY, HERE


class IdentityTests(unittest.TestCase):
    def test_stock_identity_matches_reference_image(self):
        self.assertEqual(IDENTITY['release'], '6.6.118' + IDENTITY['localversion'])
        self.assertEqual(IDENTITY['uts_version'], '#1 SMP PREEMPT ' + IDENTITY['build_timestamp'])
        reference = json.loads((HERE / 'plq110-kmi.json').read_text())
        self.assertEqual(IDENTITY['stock_kernel_image_sha256'], reference['stock_image_sha256'])

    def test_manager_name_fits_kernel_full_version_buffer(self):
        finasu = json.loads((HERE / 'upstream.lock.json').read_text())['finasu']
        full = ('v' + finasu['tag'][1:] + '-' + finasu['ref'][:8] + '@'
                + IDENTITY['manager_name'] + '-' + IDENTITY['brand_prefix'] + '-daily-root-4k')
        self.assertLess(len(full.encode('utf-8')), 64)


if __name__ == '__main__':
    unittest.main()
