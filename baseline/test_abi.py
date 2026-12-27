#!/usr/bin/env python3
from check_abi import load, report
import unittest

HOOK = '__tracepoint_android_vh_mm_get_zone_mark'


class AuditTests(unittest.TestCase):
    def setUp(self):
        self.stock = load('stock-exports.tsv')

    def test_stock_never_preapproves_flashing(self):
        r = report(self.stock)
        self.assertTrue(r['early_match'] and r['stock_match'])
        self.assertFalse(r['flash_approved'])

    def test_shared_recovery_regression(self):
        self.assertEqual(self.stock.pop(HOOK), 0xb74f2db0)
        r = report(self.stock)
        self.assertEqual(r['normal_early']['missing'], [])
        for path in ['stock_rec','aera_rec','vendor_boot','vendor_dlkm']:
            self.assertEqual(r[path]['missing'], [HOOK])
        self.assertFalse(r['early_match'])

    def test_wrong_crc_is_not_compatible(self):
        self.stock[HOOK] ^= 1
        r = report(self.stock)
        for path in ['stock_rec','aera_rec']:
            self.assertIn(HOOK, r[path]['changed'])
        self.assertFalse(r['early_match'])

    def test_unscanned_symbol_still_blocks_full_gate(self):
        self.stock.pop('vendor_data_pad')
        r = report(self.stock)
        self.assertTrue(r['early_match'])
        self.assertFalse(r['stock_match'] or r['flash_approved'])
        self.assertEqual(r['stock']['missing'], ['vendor_data_pad'])

    def test_distinct_recovery_paths(self):
        common=load('recovery-list.tsv')
        oem=load('stock-rec.tsv'); aera=load('aera-rec.tsv')
        for name, mine, other, othername in [('stock_rec',oem,aera,'aera_rec'), ('aera_rec',aera,oem,'stock_rec')]:
            only=sorted(mine.keys()-other.keys()-common.keys())[0]
            r=report({k:v for k,v in self.stock.items() if k!=only})
            self.assertEqual(r[name]['missing'], [only])
            self.assertEqual(r[othername]['missing'], [])


if __name__=='__main__': unittest.main()
