---
name: bpr
description: Ship the session's work as a pull request - move it to a git worktree if it is not in one, commit, push, open a GitHub PR linked to an optional Azure Boards ticket (/bpr 66), then delete the worktree folder and the local branch. Run only when the user types /bpr.
argument-hint: "[ticket id]"
disable-model-invocation: true
---

# Branch, pull request, clean up

Run every step in order and stop at the first one that fails, reporting what failed and what is left (worktree path,
branch, stash). Never merge, never force-push, never push to the default branch, never pass `--no-verify`.

## 1. Ticket

`$ARGUMENTS` is an Azure Boards ticket: `66` or `AB#66` both mean ticket 66. With no argument nothing is linked: don't
ask for a ticket and write no `AB#` anywhere.

## 2. Look before moving anything

- `git status --porcelain`, the current branch, and the default branch
  (`gh repo view --json defaultBranchRef -q .defaultBranchRef.name`).
- The session is in a **linked worktree** when `git rev-parse --path-format=absolute --git-dir` differs from
  `--git-common-dir`; otherwise it is in the **main checkout**.
- With no changes and no commits ahead of `origin/<branch>`, stop: there is nothing to ship.

## 3. Move the work into a worktree (main checkout only)

Skip this step in a linked worktree.

1. Take only the files this session changed. If the checkout has other changes too, ask which belong to this work; the
   rest stays where it is.
2. Stash them: `git stash push -u -m "bpr: <slug>" -- <paths>`. The stash is shared by every worktree of the repository.
3. Keep the worktree out of the checkout's status. If `git check-ignore -q .claude/worktrees/` exits non-zero, append
   `.claude/worktrees/` to the file `git rev-parse --path-format=absolute --git-path info/exclude` names. It is local
   to this clone and never committed; say in the report that it was added and that the project's `.gitignore` should
   carry the line instead.
4. Create the worktree:
   - From the default branch: call **EnterWorktree** with `name: <slug>`.
   - From a feature branch already checked out here: `git switch <default>` in the main checkout,
     `git worktree add .claude/worktrees/<slug> <branch>`, then **EnterWorktree** with that `path`.
   - With unpushed commits on the default branch: stop and ask. Moving them means resetting the default branch, which
     is the user's call.
5. In the worktree: `git stash pop`. On a conflict, stop and report; the stash stays in the list.

## 4. Branch name

The work ships from a named branch that is not the default branch. A linked worktree can be on the default branch,
or on no branch at all (`git branch --show-current` prints nothing for a detached `HEAD`):

- On the default branch with commits ahead of `origin/<default>`: stop and ask. Moving them means resetting the
  default branch, which is the user's call.
- Otherwise create a branch for the work: `git switch -c <type>/<kebab-case-summary>`. From a detached `HEAD` this
  keeps every commit made there.

Rename a generated branch (`worktree-*` or similar) to `<type>/<kebab-case-summary>`, the type as in the commit
subjects: `git branch -m feat/weekly-calendar-export`.

## 5. Commit

Load `conventions:conventional-commits` and follow it: one logical change per commit, each staged with explicit paths.
With a ticket, every commit gets an `AB#<id>` footer after a blank line; the subject never carries the number:

```
fix(calendar): keep the week when saving an entry

AB#66
```

With a ticket, commits made before `/bpr` must carry the footer too. This reads the footer of every commit of the PR,
so an `AB#<id>` line in the middle of a message does not count:

```
git -c trailer.separators='#:' log --format='%h %s [%(trailers:key=AB,valueonly,separator=%x2C)]' origin/<default>..HEAD
```

Each commit whose brackets do not hold `<id>` lacks it. If there is any, stop and name them: adding the footer
rewrites history, which is the user's call, and a pushed commit would need a force-push.

A commit hook that fails is a finding to fix, not to skip.

## 6. Push

Check that `git branch --show-current` prints a branch and that it is not the default branch; otherwise stop. Then `git push -u origin <branch>`.

## 7. Pull request

- If `gh pr list --head <branch> --base <default> --state open --json url` finds an open PR, the push already updated
  it. Edit its body only if the ticket line is missing. A closed or merged PR, or one into another base, does not
  count.
- Otherwise run `gh pr create --base <default> --head <branch> --title "<type(scope): description>" --body-file <file>`.
  Write the file under the job or session temp folder, never in the repository.
- The title follows `conventional-commits`. The body is `AB#<id>` on its own line (when there is a ticket), a blank
  line, then one paragraph on what changed and why.

## 8. Clean up

1. Check that `git rev-parse <branch>` equals `git rev-parse origin/<branch>`. If they differ, stop: something is
   unpushed.
2. Remove the worktree folder:
   - If this session entered it with EnterWorktree, call **ExitWorktree** with `action: remove`.
   - Otherwise run `git -C <main checkout> worktree remove <worktree path>`. The main checkout is the first
     `worktree` line of `git worktree list --porcelain`; the parent of `--git-common-dir` is wrong for a submodule or
     a separate git dir. Run it from the main checkout, never from inside the folder: Windows will not delete a folder
     a shell is in.
   - If git refuses because of untracked files, list them and ask before adding `--force`.
3. Delete the local branch and prune: `git -C <main checkout> branch -D <branch>`, then
   `git -C <main checkout> worktree prune`. The remote branch and the PR stay.

If the session itself started inside the removed folder, say that its working folder is gone.

## 9. Report

The PR URL, its title, the branch, the linked ticket (or "not linked"), and whether step 3 added
`.claude/worktrees/` to `info/exclude`.
