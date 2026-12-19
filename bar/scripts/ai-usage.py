#!/usr/bin/env python3
"""Query AI provider usage quotas, merge with a per-provider cache, and print JSON.

Supported providers:
  - claude:      Anthropic OAuth usage API (~/.claude/.credentials.json, OpenCode auth)
  - codex:       OpenAI ChatGPT/Codex usage API (~/.codex/auth.json, optional codexbar fallback)
  - copilot:     GitHub Copilot quota via `gh api /copilot_internal/user`
  - antigravity: Google Antigravity CLI via `agy usage --json`

Each provider is cached independently so a temporary 429 or timeout on one
provider keeps its last known numbers (marked stale) without hiding the others.
Claude's data is also mirrored to the legacy claude-usage.json cache used by
dot-panel.

Env:
  CACHE_FILE        cache path (default $XDG_CACHE_HOME/dwl-bar/ai-usage.json)
  CLAUDE_CACHE_FILE legacy Claude mirror (default <cache_dir>/claude-usage.json; "" disables)
  AI_USAGE_TTL      per-provider cache TTL in seconds (default 150)
  AI_USAGE_PROVIDERS comma-separated provider list (default claude,codex,copilot,antigravity)
  CLAUDE_CREDS      override ~/.claude/.credentials.json
  OPENCODE_AUTH     override $XDG_DATA_HOME/opencode/auth.json
  CODEX_AUTH        override ~/.codex/auth.json
"""

from __future__ import annotations

import argparse
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timezone
import json
import math
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import time
import urllib.error
import urllib.request

DEFAULT_PROVIDERS = ("claude", "codex", "copilot", "antigravity")
DEFAULT_TTL = 150
HTTP_TIMEOUT = 10
CMD_TIMEOUT = 12


def _env_with_local_bin() -> dict[str, str]:
    """SDDM sessions omit ~/.local/bin from PATH; make sure tools there are found."""
    env = dict(os.environ)
    local_bin = str(Path.home() / ".local" / "bin")
    path_parts = env.get("PATH", "").split(os.pathsep) if env.get("PATH") else []
    if local_bin not in path_parts:
        env["PATH"] = local_bin + (os.pathsep + env["PATH"] if env.get("PATH") else "")
    return env


def find_bin(name: str) -> str | None:
    env = _env_with_local_bin()
    return shutil.which(name, path=env.get("PATH"))


def clamp_pct(val: float | int) -> int:
    return max(0, min(100, int(val)))


def parse_iso_epoch(raw: object) -> int | None:
    """Parse an ISO-8601 timestamp or numeric epoch into whole UTC seconds."""
    if raw is None or isinstance(raw, bool):
        return None
    if isinstance(raw, (int, float)):
        sec = int(raw / 1000) if raw > 10_000_000_000 else int(raw)
        return sec if sec > 86400 else None
    if not isinstance(raw, str):
        return None
    s = raw.strip()
    if not s:
        return None
    if s.isdigit():
        return parse_iso_epoch(int(s))
    # Date-only string like "2027-01-01" -> UTC midnight.
    if re.fullmatch(r"\d{4}-\d{2}-\d{2}", s):
        s = s + "T00:00:00+00:00"
    elif s.endswith("Z"):
        s = s[:-1] + "+00:00"
    try:
        dt = datetime.fromisoformat(s)
    except ValueError:
        # Fallback for timestamps with >6 fractional second digits.
        cleaned = re.sub(r"\.\d+", "", s)
        try:
            dt = datetime.fromisoformat(cleaned)
        except ValueError:
            return None
    if dt.tzinfo is None:
        dt = dt.replace(tzinfo=timezone.utc)
    sec = int(dt.timestamp())
    return sec if sec > 86400 else None


def read_json(path: Path) -> object | None:
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        return None


def write_json_atomic(path: Path, data: object) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_name(f".{path.name}.tmp.{os.getpid()}")
    tmp.write_text(json.dumps(data, ensure_ascii=False, indent=2), encoding="utf-8")
    os.replace(tmp, path)


