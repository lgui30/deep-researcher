#!/usr/bin/env python3
"""Research agent progress overlay for claude-pulse statusline.

Reads researcher progress state from /tmp/deep-researcher-progress.json
and prepends a research status indicator to the normal claude-pulse output.

The researcher agent writes to this file at each pipeline stage:
  - classifying, decomposing, searching, merging, reranking, reflecting, synthesizing, done

When no research is active (file missing, stale, or stage=done), this script
is a transparent passthrough to claude_status.py.
"""

import json
import os
import subprocess
import sys
import time

# Path where the researcher agent writes its progress
PROGRESS_FILE = os.path.join(os.path.expanduser("~"), ".claude", "deep-researcher-progress.json")

# How old the progress file can be before we consider it stale (seconds)
STALE_THRESHOLD = 300  # 5 minutes — if no update in 5 min, research probably crashed

# ANSI colors
RESET = "\033[0m"
BOLD = "\033[1m"
DIM = "\033[2m"
GREEN = "\033[32m"
YELLOW = "\033[33m"
RED = "\033[31m"
CYAN = "\033[36m"
MAGENTA = "\033[35m"
WHITE = "\033[37m"
BRIGHT_GREEN = "\033[92m"
BRIGHT_YELLOW = "\033[93m"
BRIGHT_RED = "\033[91m"
BRIGHT_CYAN = "\033[96m"
ORANGE = "\033[38;5;208m"

# Tier colors
TIER_COLORS = {
    "low": GREEN,
    "medium": YELLOW,
    "high": RED,
}

# Stage display config: (label, color, icon)
STAGE_CONFIG = {
    "classifying":  ("Classifying",  DIM,           "..."),
    "decomposing":  ("Decomposing",  CYAN,          "\u25CE"),   # ◎
    "searching":    ("Searching",    BRIGHT_CYAN,   "\u25B6"),   # ▶
    "merging":      ("Merging",      YELLOW,        "\u2727"),   # ✧
    "reranking":    ("Reranking",    ORANGE,        "\u2605"),   # ★
    "reflecting":   ("Reflecting",   MAGENTA,       "\u21BB"),   # ↻
    "synthesizing": ("Synthesizing", BRIGHT_GREEN,  "\u270E"),   # ✎
    "saving":       ("Saving",       GREEN,         "\u2713"),   # ✓
    "done":         ("Done",         GREEN,         "\u2714"),   # ✔
}

# Progress bar characters
BAR_FILL = "\u2501"   # ━
BAR_EMPTY = "\u2500"  # ─


def read_progress():
    """Read research progress state. Returns dict or None if inactive."""
    try:
        if not os.path.exists(PROGRESS_FILE):
            return None

        mtime = os.path.getmtime(PROGRESS_FILE)
        if time.time() - mtime > STALE_THRESHOLD:
            return None

        with open(PROGRESS_FILE, "r") as f:
            data = json.load(f)

        if not data.get("active", False):
            return None

        if data.get("stage") == "done":
            # Show "done" briefly (10s), then hide
            if time.time() - mtime > 10:
                return None

        return data
    except (json.JSONDecodeError, OSError, KeyError):
        return None


def make_search_bar(done, total, width=8):
    """Build a mini progress bar for search count."""
    if total <= 0:
        return ""
    pct = min(done / total, 1.0)
    filled = int(pct * width)
    empty = width - filled

    if pct >= 1.0:
        color = GREEN
    elif pct >= 0.5:
        color = YELLOW
    else:
        color = CYAN

    return f"{color}{BAR_FILL * filled}{DIM}{BAR_EMPTY * empty}{RESET}"


