#!/usr/bin/env python3
"""Offline: no download, branch change, repository write, or kernel build."""
import json
from pathlib import Path
import subprocess
import unittest
from unittest.mock import patch
import upstream as u


class ReviewTests(unittest.TestCase):
    def setUp(self):
        self.lock = json.loads((u.HERE/u.LOCK).read_text())
        u.validate(self.lock)
        self.new = dict(ref='a'*40, tag='v99.0.0', uapi=7, version_code=99999,
                        apk='FinaSU_v99.0.0_99999-release.apk', sha256='a'*64)

    def applicable(self, text):
        self.assertIn('--- a/baseline/upstream.lock.json', text)
        subprocess.run(['git','apply','--check','--whitespace=nowarn','-'], cwd=u.HERE.parent,
                       input=text, text=True, check=True)

    def test_oneplus(self):
        def fake(url, limit, file):
            Path(file).write_bytes(b'\x1f\x8bexample')
        with patch.object(u, 'fetch', side_effect=fake):
            self.applicable(u.candidate(self.lock, 'oneplus', {'ref': 'd'*40}))

    def test_fengchi(self):
        data = (u.HERE/u.PATCH).read_bytes() + b'\n'
        with patch.object(u, 'fetch', return_value=data):
            text = u.candidate(self.lock, 'fengchi', dict(ref='b'*40, blob=u.blob(data)))
            self.assertIn('--- a/baseline/inputs.sha256', text)
            self.applicable(text)
            with self.assertRaisesRegex(ValueError, 'blob mismatch'):
                u.candidate(self.lock, 'fengchi', dict(ref='b'*40, blob='c'*40))

    def test_finasu(self):
        with patch.object(u, 'verify_apk', return_value=900) as verify:
            text = u.candidate(self.lock, 'finasu', self.new)
            self.applicable(text)
            self.assertIn('"signer_size": 900', text)
            verify.assert_called_once_with(self.new, self.lock['finasu']['signer_sha256'])

    def test_finasu_rejects_rollback_retag_and_uapi_jump(self):
        for change in ({'tag': 'v1.0.0'}, {'tag': self.lock['finasu']['tag']}, {'uapi': 8}):
            with self.subTest(change=change), self.assertRaises(ValueError):
                u.candidate(self.lock, 'finasu', self.new | change)

    def test_reject_changed_signer(self):
        data = b'example only'
        def fake(url, limit, file):
            Path(file).write_bytes(data)
        with patch.object(u, 'fetch', side_effect=fake), patch('shutil.which', return_value='apksigner'), \
             patch('subprocess.check_output', return_value='Signer #1 certificate SHA-256 digest: '+'0'*64), \
             self.assertRaisesRegex(ValueError, 'Signer changed'):
            u.verify_apk(self.new | dict(sha256=u.hashlib.sha256(data).hexdigest()), 'f'*64)

    def test_ack_is_manual(self):
        with self.assertRaises(ValueError):
            u.candidate(self.lock, 'ack', {'ref': 'c'*40})


if __name__ == '__main__':
    unittest.main()