def http_get_json(url: str, headers: dict[str, str], timeout: int = HTTP_TIMEOUT) -> tuple[int, object | None]:
    req = urllib.request.Request(url, headers=headers, method="GET")
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            body = resp.read().decode("utf-8", errors="replace")
            return resp.status, json.loads(body)
    except urllib.error.HTTPError as err:
        return err.code, None
    except (urllib.error.URLError, TimeoutError, OSError, json.JSONDecodeError):
        return 0, None


def format_window_seconds(seconds: int | float | None) -> str:
    if not seconds or seconds <= 0:
        return "Limit"
    sec = int(seconds)
    if sec < 3600:
        return f"{max(1, round(sec / 60))} dk"
    if sec < 86400:
        return f"{round(sec / 3600)} saatlik"
    days = round(sec / 86400)
    if days >= 28:
        return "Aylık"
    return f"{days} günlük"


def normalize_window_name(raw: str | None) -> str:
    if not raw:
        return "Limit"
    low = raw.strip().lower()
    if low in ("5-hour", "5_hour", "five_hour", "5h", "session"):
        return "5 saatlik"
    if low in ("weekly", "7-day", "7_day", "seven_day", "7d", "week"):
        return "7 günlük"
    if low in ("monthly", "30-day", "30_day", "month"):
        return "Aylık"
    if low in ("daily", "1-day", "24h", "day"):
        return "Günlük"
    m = re.fullmatch(r"(\d+)\s*(?:h|hr|hour|hours|-hour)", low)
    if m:
        return f"{m.group(1)} saatlik"
    m = re.fullmatch(r"(\d+)\s*(?:d|day|days|-day)", low)
    if m:
        d = int(m.group(1))
        return "Aylık" if d >= 28 else f"{d} günlük"
    return raw.strip()


# --- Claude -----------------------------------------------------------------


def collect_claude_tokens(now_ms: int) -> list[tuple[int, str, str]]:
    """Return [(expires_ms, token, label)] ordered: valid freshest-first, expired after."""
    cc_path = Path(os.environ.get("CLAUDE_CREDS") or (Path.home() / ".claude" / ".credentials.json"))
    xdg_data = Path(os.environ.get("XDG_DATA_HOME") or (Path.home() / ".local" / "share"))
    oc_path = Path(os.environ.get("OPENCODE_AUTH") or (xdg_data / "opencode" / "auth.json"))

    cands: list[tuple[int, str, str]] = []
    cc = read_json(cc_path)
    if isinstance(cc, dict):
        oauth = cc.get("claudeAiOauth")
        if isinstance(oauth, dict) and oauth.get("accessToken"):
            exp = oauth.get("expiresAt") or 0
            cands.append((int(exp) if isinstance(exp, (int, float)) else 0, str(oauth["accessToken"]), "claude-code"))

    oc = read_json(oc_path)
    if isinstance(oc, dict):
        anth = oc.get("anthropic")
        if isinstance(anth, dict) and anth.get("type") == "oauth" and anth.get("access"):
            exp = anth.get("expires") or 0
            cands.append((int(exp) if isinstance(exp, (int, float)) else 0, str(anth["access"]), "opencode"))

    cands.sort(key=lambda item: (0 if item[0] > now_ms else 1, -item[0]))
    return cands


def parse_claude_payload(data: object) -> list[dict[str, object]] | None:
    if not isinstance(data, dict) or "five_hour" not in data:
        return None
    windows: list[dict[str, object]] = []
    for key, label in (("five_hour", "5 saatlik"), ("seven_day", "7 günlük")):
        block = data.get(key)
        if not isinstance(block, dict):
            continue
        util = block.get("utilization")
        if not isinstance(util, (int, float)):
            continue
        windows.append({
            "id": key,
            "label": label,
            "used_percentage": clamp_pct(math.floor(util)),
            "resets_at": parse_iso_epoch(block.get("resets_at")),
            "detail": "",
        })
    return windows if windows else None


