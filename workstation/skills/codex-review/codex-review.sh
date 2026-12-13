#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: codex-review.sh [options]

Builds a filtered diff of the current branch, wraps it in a review prompt and pipes it to
`codex exec` through stdin, so Codex does not spend round trips fetching the diff itself.

  --base <ref>       Base branch (default: origin's default branch, else master)
  --since <sha>      Re-review: only the commits after <sha>. Normally not needed: the last reviewed
                     commit is recorded per branch and a re-review is chosen automatically
  --full             Review the whole branch even when an earlier review is recorded
  --context <file>   Text placed in the prompt: ticket summary, prior findings, what is verified
  --exclude <glob>   Extra path to leave out, repeatable (git glob, e.g. '**/MailTemplates/*.html')
  --no-defaults      Skip the built-in exclusions and the repository's .codex-review-exclude
  --out <file>       Log file (default: .scratch/ when gitignored, else inside the git directory)
  --max-kb <n>       Refuse to send a prompt larger than this (default 400)
  --dry-run          Build the prompt and print the statistics, do not call Codex
  --ignore-budget    Start even when the 5-hour usage window has little headroom left
  --wait-minutes <n> How long to wait for another running review to finish (default 30)
  -C <dir>           Run as if started in <dir>

Environment: CODEX_REVIEW_MODEL (default: the first of gpt-6.2-astra, gpt-6-luna that
             ~/.codex/models_cache.json offers this account), CODEX_REVIEW_EFFORT (default xhigh)
             CODEX_REVIEW_MAX_USED_FIRST (default 55), CODEX_REVIEW_MAX_USED_REREVIEW (default 85):
             highest 5-hour window percentage at which a first review / re-review may still start
             (plans without a 5-hour window, such as the free plan's 30-day one, are not gated)
Exit codes: 2 usage, 3 prompt too large or empty diff, 4 Codex produced no report,
            5 not started (no headroom in the 5-hour window, or another review kept running)
EOF
}

preferred_models=(gpt-6.2-astra gpt-6-luna)
default_model() {
  local cache="$HOME/.codex/models_cache.json" candidate
  for candidate in "${preferred_models[@]}"; do
    if [ -f "$cache" ] && grep -qE "\"slug\": *\"${candidate//./\\.}\"" "$cache"; then
      echo "$candidate"
      return
    fi
  done
  echo "${preferred_models[0]}"
}
model="${CODEX_REVIEW_MODEL:-$(default_model)}"
effort="${CODEX_REVIEW_EFFORT:-xhigh}"
base=""
since=""
context_file=""
log_file=""
max_kilobytes=400
dry_run=0
ignore_budget=0
wait_minutes=30
max_used_first="${CODEX_REVIEW_MAX_USED_FIRST:-55}"
max_used_rereview="${CODEX_REVIEW_MAX_USED_REREVIEW:-85}"
codex_command="${CODEX_REVIEW_COMMAND:-codex}"
full=0
use_defaults=1
extra_excludes=()

while [ $# -gt 0 ]; do
  case "$1" in
    --base) base="$2"; shift 2 ;;
    --since) since="$2"; shift 2 ;;
    --context) context_file="$2"; shift 2 ;;
    --exclude) extra_excludes+=("$2"); shift 2 ;;
    --no-defaults) use_defaults=0; shift ;;
    --out) log_file="$2"; shift 2 ;;
    --max-kb) max_kilobytes="$2"; shift 2 ;;
    --dry-run) dry_run=1; shift ;;
    --full) full=1; shift ;;
    --ignore-budget) ignore_budget=1; shift ;;
    --wait-minutes) wait_minutes="$2"; shift 2 ;;
    -C) cd "$2"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown option: $1" >&2; usage >&2; exit 2 ;;
  esac
done

if [ -n "$context_file" ] && [ ! -f "$context_file" ]; then
  echo "Context file not found: $context_file" >&2
  exit 2
fi
if [ -n "$context_file" ]; then
  context_file="$(cd "$(dirname "$context_file")" && pwd)/$(basename "$context_file")"
fi

cd "$(git rev-parse --show-toplevel)"

if [ -z "$base" ]; then
  base="$(git symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null || echo master)"
fi

branch="$(git rev-parse --abbrev-ref HEAD)"
head_commit="$(git rev-parse --short HEAD)"
head_full="$(git rev-parse HEAD)"
merge_base="$(git merge-base "$base" HEAD)"

