"""Tests for bar/scripts/ai-usage.py (multi-provider AI quota collector)."""

from __future__ import annotations

import importlib.machinery
import importlib.util
import json
import os
from pathlib import Path
import tempfile
import unittest
from unittest import mock

SCRIPT = Path(__file__).resolve().parent.parent / "bar" / "scripts" / "ai-usage.py"


def _load_module():
    loader = importlib.machinery.SourceFileLoader("ai_usage", str(SCRIPT))
    spec = importlib.util.spec_from_loader("ai_usage", loader)
    mod = importlib.util.module_from_spec(spec)
    loader.exec_module(mod)
    return mod


ai = _load_module()


class ParseTests(unittest.TestCase):
    def test_claude_payload(self):
        payload = {
            "five_hour": {"utilization": 8.9, "resets_at": "2026-12-19T10:10:00.123Z"},
            "seven_day": {"utilization": 49.4, "resets_at": "2026-12-20T23:00:00Z"},
        }
        wins = ai.parse_claude_payload(payload)
        self.assertEqual(len(wins), 2)
        self.assertEqual(wins[0]["id"], "five_hour")
        self.assertEqual(wins[0]["used_percentage"], 8)
        self.assertEqual(wins[1]["id"], "seven_day")
        self.assertEqual(wins[1]["used_percentage"], 49)
        self.assertIsNotNone(wins[0]["resets_at"])
        self.assertIsNone(ai.parse_claude_payload({"error": "rate_limit"}))

    def test_claude_token_ordering(self):
        now_ms = 2_000_000_000_000
        with tempfile.TemporaryDirectory() as tmp:
            cc = Path(tmp) / "cc.json"
            oc = Path(tmp) / "oc.json"
            cc.write_text(json.dumps({"claudeAiOauth": {"accessToken": "old", "expiresAt": now_ms - 1000}}))
            oc.write_text(json.dumps({"anthropic": {"type": "oauth", "access": "fresh", "expires": now_ms + 60000}}))
            with mock.patch.dict(os.environ, {"CLAUDE_CREDS": str(cc), "OPENCODE_AUTH": str(oc)}):
                cands = ai.collect_claude_tokens(now_ms)
            self.assertEqual([c[1] for c in cands], ["fresh", "old"])

    def test_codex_payload_single_and_dual_windows(self):
        free_payload = {
            "plan_type": "free",
            "rate_limit": {
                "primary_window": {
                    "used_percent": 1,
                    "limit_window_seconds": 2592000,
                    "reset_at": 1800254566,
                },
                "secondary_window": None,
            },
        }
        plan, wins = ai.parse_codex_payload(free_payload, now=1797669845)
        self.assertEqual(plan, "free")
        self.assertEqual(len(wins), 1)
        self.assertEqual(wins[0]["label"], "Aylık")
        self.assertEqual(wins[0]["used_percentage"], 1)

        plus_payload = {
            "plan_type": "plus",
            "rate_limit": {
                "primary_window": {
                    "used_percent": 22.6,
                    "limit_window_seconds": 18000,
                    "reset_after_seconds": 3600,
                },
                "secondary_window": {
                    "used_percent": 55,
                    "limit_window_seconds": 604800,
                    "reset_at": 1798000000,
                },
            },
        }
        plan, wins = ai.parse_codex_payload(plus_payload, now=1797000000)
        self.assertEqual(plan, "plus")
        self.assertEqual([(w["label"], w["used_percentage"]) for w in wins], [("5 saatlik", 23), ("7 günlük", 55)])
        self.assertEqual(wins[0]["resets_at"], 1797003600)

    def test_copilot_payload_skips_unlimited_and_formats_detail(self):
        payload = {
            "copilot_plan": "individual",
            "quota_reset_date_utc": "2027-01-01T00:00:00.000Z",
            "quota_snapshots": {
                "chat": {"unlimited": True, "has_quota": True, "percent_remaining": 100.0},
                "completions": {"unlimited": True, "has_quota": True, "percent_remaining": 100.0},
                "premium_interactions": {
                    "unlimited": False,
                    "has_quota": True,
                    "percent_remaining": 75.0,
                    "remaining": 150,
                    "entitlement": 200,
                    "overage_count": 0,
                },
            },
        }
        plan, wins = ai.parse_copilot_payload(payload)
        self.assertEqual(plan, "individual")
        self.assertEqual(len(wins), 1)
        self.assertEqual(wins[0]["label"], "Premium")
        self.assertEqual(wins[0]["used_percentage"], 25)
        self.assertEqual(wins[0]["detail"], "150/200 kaldı")
        self.assertIsNotNone(wins[0]["resets_at"])

    def test_antigravity_payload_groups_and_epoch_sentinel(self):
        payload = {
            "command": {
                "status": "success",
                "data": {
                    "groups": [
                        {
                            "id": "partner-models",
                            "buckets": [
                                {"window": "5-hour", "remaining_fraction": 1.0, "reset_time": "1970-01-01T00:00:00Z"},
                                {"window": "weekly", "remaining_fraction": 0.78, "reset_time": "2026-12-25T00:00:00Z"},
                            ],
                        },
                        {
                            "id": "gemini-models",
                            "buckets": [
                                {"window": "5-hour", "remaining_fraction": 0.85, "reset_time": "2026-12-19T14:30:00Z"},
                                {"window": "weekly", "remaining_fraction": 0.92, "reset_time": "2026-12-24T00:00:00Z"},
                            ],
                        },
                    ]
                },
            }
        }
        _plan, wins = ai.parse_antigravity_payload(payload)
        self.assertEqual(len(wins), 4)
        # Gemini group must come first for primary bar display.
        self.assertEqual(wins[0]["label"], "Gemini · 5 saatlik")
        self.assertEqual(wins[0]["used_percentage"], 15)
        self.assertEqual(wins[1]["label"], "Gemini · 7 günlük")
        self.assertEqual(wins[1]["used_percentage"], 8)
        # Partner untouched bucket's 1970 sentinel reset becomes None.
        self.assertEqual(wins[2]["label"], "Partner · 5 saatlik")
        self.assertEqual(wins[2]["used_percentage"], 0)
        self.assertIsNone(wins[2]["resets_at"])