def fetch_claude(now: int) -> dict[str, object]:
    now_ms = now * 1000
    cands = collect_claude_tokens(now_ms)
    claude_bin = find_bin("claude")

    # Refresh expiring CLI token silently (without invoking any model).
    best_exp = cands[0][0] if cands else 0
    if claude_bin and best_exp <= now_ms + 300_000:
        try:
            subprocess.run(
                [claude_bin, "auth", "status"],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                timeout=CMD_TIMEOUT,
                env=_env_with_local_bin(),
                check=False,
            )
            cands = collect_claude_tokens(now_ms)
        except (OSError, subprocess.SubprocessError):
            pass

    if not cands:
        if claude_bin:
            return {
                "id": "claude",
                "name": "Claude",
                "status": "unauthenticated",
                "stale": False,
                "captured_at": now,
                "plan": "",
                "hint": "claude login",
                "windows": [],
            }
        return {
            "id": "claude",
            "name": "Claude",
            "status": "unavailable",
            "stale": False,
            "captured_at": now,
            "plan": "",
            "hint": "",
            "windows": [],
        }

    ver = "2.1.0"
    if claude_bin:
        try:
            res = subprocess.run(
                [claude_bin, "--version"],
                capture_output=True,
                text=True,
                timeout=5,
                env=_env_with_local_bin(),
                check=False,
            )
            m = re.search(r"\d+\.\d+\.\d+", res.stdout)
            if m:
                ver = m.group(0)
        except (OSError, subprocess.SubprocessError):
            pass

    for _exp, tok, _label in cands:
        status, body = http_get_json(
            "https://api.anthropic.com/api/oauth/usage",
            headers={
                "Authorization": f"Bearer {tok}",
                "anthropic-beta": "oauth-2025-04-20",
                "User-Agent": f"claude-code/{ver}",
            },
        )
        if status == 200:
            windows = parse_claude_payload(body)
            if windows:
                return {
                    "id": "claude",
                    "name": "Claude",
                    "status": "ok",
                    "stale": False,
                    "captured_at": now,
                    "plan": "",
                    "hint": "",
                    "windows": windows,
                }

    return {
        "id": "claude",
        "name": "Claude",
        "status": "error",
        "stale": False,
        "captured_at": now,
        "plan": "",
        "hint": "",
        "windows": [],
    }


# --- Codex / OpenAI ---------------------------------------------------------


def parse_codex_payload(data: object, now: int) -> tuple[str, list[dict[str, object]]] | None:
    if not isinstance(data, dict):
        return None
    rl = data.get("rate_limit")
    if not isinstance(rl, dict):
        return None
    windows: list[dict[str, object]] = []
    for key in ("primary_window", "secondary_window"):
        blk = rl.get(key)
        if not isinstance(blk, dict):
            continue
        pct = blk.get("used_percent")
        if not isinstance(pct, (int, float)):
            continue
        resets_at = parse_iso_epoch(blk.get("reset_at"))
        if resets_at is None:
            after = blk.get("reset_after_seconds")
            if isinstance(after, (int, float)) and after > 0:
                resets_at = now + int(after)
        label = format_window_seconds(blk.get("limit_window_seconds"))
        windows.append({
            "id": key.removesuffix("_window"),
            "label": label,
            "used_percentage": clamp_pct(round(pct)),
            "resets_at": resets_at,
            "detail": "",
        })
    if not windows:
        return None
    plan = str(data.get("plan_type") or "")
    return plan, windows