def format_pipeline_status(pipeline_a, pipeline_b, pipeline_c=None):
    """Format pipeline indicators: Exa ✓ Brave ··· Tavily ···"""
    indicators = []

    a_status = pipeline_a or "idle"
    if a_status == "done":
        indicators.append(f"{GREEN}Exa \u2713{RESET}")
    elif a_status == "active":
        indicators.append(f"{BRIGHT_CYAN}Exa \u00B7\u00B7\u00B7{RESET}")
    else:
        indicators.append(f"{DIM}Exa{RESET}")

    b_status = pipeline_b or "idle"
    if b_status == "done":
        indicators.append(f"{GREEN}Brave \u2713{RESET}")
    elif b_status == "active":
        indicators.append(f"{BRIGHT_CYAN}Brave \u00B7\u00B7\u00B7{RESET}")
    else:
        indicators.append(f"{DIM}Brave{RESET}")

    c_status = pipeline_c or "idle"
    if c_status == "done":
        indicators.append(f"{GREEN}Tavily \u2713{RESET}")
    elif c_status == "active":
        indicators.append(f"{BRIGHT_CYAN}Tavily \u00B7\u00B7\u00B7{RESET}")
    else:
        indicators.append(f"{DIM}Tavily{RESET}")

    return " ".join(indicators)


def format_research_status(progress):
    """Build the research status string from progress data."""
    tier = progress.get("tier", "medium").lower()
    stage = progress.get("stage", "searching")
    searches_done = progress.get("searches_done", 0)
    searches_budget = progress.get("searches_budget", 10)
    pipeline_a = progress.get("pipeline_a_status", "idle")
    pipeline_b = progress.get("pipeline_b_status", "idle")
    pipeline_c = progress.get("pipeline_c_status", "idle")
    reflect_iter = progress.get("reflect_iteration", 0)
    reflect_max = progress.get("reflect_max", 0)

    # Tier emoji
    tier_emoji = {"low": "\U0001F7E2", "medium": "\U0001F7E1", "high": "\U0001F534"}.get(tier, "\U0001F7E1")
    tier_color = TIER_COLORS.get(tier, YELLOW)

    # Stage info
    stage_label, stage_color, stage_icon = STAGE_CONFIG.get(
        stage, ("Working", DIM, "...")
    )

    parts = []

    # Tier + Stage
    parts.append(f"{tier_emoji} {stage_color}{BOLD}{stage_label}{RESET}")

    # Search progress bar + count
    bar = make_search_bar(searches_done, searches_budget)
    parts.append(f"{bar} {WHITE}{searches_done}/{searches_budget}{RESET}")

    # Pipeline status (only show during searching/merging/reranking)
    if stage in ("searching", "merging", "reranking", "reflecting"):
        parts.append(format_pipeline_status(pipeline_a, pipeline_b, pipeline_c))

    # Reflect iteration (only show during/after reflection)
    if reflect_max > 0 and stage in ("reflecting", "synthesizing", "saving"):
        parts.append(f"{MAGENTA}\u21BB {reflect_iter}/{reflect_max}{RESET}")

    return " \u2502 ".join(parts)  # │ separator


def get_pulse_output(raw_stdin):
    """Run the original claude_status.py and capture its output."""
    pulse_script = os.path.join(os.path.dirname(os.path.abspath(__file__)), "claude_status.py")

    if not os.path.exists(pulse_script):
        return ""

    try:
        result = subprocess.run(
            [sys.executable, pulse_script],
            input=raw_stdin,
            capture_output=True,
            text=True,
            timeout=5,
        )
        return result.stdout.rstrip("\n")
    except (subprocess.TimeoutExpired, OSError):
        return ""


def main():
    # Read stdin (Claude Code passes session JSON)
    raw_stdin = ""
    if not sys.stdin.isatty():
        try:
            raw_stdin = sys.stdin.read(65536)
        except Exception:
            pass

    # Check for active research
    progress = read_progress()

    # Get normal pulse output
    pulse_output = get_pulse_output(raw_stdin)

    if progress:
        research_status = format_research_status(progress)
        # Combine: research status first, then pulse (truncated if needed)
        if pulse_output:
            output = f"{research_status} \u2502 {pulse_output}"
        else:
            output = research_status
    else:
        output = pulse_output

    # Write to stdout
    sys.stdout.buffer.write((output + RESET + "\n").encode("utf-8"))


if __name__ == "__main__":
    main()