state_directory="$(git rev-parse --path-format=absolute --git-common-dir)/codex-review-state"
state_key="$(echo "$branch" | tr -c 'A-Za-z0-9._-' '-' | sed 's/-*$//')"
reviewed_file="$state_directory/$state_key.reviewed"
previous_report_file="$state_directory/$state_key.report.md"
if [ -z "$since" ] && [ "$full" -eq 0 ] && [ -f "$reviewed_file" ]; then
  recorded_commit="$(tr -d '[:space:]' < "$reviewed_file")"
  if [ "$recorded_commit" = "$head_full" ]; then
    echo "HEAD $head_commit was already reviewed. Pass --full to review the whole branch again." >&2
    exit 3
  elif git merge-base --is-ancestor "$recorded_commit" HEAD 2>/dev/null; then
    since="$recorded_commit"
    echo "Mode:      re-review, last reviewed commit ${recorded_commit:0:10} is recorded for this branch"
  else
    echo "Mode:      first review, the recorded commit ${recorded_commit:0:10} is no longer in the branch history"
  fi
fi
from_commit="${since:-$merge_base}"
git rev-parse --verify --quiet "$from_commit^{commit}" >/dev/null || { echo "Not a commit: $from_commit" >&2; exit 2; }

exclude_globs=()
if [ "$use_defaults" -eq 1 ]; then
  exclude_globs+=(
    '**/packages.lock.json' '**/package-lock.json' '**/yarn.lock' '**/pnpm-lock.yaml'
    '**/*.verified.*' '**/*.received.*' '**/*.snap'
    '**/*.Designer.cs' '**/*.g.cs' '**/*.min.js' '**/*.min.css'
  )
  if [ -f .codex-review-exclude ]; then
    while IFS= read -r line || [ -n "$line" ]; do
      line="${line%$'\r'}"
      case "$line" in ''|'#'*) continue ;; esac
      exclude_globs+=("$line")
    done < .codex-review-exclude
  fi
fi
if [ "${#extra_excludes[@]}" -gt 0 ]; then
  exclude_globs+=("${extra_excludes[@]}")
fi

pathspec=(.)
for glob in "${exclude_globs[@]+"${exclude_globs[@]}"}"; do
  pathspec+=(":(exclude,glob)$glob")
done

if [ -z "$log_file" ]; then
  if git check-ignore -q .scratch 2>/dev/null; then
    log_directory=".scratch"
  else
    log_directory="$(git rev-parse --absolute-git-dir)/codex-review"
  fi
  mkdir -p "$log_directory"
  log_file="$log_directory/codex-review-$(echo "$branch" | tr -c 'A-Za-z0-9._-' '-' | sed 's/-*$//')-$(date +%Y%m%d-%H%M%S).log"
fi
prompt_file="${log_file%.log}.prompt.txt"
report_file="${log_file%.log}.report.md"

all_files="$(git diff --name-only "$from_commit" HEAD | sort)"
included_files="$(git diff --name-only "$from_commit" HEAD -- "${pathspec[@]}" | sort)"
excluded_files="$(comm -23 <(echo "$all_files") <(echo "$included_files") | sed '/^$/d')"
count_lines() { if [ -z "$1" ]; then echo 0; else echo "$1" | wc -l | tr -d ' '; fi; }
included_count="$(count_lines "$included_files")"
excluded_count="$(count_lines "$excluded_files")"

if [ "$included_count" -eq 0 ]; then
  echo "Nothing to review between $from_commit and HEAD after exclusions." >&2
  exit 3
fi

{
  if [ -n "$since" ]; then
    echo "You are re-reviewing branch \`$branch\` after follow-up commits. You already reviewed it up to commit $since."
    echo "New commits (the diff at the end covers exactly these):"
    git log --format='- %h %s' "$since..HEAD"
  else
    echo "Review branch \`$branch\` (HEAD $head_commit) against its merge base $merge_base with \`$base\`."
  fi
  cat <<'EOF'

Rules:
- Static review only: do not build, do not run tests, do not modify any file. Building and testing are already done.
- The diff at the end of this message is the complete change set under review. Do not run `git diff`, `git show` or `git log -p` to fetch it again.
- Open a file only to check a specific concern the diff raises (a caller, a registration, a contract). Do not survey the repository.
- The files listed under "Excluded from the diff" are generated or mechanical and were left out on purpose. Do not open them unless a finding depends on one.
EOF
  if [ -n "$context_file" ]; then
    printf '\nContext:\n'
    cat "$context_file"
    echo
  fi
  if [ -n "$since" ] && [ -f "$previous_report_file" ]; then
    printf '\nYour previous report on this branch (its findings are the prior findings):\n<previous-report>\n'
    cat "$previous_report_file"
    printf '\n</previous-report>\n'
  fi
  if [ -n "$since" ]; then
    cat <<'EOF'

Report exactly three sections:
(A) Verification of the new commits: is each fix correct and complete, and does any of them introduce a defect?
(B) Status of each prior finding from your previous report and the context: resolved / partially resolved / not resolved, one line each. Do not restate the findings.
(C) New findings only in the files these commits touch, or directly caused by them, with priority ([P1]/[P2]/[P3]), file and line. Do not re-review the rest of the branch. If there are none, say so.
EOF
  else
    cat <<'EOF'

Report findings most severe first, each with a priority ([P1]/[P2]/[P3]), file and line. If there are none, say so.
EOF
  fi
  printf '\nExcluded from the diff (%s files):\n' "$excluded_count"
  if [ "$excluded_count" -gt 0 ]; then
    echo "$excluded_files" | head -40
    [ "$excluded_count" -gt 40 ] && echo "... and $((excluded_count - 40)) more"
  fi
  printf '\nDiff (%s files):\n' "$included_count"
  git diff --no-ext-diff "$from_commit" HEAD -- "${pathspec[@]}"
} > "$prompt_file"