def parse_codexbar_codex_payload(data: object) -> tuple[str, list[dict[str, object]]] | None:
    items = data if isinstance(data, list) else [data]
    for item in items:
        if not isinstance(item, dict) or item.get("provider") != "codex":
            continue
        usage = item.get("usage")
        if not isinstance(usage, dict):
            continue
        windows: list[dict[str, object]] = []
        for key in ("primary", "secondary"):
            blk = usage.get(key)
            if not isinstance(blk, dict):
                continue
            pct = blk.get("usedPercent")
            if not isinstance(pct, (int, float)):
                continue
            mins = blk.get("windowMinutes")
            label = format_window_seconds(mins * 60 if isinstance(mins, (int, float)) else None)
            windows.append({
                "id": key,
                "label": label,
                "used_percentage": clamp_pct(round(pct)),
                "resets_at": parse_iso_epoch(blk.get("resetsAt")),
                "detail": "",
            })
        if windows:
            plan = str(usage.get("loginMethod") or "")
            return plan, windows
    return None


def fetch_codex(now: int) -> dict[str, object]:
    auth_path = Path(os.environ.get("CODEX_AUTH") or (Path.home() / ".codex" / "auth.json"))
    auth = read_json(auth_path)
    codex_bin = find_bin("codex")

    tok = ""
    acct = ""
    if isinstance(auth, dict):
        tokens = auth.get("tokens")
        if isinstance(tokens, dict):
            tok = str(tokens.get("access_token") or "")
            acct = str(tokens.get("account_id") or "")

    if not tok:
        if codex_bin:
            return {
                "id": "codex",
                "name": "Codex",
                "status": "unauthenticated",
                "stale": False,
                "captured_at": now,
                "plan": "",
                "hint": "codex login",
                "windows": [],
            }
        return {
            "id": "codex",
            "name": "Codex",
            "status": "unavailable",
            "stale": False,
            "captured_at": now,
            "plan": "",
            "hint": "",
            "windows": [],
        }

    headers = {
        "Authorization": f"Bearer {tok}",
        "User-Agent": "codex-cli",
        "Accept": "application/json",
    }
    if acct:
        headers["ChatGPT-Account-Id"] = acct

    status, body = http_get_json("https://chatgpt.com/backend-api/wham/usage", headers=headers)
    if status == 200:
        parsed = parse_codex_payload(body, now)
        if parsed:
            plan, windows = parsed
            return {
                "id": "codex",
                "name": "Codex",
                "status": "ok",
                "stale": False,
                "captured_at": now,
                "plan": plan,
                "hint": "",
                "windows": windows,
            }

    # If the stored OAuth access token expired, codexbar can refresh via OAuth.
    codexbar_bin = find_bin("codexbar")
    if status in (401, 403) and codexbar_bin:
        try:
            res = subprocess.run(
                [codexbar_bin, "usage", "--provider", "codex", "--json", "--json-only"],
                capture_output=True,
                text=True,
                timeout=CMD_TIMEOUT,
                env=_env_with_local_bin(),
                check=False,
            )
            if res.returncode == 0 and res.stdout.strip():
                parsed = parse_codexbar_codex_payload(json.loads(res.stdout))
                if parsed:
                    plan, windows = parsed
                    return {
                        "id": "codex",
                        "name": "Codex",
                        "status": "ok",
                        "stale": False,
                        "captured_at": now,
                        "plan": plan,
                        "hint": "",
                        "windows": windows,
                    }
        except (OSError, subprocess.SubprocessError, json.JSONDecodeError):
            pass

    return {
        "id": "codex",
        "name": "Codex",
        "status": "error",
        "stale": False,
        "captured_at": now,
        "plan": "",
        "hint": "",
        "windows": [],
    }


# --- GitHub Copilot ---------------------------------------------------------


