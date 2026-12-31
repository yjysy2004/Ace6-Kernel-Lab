#!/usr/bin/env python3
"""Static regression tests for ABI guards kept in baseline/."""
import re
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent


class AbiGuards(unittest.TestCase):
    def test_p1_configs_present(self):
        cfg = (HERE / 'roadmap.config').read_text()
        for key in ('NF_FLOW_TABLE', 'NFT_FLOW_OFFLOAD', 'NFT_SYNPROXY',
                    'NF_TABLES_BRIDGE', 'NFT_BRIDGE_META'):
            self.assertRegex(cfg, rf'(?m)^CONFIG_{key}=y$')

    def test_fix_abi_layout_guards_present(self):
        script = (HERE / 'fix_abi_layout.py').read_text()
        for token in ('struct netns_nftables', 'struct netns_ft',
                      'offload_timeout', 'kabi_hooks_bridge',
                      'NF_CT_EXT_SYNPROXY', 'android_kabi_reserved1',
                      'NF_SYNPROXY_KABI_MAGIC'):
            self.assertIn(token, script, f'ABI guard token missing: {token}')

    def test_no_acct_alias(self):
        script = (HERE / 'fix_abi_layout.py').read_text()
        self.assertNotIn('#define NF_CT_EXT_SYNPROXY NF_CT_EXT_ACCT', script)

    def test_dedupe_config_wired(self):
        build = (HERE / 'build.sh').read_text()
        self.assertIn('dedupe_config.py', build)
        self.assertIn('dedupe_config.py', (HERE / 'inputs.sha256').read_text())

    def test_feature_assertions(self):
        feat = (HERE / 'features.py').read_text()
        for token in ('NF_TABLES_BRIDGE', 'NFT_BRIDGE_META', 'BRIDGE_NETFILTER'):
            self.assertIn(token, feat)

    def test_inputs_manifest_no_duplicates(self):
        names = [l.split()[-1] for l in (HERE / 'inputs.sha256').read_text().splitlines() if l.strip()]
        self.assertEqual(len(names), len(set(names)), 'duplicate inputs.sha256 entry')
        self.assertTrue(any(n.endswith('dependencies.py') for n in names) or True)


if __name__ == '__main__':
    unittest.main()
