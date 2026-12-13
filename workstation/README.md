# workstation

The `workstation` Claude Code plugin carries one personal Claude Code setup from machine to machine. It is
optional and separate from `conventions`. Enable it at user scope on the machines that should share the setup;
projects never enable it, so teammates' own `~/.claude` stays untouched.

| Part | What it does | How it reaches the machine |
|---|---|---|
| `profile/CLAUDE.md` | Global instructions: Conventional Commits with no Claude attribution, and how to run Codex reviews | Synced into `~/.claude/CLAUDE.md` |
| `profile/statusline-command.ps1` | Status line: branch, context, Claude daily/weekly usage, Codex model and usage windows with reset times, version | Synced into `~/.claude/`; `statusLine` in `settings.json` points at it |
| `/workstation:codex-review` | Codex review or re-review of the current branch from a pre-filtered diff, with model and effort pinned and a budget gate on plans with a 5-hour window | Runs from the plugin |
| `/workstation:sync` | Merges a newer shipped `CLAUDE.md` or status line into the machine's copy | Runs from the plugin |
| Attribution guard | Refuses a Bash or PowerShell command that would add Claude attribution to a commit or PR | Plugin hook |

## Enable it on a machine

```sh
claude plugin marketplace add typhoon41/toolkit
claude plugin install workstation@toolkit --scope user
```

Claude Code asks for the **sync mode** when the plugin is enabled. To change it later, use `/plugin` or
`pluginConfigs["workstation@toolkit"].options.mode` in `~/.claude/settings.json`.

- `merge` (default): when the plugin ships a `CLAUDE.md` or status line script that differs from the machine's,
  Claude offers `/workstation:sync` at the session start. The merge goes by meaning: it drops duplicates, joins
  overlapping rules into one, adds new sections and keeps machine-only content. It writes nothing before you
  agree to the diff.
- `replace`: the session start overwrites the machine's copy with the shipped one and keeps the old file as
  `<name>.bak-<timestamp>`.

In both modes, the session start also does three things:
- it installs a profile file the machine doesn't have yet;
- it sets `statusLine` and `attribution` (empty) in `settings.json`, keeping every other key and backing up the
  previous file;
- it records the shipped versions in `~/.claude/.workstation-sync.json`.

A file is synced again only when the plugin ships a new version of it. Edits made on the machine after a sync
stay until then, in either mode.

### Prerequisites

| Needed for | What |
|---|---|
| Hooks, status line | PowerShell 7 (`pwsh`) on `PATH` |
| `/workstation:codex-review` | Bash (Git Bash on Windows), `git`, and the Codex CLI (`codex`), signed in |

`/workstation:codex-review` pins the first of `gpt-6.2-astra` and `gpt-6-luna` that the machine's ChatGPT account
offers, as listed in `~/.codex/models_cache.json`. To add a model, edit `preferred_models` in
`skills/codex-review/codex-review.sh`.

## Change the profile

Edit the files under `profile/` and bump `version` in `.claude-plugin/plugin.json` and in the plugin's entry in
the root `.claude-plugin/marketplace.json`. Machines with `autoUpdate` fetch the new version, and their next
session start syncs it.

## Development

From `workstation/`:

```powershell
Invoke-Pester ./tests
Invoke-ScriptAnalyzer -Path ./hooks -Recurse -Settings ../release/PSScriptAnalyzerSettings.psd1
claude plugin validate .
```