def parse_copilot_payload(data: object) -> tuple[str, list[dict[str, object]]] | None:
    if not isinstance(data, dict):
        return None
    snaps = data.get("quota_snapshots")
    if not isinstance(snaps, dict):
        return None

    resets_at = parse_iso_epoch(data.get("quota_reset_date_utc") or data.get("quota_reset_date"))
    plan = str(data.get("copilot_plan") or "")
    windows: list[dict[str, object]] = []

    order = (
        ("premium_interactions", "Premium"),
        ("chat", "Chat"),
        ("completions", "Tamamlama"),
    )
    for key, label in order:
        snap = snaps.get(key)
        if not isinstance(snap, dict):
            continue
        if snap.get("unlimited") is True:
            continue
        if snap.get("has_quota") is False:
            continue

        pct_rem = snap.get("percent_remaining")
        ent = snap.get("entitlement")
        rem = snap.get("remaining")
        if rem is None:
            rem = snap.get("quota_remaining")

        if isinstance(pct_rem, (int, float)):
            used_pct = clamp_pct(round(100.0 - float(pct_rem)))
        elif isinstance(ent, (int, float)) and ent > 0 and isinstance(rem, (int, float)):
            used_pct = clamp_pct(round(100.0 * (float(ent) - float(rem)) / float(ent)))
        else:
            continue

        detail = ""
        if isinstance(ent, (int, float)) and ent > 0 and isinstance(rem, (int, float)):
            detail = f"{int(round(rem))}/{int(round(ent))} kaldı"
            over = snap.get("overage_count")
            if isinstance(over, (int, float)) and over > 0:
                detail += f" (+{int(over)})"

        snap_reset = parse_iso_epoch(snap.get("quota_reset_at")) or resets_at
        windows.append({
            "id": key,
            "label": label,
            "used_percentage": used_pct,
            "resets_at": snap_reset,
            "detail": detail,
        })

    if not windows:
        return None
    return plan, windows


def fetch_copilot(now: int) -> dict[str, object]:
    gh_bin = find_bin("gh")
    if not gh_bin:
        return {
            "id": "copilot",
            "name": "Copilot",
            "status": "unavailable",
            "stale": False,
            "captured_at": now,
            "plan": "",
            "hint": "",
            "windows": [],
        }

    try:
        res = subprocess.run(
            [gh_bin, "api", "/copilot_internal/user"],
            capture_output=True,
            text=True,
            timeout=CMD_TIMEOUT,
            env=_env_with_local_bin(),
            check=False,
        )
    except (OSError, subprocess.SubprocessError):
        return {
            "id": "copilot",
            "name": "Copilot",
            "status": "error",
            "stale": False,
            "captured_at": now,
            "plan": "",
            "hint": "",
            "windows": [],
        }

    if res.returncode != 0:
        err_text = (res.stderr + "\n" + res.stdout).lower()
        if "auth login" in err_text or "not logged" in err_text or "401" in err_text:
            return {
                "id": "copilot",
                "name": "Copilot",
                "status": "unauthenticated",
                "stale": False,
                "captured_at": now,
                "plan": "",
                "hint": "gh auth login",
                "windows": [],
            }
        if "404" in err_text or "403" in err_text:
            return {
                "id": "copilot",
                "name": "Copilot",
                "status": "unavailable",
                "stale": False,
                "captured_at": now,
                "plan": "",
                "hint": "",
                "windows": [],
            }
        return {
            "id": "copilot",
            "name": "Copilot",
            "status": "error",
            "stale": False,
            "captured_at": now,
            "plan": "",
            "hint": "",
            "windows": [],
        }

    try:
        body = json.loads(res.stdout)
    except json.JSONDecodeError:
        body = None

    parsed = parse_copilot_payload(body)
    if not parsed:
        return {
            "id": "copilot",
            "name": "Copilot",
            "status": "unavailable",
            "stale": False,
            "captured_at": now,
            "plan": "",
            "hint": "",
            "windows": [],
        }

    plan, windows = parsed
    return {
        "id": "copilot",
        "name": "Copilot",
        "status": "ok",
        "stale": False,
        "captured_at": now,
        "plan": plan,
        "hint": "",
        "windows": windows,
    }


# --- Antigravity (agy CLI) --------------------------------------------------


def _agy_group_short_name(group: dict[str, object]) -> str:
    raw = str(group.get("id") or group.get("name") or group.get("label") or "").strip()
    low = raw.lower()
    if "gemini" in low:
        return "Gemini"
    if "partner" in low or "claude" in low or "gpt" in low:
        return "Partner"
    if raw:
        return raw.replace("-", " ").replace("_", " ").title()
    return ""