class CacheAndMergeTests(unittest.TestCase):
    def test_stale_preserved_per_provider_and_legacy_claude_mirror(self):
        with tempfile.TemporaryDirectory() as tmp:
            cache = Path(tmp) / "ai-usage.json"
            legacy = Path(tmp) / "claude-usage.json"

            claude_ok = {
                "id": "claude",
                "name": "Claude",
                "status": "ok",
                "stale": False,
                "captured_at": 1000,
                "plan": "",
                "hint": "",
                "windows": [
                    {"id": "five_hour", "label": "5 saatlik", "used_percentage": 12, "resets_at": 100000, "detail": ""},
                    {"id": "seven_day", "label": "7 günlük", "used_percentage": 40, "resets_at": 200000, "detail": ""},
                ],
            }
            codex_ok = {
                "id": "codex",
                "name": "Codex",
                "status": "ok",
                "stale": False,
                "captured_at": 1000,
                "plan": "free",
                "hint": "",
                "windows": [
                    {"id": "primary", "label": "Aylık", "used_percentage": 5, "resets_at": 300000, "detail": ""},
                ],
            }
            claude_err = {
                "id": "claude",
                "name": "Claude",
                "status": "error",
                "stale": False,
                "captured_at": 1200,
                "plan": "",
                "hint": "",
                "windows": [],
            }
            codex_ok2 = dict(codex_ok, captured_at=1200, windows=[
                {"id": "primary", "label": "Aylık", "used_percentage": 9, "resets_at": 300000, "detail": ""},
            ])

            with mock.patch.dict(ai.FETCHERS, {"claude": lambda now: claude_ok, "codex": lambda now: codex_ok}):
                first = ai.collect_all(["claude", "codex"], cache, legacy, ttl=150, force=False, now=1000)
            self.assertEqual(len(first["providers"]), 2)
            # Legacy claude-usage.json written for dot-panel.
            leg = json.loads(legacy.read_text())
            self.assertEqual(leg["five_hour"]["used_percentage"], 12)
            self.assertEqual(leg["seven_day"]["used_percentage"], 40)

            # Within TTL: fetchers must not be invoked.
            boom = mock.Mock(side_effect=AssertionError("should use cache"))
            with mock.patch.dict(ai.FETCHERS, {"claude": boom, "codex": boom}):
                cached = ai.collect_all(["claude", "codex"], cache, legacy, ttl=150, force=False, now=1050)
            self.assertEqual(cached["providers"][0]["windows"][0]["used_percentage"], 12)

            # Past TTL: Claude errors (keeps stale 12%), Codex updates fresh to 9%.
            with mock.patch.dict(ai.FETCHERS, {"claude": lambda now: claude_err, "codex": lambda now: codex_ok2}):
                second = ai.collect_all(["claude", "codex"], cache, legacy, ttl=150, force=False, now=1200)
            by_id = {p["id"]: p for p in second["providers"]}
            self.assertTrue(by_id["claude"]["stale"])
            self.assertEqual(by_id["claude"]["windows"][0]["used_percentage"], 12)
            self.assertFalse(by_id["codex"]["stale"])
            self.assertEqual(by_id["codex"]["windows"][0]["used_percentage"], 9)


if __name__ == "__main__":
    unittest.main()
