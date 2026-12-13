---
name: codex-review
description: Run a Codex code review or re-review of the current branch through a script that pipes a pre-filtered diff (lock files, snapshots and generated code left out) to Codex, keeping usage low. Use whenever the user asks for a Codex review, a Codex re-review after a push, a second opinion from Codex on a branch, or types /workstation:codex-review or /codex-review — instead of `codex exec review --base` or `/codex:review`.
argument-hint: '[focus or instructions] [--full] [--exclude <glob>]... [--base <ref>]'
---

# Codex review with a pre-filtered diff

Codex bills the whole context again on every tool call, so a review is cheap when the diff arrives in the
prompt and expensive when Codex fetches and explores it. `codex-review.sh` (next to this file) builds the
diff, wraps it in the prompt and runs Codex with the model and effort pinned. Never hand-build the diff or
the `codex exec` command line for a branch review; run the script.

## Steps

1. **Do not pick the mode; the script does.** After every successful review it records the reviewed commit
   and the report per branch (in the git directory, shared by all worktrees). On the next run it sends only
   the commits since then, together with its previous report, and limits new findings to the files those
   commits touch. With nothing recorded it runs a first review. Pass `--full` only when the user asks to
   review the whole branch again, and `--since <sha>` only when the user names a commit.

2. **Write the context file** to the job or scratch directory, plain text, short:
   - ticket key, title and acceptance criteria, condensed (Codex cannot reach Jira or Azure DevOps);
   - on a re-review, the fix applied to each prior finding and any finding knowingly not fixed, with the
     reason (the previous report itself is added by the script);
   - what is already verified (build, tests, mutation checks) so Codex does not redo it;
   - anything Codex must not raise again, with the reason.
   - any focus or instructions the user gave with the request, verbatim.
   Leave out the "static review only" and "do not re-fetch the diff" rules; the script adds them.

3. **Dry run** and read the statistics:

   ```bash
   bash "<this skill's base directory>/codex-review.sh" --dry-run --context <file> [--full] [--exclude '<glob>']
   ```

   Lock files, Verify snapshots, designer and minified files are excluded by default, plus any glob listed in
   the repository's `.codex-review-exclude` (one per line, `#` for comments). Look at "Included by extension"
   and "Largest included files" (ranked by diff KB, so a generated file with a few huge lines shows up): when a
   bulk group is mechanical (converted templates, regenerated clients,
   renames), add `--exclude '<glob>'` for it. Never exclude what the ticket is about; when the bulk group is
   the subject, exclude it and name three or four representative files in the context for Codex to open.
   Aim for a prompt under about 150 KB. The script refuses above 400 KB unless `--max-kb` is raised.

4. **Run it in the background** (Bash with `run_in_background: true`, do not ask), same arguments without
   `--dry-run`. Reviews from different sessions and repositories queue up by themselves: the script runs one
   at a time and waits up to 30 minutes for its turn.

5. **Read the result.** The script prints the report, the number of model calls and the usage window
   percentage (5-hour, weekly or monthly, whichever the plan reports); relay the usage line together with the findings.
   - Exit code 5: not started, either because the 5-hour window has too little headroom (only plans with one are gated; a first review
     starts only at 55% used or below, a re-review at 85%) or another review kept running. Nothing was
     spent. Tell the user the reset time the script printed; pass `--ignore-budget` only when they ask.
   - Exit code 4: Codex produced no report (usage limit reached mid-run, or a broken sandbox). Report the
     message and the log tail; never present findings from the log.

## Notes

- The model defaults to the first of `gpt-6.2-astra`, `gpt-6-luna` that the machine's ChatGPT account offers
  (`slug` entries in `~/.codex/models_cache.json`), the effort to `xhigh`; the dry run prints both. Override only
  when the user asks, through `CODEX_REVIEW_MODEL` and `CODEX_REVIEW_EFFORT`.
- The sandbox is read-only, yet Codex can still open any file. The exclusions hold because the prompt says
  so and the diff is already in front of it, not because access is blocked.
- For uncommitted work, commit first or use `codex exec review --uncommitted`; the script reviews commits.