def _agy_bucket_used_pct(bucket: dict[str, object]) -> int | None:
    for key in ("remaining_fraction", "remainingFraction"):
        val = bucket.get(key)
        if isinstance(val, (int, float)):
            return clamp_pct(round((1.0 - float(val)) * 100.0))
    for key in ("remaining_percentage", "remainingPercent", "percent_remaining", "percentRemaining"):
        val = bucket.get(key)
        if isinstance(val, (int, float)):
            return clamp_pct(round(100.0 - float(val)))
    for key in ("used_percentage", "usedPercent", "utilization"):
        val = bucket.get(key)
        if isinstance(val, (int, float)):
            return clamp_pct(round(float(val)))
    return None


def parse_antigravity_payload(data: object) -> tuple[str, list[dict[str, object]]] | None:
    """Parse `agy usage --json` across known schema layouts."""
    if not isinstance(data, dict):
        return None

    # Unwrap nested `command.data` or `data` envelopes.
    root: dict[str, object] = data
    if isinstance(root.get("command"), dict):
        cmd = root["command"]
        if isinstance(cmd.get("data"), dict):
            root = cmd["data"]
        else:
            root = cmd
    elif isinstance(root.get("data"), dict):
        root = root["data"]

    plan = str(root.get("plan") or root.get("tier") or root.get("plan_name") or "")

    groups = root.get("groups")
    if not isinstance(groups, list):
        groups = root.get("quotas")
    if not isinstance(groups, list):
        groups = root.get("windows")
    if not isinstance(groups, list):
        return None

    # Prefer Gemini pool first so primary bar numbers reflect Gemini quota.
    def _group_sort_key(item: object) -> tuple[int, int]:
        if not isinstance(item, dict):
            return (2, 0)
        ident = str(item.get("id") or item.get("name") or "").lower()
        return (0 if "gemini" in ident else 1, 0)

    ordered_groups = sorted(groups, key=_group_sort_key)
    multi_group = sum(1 for g in ordered_groups if isinstance(g, dict) and isinstance(g.get("buckets"), list) and g.get("buckets")) > 1

    def _bucket_sort_key(bucket: object) -> tuple[int, int]:
        if not isinstance(bucket, dict):
            return (9, 0)
        raw = str(bucket.get("window") or bucket.get("label") or bucket.get("name") or "").strip().lower()
        if raw in ("5-hour", "5_hour", "five_hour", "5h", "session"):
            return (0, 0)
        if raw in ("daily", "1-day", "24h", "day"):
            return (1, 0)
        if raw in ("weekly", "7-day", "7_day", "seven_day", "7d", "week"):
            return (2, 0)
        if raw in ("monthly", "30-day", "30_day", "month"):
            return (3, 0)
        return (4, 0)

    windows: list[dict[str, object]] = []
    for idx, grp in enumerate(ordered_groups):
        if not isinstance(grp, dict):
            continue
        buckets = grp.get("buckets")
        if isinstance(buckets, list):
            gname = _agy_group_short_name(grp)
            for bidx, bucket in enumerate(sorted(buckets, key=_bucket_sort_key)):
                if not isinstance(bucket, dict):
                    continue
                used_pct = _agy_bucket_used_pct(bucket)
                if used_pct is None:
                    continue
                win_raw = str(bucket.get("window") or bucket.get("label") or bucket.get("name") or "")
                win_label = normalize_window_name(win_raw)
                label = f"{gname} · {win_label}" if (multi_group and gname) else win_label
                resets_at = parse_iso_epoch(
                    bucket.get("reset_time")
                    or bucket.get("resetTime")
                    or bucket.get("resets_at")
                    or bucket.get("resetsAt")
                )
                windows.append({
                    "id": f"{grp.get('id') or idx}_{win_raw or bidx}",
                    "label": label,
                    "used_percentage": used_pct,
                    "resets_at": resets_at,
                    "detail": "",
                })
        else:
            # Flat quota row without nested buckets.
            used_pct = _agy_bucket_used_pct(grp)
            if used_pct is None:
                continue
            win_raw = str(grp.get("window") or grp.get("label") or grp.get("name") or grp.get("id") or "")
            resets_at = parse_iso_epoch(
                grp.get("reset_time")
                or grp.get("resetTime")
                or grp.get("resets_at")
                or grp.get("resetsAt")
            )
            windows.append({
                "id": str(grp.get("id") or idx),
                "label": normalize_window_name(win_raw),
                "used_percentage": used_pct,
                "resets_at": resets_at,
                "detail": "",
            })

    if not windows:
        return None
    return plan, windows


