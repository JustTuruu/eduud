# -*- coding: utf-8 -*-
"""dora.py-ийн энгийн нэгж тест (stdlib unittest)."""
import os
import sys
import unittest
from datetime import datetime, timedelta, timezone

import importlib.util

# `dora/` хавтас ба `dora.py` модулийн нэр давхцахаас сэргийлж файлаас шууд ачаална
_spec = importlib.util.spec_from_file_location(
    "dora_mod", os.path.join(os.path.dirname(os.path.abspath(__file__)), "dora.py"))
dora = importlib.util.module_from_spec(_spec)
sys.modules["dora_mod"] = dora
_spec.loader.exec_module(dora)

T0 = datetime(2026, 11, 1, 9, 0, tzinfo=timezone.utc)


def mk(i, subj, mins=0):
    return dora.Deploy(f"c{i}", T0 + timedelta(hours=i, minutes=mins), subj, 0.5)


class TestClassify(unittest.TestCase):
    def test_df(self):
        self.assertEqual(dora.classify_df(2), "Elite")
        self.assertEqual(dora.classify_df(0.2), "High")
        self.assertEqual(dora.classify_df(0.05), "Medium")
        self.assertEqual(dora.classify_df(0.01), "Low")

    def test_lead(self):
        self.assertEqual(dora.classify_lead(0.5), "Elite")
        self.assertEqual(dora.classify_lead(24), "High")
        self.assertEqual(dora.classify_lead(1000), "Medium")
        self.assertEqual(dora.classify_lead(5000), "Low")
        self.assertEqual(dora.classify_lead(None), dora.NA)

    def test_cfr(self):
        self.assertEqual(dora.classify_cfr(15), "Elite")
        self.assertEqual(dora.classify_cfr(20), "High")
        self.assertEqual(dora.classify_cfr(40), "Medium")
        self.assertEqual(dora.classify_cfr(50), "Low")

    def test_restore(self):
        self.assertEqual(dora.classify_restore(0.5), "Elite")
        self.assertEqual(dora.classify_restore(5), "High")
        self.assertEqual(dora.classify_restore(100), "Medium")
        self.assertEqual(dora.classify_restore(500), "Low")


class TestFixMatching(unittest.TestCase):
    def test_fix_marks_previous_deploy(self):
        ds = [mk(0, "feat: a"), mk(1, "feat: b"), mk(2, "fix: b эвдэрсэн")]
        dora.match_failures(ds)
        self.assertFalse(ds[0].failed)
        self.assertTrue(ds[1].failed)
        self.assertFalse(ds[2].failed)
        self.assertEqual(ds[1].fixed_by, "c2")
        self.assertAlmostEqual(ds[1].restore_h, 1.0)

    def test_consecutive_fixes_count_once(self):
        ds = [mk(0, "feat: a"), mk(1, "fix: x"), mk(2, "Засвар: y")]
        dora.match_failures(ds)
        self.assertEqual(sum(d.failed for d in ds), 1)
        self.assertEqual(ds[0].fixed_by, "c1")

    def test_revert_matches_subject(self):
        ds = [mk(0, "feat: a"), mk(1, "feat: b"), mk(2, "feat: c"), mk(3, 'Revert "feat: a"')]
        dora.match_failures(ds)
        self.assertTrue(ds[0].failed)
        self.assertFalse(ds[2].failed)

    def test_mongolian_pattern(self):
        self.assertTrue(dora.FIX_PATTERN.search("UI шалгалтаар олдсон засварууд"))
        self.assertFalse(dora.FIX_PATTERN.search("Шинэ хуудас нэмэв"))

    def test_cfr_compute(self):
        ds = [mk(0, "a"), mk(1, "b"), mk(2, "fix: b"), mk(3, "c")]
        dora.match_failures(ds)
        m = dora.compute(ds)
        self.assertAlmostEqual(m["cfr"], 25.0)


if __name__ == "__main__":
    unittest.main()
