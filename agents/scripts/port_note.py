#!/usr/bin/env python3
"""Amend HEAD's message with a 'Ported from PTL commit' note.

Usage: port_note.py <full-ptl-hash> <ptl-branch> [extra paragraph]
Inserts the note above the trailer block and appends the committer's
Signed-off-by (and the Claude Co-Authored-By) if missing.
"""
import re, subprocess, sys, textwrap

h, branch = sys.argv[1], sys.argv[2]
extra = sys.argv[3] if len(sys.argv) > 3 else ""
msg = subprocess.check_output(["git", "log", "-1", "--format=%B"], text=True).rstrip("\n")
# Idempotent: drop a previous note (and its extra paragraph) before re-adding.
msg = re.sub(r"\n\nPorted from PTL commit .*?(?=\n\n(?:[A-Za-z-]+: |\(cherry)|\Z)", "", msg, flags=re.S)
msg = re.sub(r"\n\nPorted from PTL commit .*?\)\.(\n\n(?![A-Za-z-]+: )[^\n]+(\n[^\n]+)*)?", "", msg)
lines = msg.split("\n")
i = len(lines)
while i > 0 and (re.match(r"^[A-Za-z-]+: ", lines[i - 1]) or lines[i - 1] == ""):
    i -= 1
body, trailers = "\n".join(lines[:i]).rstrip(), [l for l in lines[i:] if l]
note = f"Ported from PTL commit {h}\n(firmware.bios.ufa.ptl.intel, {branch})."
if extra:
    note += "\n\n" + textwrap.fill(extra, 72, break_on_hyphens=False)
name = subprocess.check_output(["git", "config", "user.name"], text=True).strip()
email = subprocess.check_output(["git", "config", "user.email"], text=True).strip()
for t in ("Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>", f"Signed-off-by: {name} <{email}>"):
    if t not in trailers:
        trailers.append(t)
new = f"{body}\n\n{note}\n\n" + "\n".join(trailers) + "\n"
subprocess.run(["git", "commit", "-q", "--amend", "-F", "-"], input=new, text=True, check=True)
