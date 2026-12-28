import gzip
import unittest

import gki_policy as gki


class PolicyTests(unittest.TestCase):
    def setUp(self):
        cert, access, protected = gki.policy()
        self.parts = [cert, gki.table(access), gki.table(protected)]
        config = (gki.HERE / 'stock.config').read_bytes()
        self.header = bytes(56) + b'ARMdIKCFG_ST' + gzip.compress(config) + b'IKCFG_ED'

    def test_policy_is_not_a_boot_or_signature_verdict(self):
        result = gki.audit(self.header + b''.join(self.parts))
        self.assertTrue(result['policy_match'])
        self.assertFalse(result['module_signatures_verified'] or result['flash_approved'])

    def test_each_input_is_required(self):
        for i, key in enumerate(('stock_module_certificate', 'access_table', 'protected_table')):
            with self.subTest(key=key):
                result = gki.audit(self.header + b''.join(self.parts[:i] + self.parts[i+1:]))
                self.assertFalse(result['policy_match'] or result['checks'][key])
                if i:
                    self.assertFalse(result['checks']['rfkill_policy'])


if __name__ == '__main__':
    unittest.main()