def fetch_antigravity(now: int) -> dict[str, object]:
    agy_bin = find_bin("agy")
    if not agy_bin:
        return {
            "id": "antigravity",
            "name": "Antigravity",
            "status": "unavailable",
            "stale": False,
            "captured_at": now,
            "plan": "",
            "hint": "",
            "windows": [],
        }

    try:
        res = subprocess.run(
            [agy_bin, "usage", "--json"],
            capture_output=True,
            text=True,
            timeout=CMD_TIMEOUT,
            env=_env_with_local_bin(),
            check=False,
        )
    except (OSError, subprocess.SubprocessError):
        return {
            "id": "antigravity",
            "name": "Antigravity",
            "status": "error",
            "stale": False,
            "captured_at": now,
            "plan": "",
            "hint": "",
            "windows": [],
        }

    combined = (res.stdout + "\n" + res.stderr).lower()
    if res.returncode != 0:
        if "sign in" in combined or "not signed in" in combined or "agy login" in combined:
            return {
                "id": "antigravity",
                "name": "Antigravity",
                "status": "unauthenticated",
                "stale": False,
                "captured_at": now,
                "plan": "",
                "hint": "agy login",
                "windows": [],
            }
        return {
            "id": "antigravity",
            "name": "Antigravity",
            "status": "error",
            "stale": False,
            "captured_at": now,
            "plan": "",
            "hint": "",
            "windows": [],
        }

    body = None
    try:
        body = json.loads(res.stdout)
    except json.JSONDecodeError:
        # Handle any leading spinner/status lines before the JSON object.
        start = res.stdout.find("{")
        if start >= 0:
            try:
                body = json.loads(res.stdout[start:])
            except json.JSONDecodeError:
                body = None

    parsed = parse_antigravity_payload(body)
    if not parsed:
        return {
            "id": "antigravity",
            "name": "Antigravity",
            "status": "error",
            "stale": False,
            "captured_at": now,
            "plan": "",
            "hint": "",
            "windows": [],
        }

    plan, windows = parsed
    return {
        "id": "antigravity",
        "name": "Antigravity",
        "status": "ok",
        "stale": False,
        "captured_at": now,
        "plan": plan,
        "hint": "",
        "windows": windows,
    }


FETCHERS = {
    "claude": fetch_claude,
    "codex": fetch_codex,
    "copilot": fetch_copilot,
    "antigravity": fetch_antigravity,
}


def mirror_legacy_claude(provider: dict[str, object], legacy_path: Path) -> None:
    """Keep ~/.cache/dwl-bar/claude-usage.json fresh for dot-panel."""
    if provider.get("status") != "ok":
        return
    wins = provider.get("windows")
    if not isinstance(wins, list):
        return
    by_id = {w.get("id"): w for w in wins if isinstance(w, dict)}
    five = by_id.get("five_hour")
    if not five:
        return
    seven = by_id.get("seven_day")
    payload = {
        "captured_at": provider.get("captured_at") or int(time.time()),
        "five_hour": {
            "used_percentage": five["used_percentage"],
            "resets_at": five["resets_at"],
        },
        "seven_day": (
            {
                "used_percentage": seven["used_percentage"],
                "resets_at": seven["resets_at"],
            }
            if seven
            else None
        ),
    }
    try:
        write_json_atomic(legacy_path, payload)
    except OSError:
        pass


