#!/usr/bin/env python3
"""Print an agent's context size from its CLI's session log, as `<tokens>\t<window>`.

usage: context.py claude <session-uuid>
       context.py codex <text> <stamp-file>
Claude's log is projects/*/<uuid>.jsonl under CLAUDE_CONFIG_DIR or ~/.claude. It does not
record the model's window, so the window prints as 0. Codex's is the newest rollout under
CODEX_HOME or ~/.codex that contains <text> and was written after the stamp file.
Exit 3: no log found. 4: the log has no usage record yet.
"""
import glob
import json
import os
import sys


def claude(session: str) -> tuple[int, int]:
    home = os.environ.get("CLAUDE_CONFIG_DIR") or os.path.expanduser("~/.claude")
    logs = glob.glob(os.path.join(home, "projects", "*", session + ".jsonl"))
    if not logs:
        sys.exit(3)
    tokens = 0
    with open(max(logs, key=os.path.getmtime), encoding="utf-8", errors="replace") as f:
        for line in f:
            if '"usage"' not in line:
                continue
            try:
                entry = json.loads(line)
            except ValueError:
                continue
            if entry.get("type") != "assistant" or entry.get("isSidechain"):
                continue
            usage = (entry.get("message") or {}).get("usage") or {}
            # What the model read on this call is the whole conversation so far.
            total = sum(usage.get(k) or 0 for k in (
                "input_tokens", "cache_read_input_tokens", "cache_creation_input_tokens"))
            if total:
                tokens = total
    if not tokens:
        sys.exit(4)
    return tokens, 0


def codex(text: str, stamp: str) -> tuple[int, int]:
    home = os.environ.get("CODEX_HOME") or os.path.expanduser("~/.codex")
    since = os.path.getmtime(stamp)
    logs = [p for p in glob.glob(os.path.join(home, "sessions", "**", "rollout-*.jsonl"), recursive=True)
            if os.path.getmtime(p) >= since]
    for path in sorted(logs, key=os.path.getmtime, reverse=True):
        found, tokens, window = False, 0, 0
        with open(path, encoding="utf-8", errors="replace") as f:
            for line in f:
                if text in line:
                    found = True
                if '"token_count"' not in line:
                    continue
                try:
                    info = (json.loads(line).get("payload") or {}).get("info") or {}
                except ValueError:
                    continue
                last = (info.get("last_token_usage") or {}).get("total_tokens") or 0
                if last:
                    tokens, window = last, info.get("model_context_window") or 0
        if found:
            if not tokens:
                sys.exit(4)
            return tokens, window
    sys.exit(3)


def main() -> None:
    args = sys.argv[1:]
    if len(args) == 2 and args[0] == "claude":
        tokens, window = claude(args[1])
    elif len(args) == 3 and args[0] == "codex":
        tokens, window = codex(args[1], args[2])
    else:
        print(__doc__, file=sys.stderr)
        sys.exit(2)
    print(f"{tokens}\t{window}")


main()
