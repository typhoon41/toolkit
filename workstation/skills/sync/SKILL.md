---
name: sync
description: Merge the workstation plugin's shipped CLAUDE.md and status line script into this machine's ~/.claude - duplicates dropped, overlapping rules joined into one, new sections added, local-only content kept. Use when the user types /workstation:sync, or accepts the session-start offer to merge a newer shipped profile.
argument-hint: '[CLAUDE.md | statusline-command.ps1]'
---

# Merge the shipped profile into ~/.claude

The shipped copies are in `../../profile/` from this skill's base directory. The machine's copies are
`~/.claude/CLAUDE.md` and `~/.claude/statusline-command.ps1`, or the same files under `CLAUDE_CONFIG_DIR` when
Claude Code runs with one. `$ARGUMENTS` limits the merge to one file; empty means both.

The session-start hook has already done everything that needs no judgement. It installed files the machine
lacked and set `statusLine` and `attribution` in `settings.json`. In replace mode it also overwrote changed
files. What is left here is the merge itself.

## Steps

1. **Compare.** Read each shipped and local file. If they are identical, record them (step 5) and say so.
2. **Merge CLAUDE.md by meaning, not by line.**
   - Keep one copy of a rule both files state, in the clearer wording. When both versions add a different
     detail to the same rule, join them into one bullet. Never keep two bullets that say the same thing.
   - When the two files disagree, take the shipped wording, which is newer and shared. Keep the local wording
     only where it records a fact about this machine: a path, an account, an installed version. Name each
     conflict you resolved in the report.
   - Add shipped sections and bullets the machine lacks, under the matching heading. Keep local-only sections
     where they are. Append a section that is entirely new at the end.
   - Keep the file's existing order and heading style.
3. **Merge the status line script by function.** Start from the shipped script. Carry over each local change
   that has an effect, such as colours, an extra segment or a different label, by editing the shipped
   structure. Never splice old blocks back in. Render the result to check it before writing:
   `'{"workspace":{"current_dir":"."},"context_window":{"used_percentage":40},"model":{"display_name":"Model"},"version":"0"}' | pwsh -NoProfile -File <merged file>`
   It must print one line and exit 0.
4. **Show and confirm.** Show each file's diff against the local copy and a short list of what was joined,
   added and resolved. Write only after the user agrees. Back up the local file first, as
   `<name>.bak-<yyyyMMddHHmmss>` beside it.
5. **Record.** Run `pwsh -NoProfile -File "<base directory>/../../hooks/Complete-ProfileSync.ps1" -Name <file>`
   for each file merged, or kept as it is because the user chose to. The session start then stays quiet until
   the plugin ships a newer copy.