def merge_provider(
    fresh: dict[str, object],
    prev: dict[str, object] | None,
) -> dict[str, object]:
    """Keep the last good snapshot (marked stale) if a live query fails."""
    if fresh.get("status") == "ok" and fresh.get("windows"):
        return fresh
    if fresh.get("status") == "error" and isinstance(prev, dict):
        if prev.get("status") == "ok" and prev.get("windows"):
            kept = dict(prev)
            kept["stale"] = True
            return kept
    return fresh


def collect_all(
    providers: list[str],
    cache_path: Path,
    legacy_claude_path: Path | None,
    ttl: int,
    force: bool,
    now: int | None = None,
) -> dict[str, object]:
    now = int(time.time()) if now is None else now
    prev_raw = read_json(cache_path)
    prev_map: dict[str, dict[str, object]] = {}
    if isinstance(prev_raw, dict) and isinstance(prev_raw.get("providers"), list):
        for entry in prev_raw["providers"]:
            if isinstance(entry, dict) and isinstance(entry.get("id"), str):
                prev_map[entry["id"]] = entry

    to_fetch: list[str] = []
    results: dict[str, dict[str, object]] = {}

    for pid in providers:
        if pid not in FETCHERS:
            continue
        prev = prev_map.get(pid)
        prev_ts = prev.get("captured_at") if isinstance(prev, dict) else 0
        prev_ok = isinstance(prev, dict) and prev.get("status") == "ok" and not prev.get("stale")
        if not force and prev_ok and isinstance(prev_ts, (int, float)) and 0 <= (now - prev_ts) < ttl:
            results[pid] = prev
        else:
            to_fetch.append(pid)

    if to_fetch:
        with ThreadPoolExecutor(max_workers=len(to_fetch)) as pool:
            futs = {pid: pool.submit(FETCHERS[pid], now) for pid in to_fetch}
            for pid, fut in futs.items():
                try:
                    fresh = fut.result()
                except Exception:
                    fresh = {
                        "id": pid,
                        "name": pid.title(),
                        "status": "error",
                        "stale": False,
                        "captured_at": now,
                        "plan": "",
                        "hint": "",
                        "windows": [],
                    }
                results[pid] = merge_provider(fresh, prev_map.get(pid))

    ordered = [results[pid] for pid in providers if pid in results]
    output = {
        "captured_at": now,
        "providers": ordered,
    }
    try:
        write_json_atomic(cache_path, output)
    except OSError:
        pass

    if legacy_claude_path is not None and "claude" in results:
        mirror_legacy_claude(results["claude"], legacy_claude_path)

    return output


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Fetch AI provider usage quotas.")
    parser.add_argument("--force", action="store_true", help="Ignore cache TTL and query all providers.")
    parser.add_argument("--providers", default="", help="Comma-separated provider IDs.")
    args = parser.parse_args(argv)

    xdg_cache = Path(os.environ.get("XDG_CACHE_HOME") or (Path.home() / ".cache"))
    cache_path = Path(os.environ.get("CACHE_FILE") or (xdg_cache / "dwl-bar" / "ai-usage.json"))

    if "CLAUDE_CACHE_FILE" in os.environ:
        raw_legacy = os.environ["CLAUDE_CACHE_FILE"].strip()
        legacy_claude = Path(raw_legacy) if raw_legacy else None
    else:
        legacy_claude = cache_path.parent / "claude-usage.json"

    try:
        ttl = int(os.environ.get("AI_USAGE_TTL", str(DEFAULT_TTL)))
    except ValueError:
        ttl = DEFAULT_TTL

    raw_provs = args.providers or os.environ.get("AI_USAGE_PROVIDERS", "")
    providers = [p.strip().lower() for p in raw_provs.split(",") if p.strip()] if raw_provs else list(DEFAULT_PROVIDERS)

    out = collect_all(providers, cache_path, legacy_claude, ttl=ttl, force=args.force)
    sys.stdout.write(json.dumps(out, ensure_ascii=False) + "\n")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
