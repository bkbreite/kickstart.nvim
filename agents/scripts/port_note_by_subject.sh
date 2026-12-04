#!/usr/bin/env bash
# Used as `git rebase --exec`: looks up HEAD's subject in a "hash|branch|subject|extra"
# map file ($PORT_MAP) and amends HEAD with port_note.py if found.
subj=$(git log -1 --format=%s)
line=$(awk -F'|' -v s="$subj" '$3==s' "$PORT_MAP" | head -1)
[ -z "$line" ] && exit 0
IFS='|' read -r h b s extra <<<"$line"
python3 ~/.config/nvim/agents/scripts/port_note.py "$h" "$b" "$extra"