prompt_bytes="$(wc -c < "$prompt_file" | tr -d ' ')"
full_bytes="$(git diff --no-ext-diff "$from_commit" HEAD | wc -c | tr -d ' ')"

echo "Range:     $from_commit..$head_commit ($([ -n "$since" ] && echo re-review || echo first review)) on $branch"
echo "Files:     $included_count included, $excluded_count excluded"
echo "Model:     $model, effort $effort"
echo "Prompt:    $((prompt_bytes / 1024)) KB, roughly $((prompt_bytes / 4000))K tokens (unfiltered diff: $((full_bytes / 1024)) KB)"
echo "Included by extension (files, changed lines):"
git diff --numstat "$from_commit" HEAD -- "${pathspec[@]}" | awk -F'\t' '
  { name=$3; sub(/.*\//, "", name); extension=name; if (name ~ /\./) sub(/.*\./, ".", extension)
    files[extension]++; lines[extension]+=$1+$2 }
  END { for (e in files) printf "%8d %8d  %s\n", files[e], lines[e], e }' | sort -k2,2nr | head -8
# Ranked by diff size, not changed lines: a generated file with a few very long lines (an HTML report,
# minified output) is small in lines but can make up most of the prompt.
echo "Largest included files (diff KB):"
echo "$included_files" | while IFS= read -r path; do
  printf '%8d  %s\n' "$(( $(git diff --no-ext-diff "$from_commit" HEAD -- ":(literal)$path" | wc -c) / 1024 ))" "$path"
done | sort -k1,1nr | head -6
echo "Prompt file: $prompt_file"

# Prints "<used percent> <reset epoch> <window minutes>" for the primary window, "unknown 0 0" without data.
window_status() {
  local session_file match used resets minutes now highest_used=-1 highest_resets=0 highest_minutes=0
  now="$(date +%s)"
  while IFS= read -r session_file; do
    match="$(grep -oE '"primary": *\{"used_percent": *[0-9.]+, *"window_minutes": *[0-9]+, *"resets_at": *[0-9]+' "$session_file" | tail -1 || true)"
    [ -z "$match" ] && continue
    used="$(echo "$match" | grep -oE 'used_percent": *[0-9.]+' | grep -oE '[0-9.]+$')"
    resets="$(echo "$match" | grep -oE '[0-9]+$')"
    minutes="$(echo "$match" | grep -oE 'window_minutes": *[0-9]+' | grep -oE '[0-9]+$')"
    [ "$highest_used" -lt 0 ] && highest_used=0
    if [ "$resets" -gt "$now" ] && [ "${used%.*}" -ge "$highest_used" ]; then
      highest_used="${used%.*}"
      highest_resets="$resets"
      highest_minutes="$minutes"
    fi
  done < <(ls -t "$HOME"/.codex/sessions/*/*/*/rollout-*.jsonl 2>/dev/null | head -12)
  if [ "$highest_used" -lt 0 ]; then echo "unknown 0 0"; else echo "$highest_used $highest_resets $highest_minutes"; fi
}

# Plans differ: most report a 5-hour primary window, the free plan a single 30-day one.
window_label() {
  if [ "$1" -eq 0 ]; then echo "usage window"
  elif [ "$1" -le 360 ]; then echo "5h window"
  elif [ "$1" -ge 40000 ]; then echo "monthly window"
  else echo "weekly window"; fi
}

# Only a 5-hour window can run out in the middle of a review and refill soon after; gating a longer one would
# block reviews for days.
window_gates_reviews() {
  [ "$1" -gt 0 ] && [ "$1" -le 360 ]
}

describe_window() {
  if [ "$1" = unknown ]; then echo "unknown"
  elif [ "$2" -eq 0 ]; then echo "${1}% used"
  elif [ "$2" -gt $(( $(date +%s) + 86400 )) ]; then echo "${1}% used, resets on $(date -d "@$2" '+%d.%m. %H:%M')"
  else echo "${1}% used, resets at $(date -d "@$2" +%H:%M)"; fi
}

read -r used_percent resets_at window_minutes <<< "$(window_status)"
echo "Codex:     $(window_label "$window_minutes") $(describe_window "$used_percent" "$resets_at")"

if [ "$prompt_bytes" -gt $((max_kilobytes * 1024)) ]; then
  echo "Prompt exceeds ${max_kilobytes} KB. Add --exclude for mechanical files, or raise --max-kb to send it anyway." >&2
  exit 3
fi

if [ "$dry_run" -eq 1 ]; then
  echo "Dry run: Codex was not called."
  exit 0
fi

lock_directory="$HOME/.codex/codex-review.lock"
waited_seconds=0
until mkdir "$lock_directory" 2>/dev/null; do
  lock_owner="$(cat "$lock_directory/pid" 2>/dev/null || true)"
  if [ -n "$lock_owner" ] && ! kill -0 "$lock_owner" 2>/dev/null; then
    rm -rf "$lock_directory"
    continue
  fi
  if [ "$waited_seconds" -ge $((wait_minutes * 60)) ]; then
    echo "Not started: another Codex review was still running after $wait_minutes minutes." >&2
    exit 5
  fi
  [ "$waited_seconds" -eq 0 ] && echo "Waiting for another Codex review to finish..."
  sleep 15
  waited_seconds=$((waited_seconds + 15))
done
echo $$ > "$lock_directory/pid"
trap 'rm -rf "$lock_directory"' EXIT

read -r used_percent resets_at window_minutes <<< "$(window_status)"
if [ -n "$since" ]; then allowed_percent="$max_used_rereview"; else allowed_percent="$max_used_first"; fi
if [ "$ignore_budget" -eq 0 ] && [ "$used_percent" != unknown ] && window_gates_reviews "$window_minutes" &&
  [ "$used_percent" -gt "$allowed_percent" ]; then
  echo "Not started: the 5-hour Codex window is at $(describe_window "$used_percent" "$resets_at"); this review starts only at ${allowed_percent}% or below, so it cannot run out halfway. Run it again after the reset, or pass --ignore-budget." >&2
  exit 5
fi

rm -f "$report_file"
"$codex_command" exec -s read-only -m "$model" -c "model_reasoning_effort=\"$effort\"" -o "$report_file" < "$prompt_file" > "$log_file" 2>&1 || true

if [ ! -s "$report_file" ]; then
  if grep -qiE 'out of credits|usage limit|rate limit reached' "$log_file"; then
    echo "Codex stopped because the usage limit was reached; the tokens spent on this run are lost." >&2
  fi
  echo "Codex produced no report. Log tail ($log_file):" >&2
  tail -20 "$log_file" >&2
  exit 4
fi

mkdir -p "$state_directory"
echo "$head_full" > "$reviewed_file"
cp "$report_file" "$previous_report_file"

session_id="$(grep -oiE 'session id: *[0-9a-f-]{36}' "$log_file" | head -1 | grep -oE '[0-9a-f-]{36}' || true)"
if [ -n "$session_id" ]; then
  session_file="$(ls "$HOME"/.codex/sessions/*/*/*/rollout-*"$session_id".jsonl 2>/dev/null | head -1 || true)"
  if [ -n "$session_file" ]; then
    window_percent="$(grep -oE '"primary": *\{"used_percent": *[0-9.]+' "$session_file" | tail -1 | grep -oE '[0-9.]+$' || true)"
    window_minutes="$(grep -oE '"primary": *\{"used_percent": *[0-9.]+, *"window_minutes": *[0-9]+' "$session_file" | tail -1 | grep -oE '[0-9]+$' || echo 0)"
    model_calls="$(grep -c '"type": *"token_count"' "$session_file" || true)"
    echo "Usage:     $model_calls model calls, $(window_label "${window_minutes:-0}") now at ${window_percent:-?}%"
  fi
fi
echo "Log:       $log_file"
echo "Report:    $report_file"
echo "----- Codex report -----"
cat "$report_file"
echo
