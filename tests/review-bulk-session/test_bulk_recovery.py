#!/usr/bin/env python3
"""Terminus bulk-session recovery tests; source-level only.

A force-quit leaves Documents/bulk_session.open behind. The next app launch
used to refuse Terminus until a reboot. The bulk start now restores the two
host_statistics64 output pointers before its first prime, so a same-boot
leftover lease can be cleared and the chain can run again. Graceful exits also
shut Terminus down even when the local g_kexploit_done flag was already
cleared.
"""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
CY = ROOT / "Cyanide"


def body(text, signature, end="\n}\n"):
    start = text.index("\n" + signature)
    return text[start:text.index(end, start) + len(end)]


class BulkRecoveryTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.backend = (CY / "kexploit/terminus_backend.m").read_text()
        cls.krw = (CY / "terminus/sources/krw/krw.m").read_text()
        cls.settings = (CY / "SettingsViewController.m").read_text()

    def test_leftover_lease_can_be_recovered_same_boot(self):
        admit = body(self.backend, "static bool TerminusBulkSessionAdmit(bool canRecover, NSString **error)")
        self.assertIn("if (!canRecover) {", admit)
        self.assertIn("clearing this boot's leftover bulk-session lease", admit)
        self.assertIn("removeItemAtPath:path error:&removeError", admit)
        start = body(self.backend, "int terminus_backend_start(void)")
        self.assertIn("TerminusBulkSessionAdmit(true, &admitError)", start)

    def test_bulk_begin_restores_output_pointers_before_prime(self):
        begin = body(self.krw, "- (BOOL)beginBulkReadSessionWithError:(NSError **)error {")
        restore = begin.index("bootstrapWrite64AtAddress:control + 0x18")
        restore_ack = begin.index("bootstrapWrite64AtAddress:ackControl + 0x18")
        prime = begin.index("HostStatisticsCacheCopy(")
        self.assertLess(restore, prime)
        self.assertLess(restore_ack, prime)
        self.assertIn("value:originalData", begin[restore:prime])
        self.assertIn("value:ackOriginalData", begin[restore_ack:prime])
        self.assertIn("bulk pre-prime output pointer restore failed", begin)

    def test_termination_always_closes_an_active_terminus_backend(self):
        inner = body(self.settings, "static void settings_terminal_kexploit_cleanup_sync_internal(const char *reason)")
        self.assertIn("if (!g_kexploit_done && !terminus_backend_is_active())", inner)
        self.assertIn("no local KRW or Terminus session", inner)
        outer = body(self.settings, "void settings_best_effort_termination_cleanup(const char *reason)")
        self.assertIn("!pm_fastkill_warm_session_exists() && !terminus_backend_is_active()", outer)


if __name__ == "__main__":
    unittest.main()
