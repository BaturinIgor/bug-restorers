#!/usr/bin/env python3
"""Offline tests of the version guard in asc.py (no network, no keys):  python3 tools/ci/test_asc_version.py"""
import os, sys, unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import asc


class VersionGuard(unittest.TestCase):
    LIVE_110 = [("1.1.0", "READY_FOR_SALE"), ("1.0.1", "REPLACED_WITH_NEW_VERSION"), ("1.0.0", "REPLACED_WITH_NEW_VERSION")]

    def test_tuple(self):
        self.assertEqual(asc.version_tuple("1.2"), (1, 2, 0))
        self.assertEqual(asc.version_tuple(" 1.10.3 "), (1, 10, 3))
        self.assertGreater(asc.version_tuple("1.10.0"), asc.version_tuple("1.9.9"))   # numbers, not strings
        for bad in ["", "1.2.0.1", "1.x", "v1.2", "1..2"]:
            with self.assertRaises(ValueError):
                asc.version_tuple(bad)

    def test_same_or_lower_than_live_fails(self):
        self.assertFalse(asc.version_verdict("1.1.0", self.LIVE_110)[0])
        self.assertFalse(asc.version_verdict("1.1", self.LIVE_110)[0])
        self.assertFalse(asc.version_verdict("1.0.9", self.LIVE_110)[0])

    def test_higher_than_live_passes(self):
        self.assertTrue(asc.version_verdict("1.1.1", self.LIVE_110)[0])
        self.assertTrue(asc.version_verdict("1.2.0", self.LIVE_110)[0])

    def test_new_state_names_and_pending_release_count_as_released(self):
        self.assertFalse(asc.version_verdict("1.2.0", [("1.2.0", "READY_FOR_DISTRIBUTION")])[0])
        self.assertFalse(asc.version_verdict("1.2.0", [("1.2.0", "PENDING_DEVELOPER_RELEASE"), ("1.1.0", "READY_FOR_SALE")])[0])

    def test_editable_version_does_not_block(self):
        rows = self.LIVE_110 + [("1.2.0", "PREPARE_FOR_SUBMISSION")]
        self.assertTrue(asc.version_verdict("1.2.0", rows)[0])
        self.assertTrue(asc.version_verdict("1.2.0", [("1.2.0", "WAITING_FOR_REVIEW")] + self.LIVE_110)[0])

    def test_nothing_released_yet(self):
        self.assertTrue(asc.version_verdict("1.0.0", [])[0])
        self.assertTrue(asc.version_verdict("1.0.0", [("1.0.0", "PREPARE_FOR_SUBMISSION")])[0])


if __name__ == "__main__":
    unittest.main()
