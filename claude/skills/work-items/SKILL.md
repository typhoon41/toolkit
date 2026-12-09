---
name: work-items
description: Linking work to its Azure Boards ticket when there is one - find or ask for the ticket number before starting, then add an AB#<id> footer to every commit and put AB#<id> first in the PR description; no ticket means no link. Apply when the project's CLAUDE.md says its work is tracked on Azure Boards, or the user names an AB# ticket, whenever starting a task, writing a commit message, or opening or editing a pull request.
---

# Azure Boards work items

GitHub links a commit or a pull request to an Azure Boards ticket through an `AB#<id>` mention. A ticket is not
required: work without one goes ahead unlinked.

## Before starting

Settle which ticket the work belongs to, if any:

1. If the project's `CLAUDE.md` names the ticket for this work, use it.
2. Else, if a tool that searches Azure Boards work items is available, search the board for the ticket that matches
   the task.
3. Otherwise, or if no single ticket clearly matches, **ask the user for the ticket number**. Never guess, and never
   reuse a number from unrelated work.
4. If the user says there is no ticket, or not to link this work, add no `AB#` mention anywhere. That is a valid
   answer, not a gap to fill later.

Ask once per piece of work (a branch or PR), not once per commit.

## Commits

With a ticket, the `conventional-commits` subject stays unchanged and the link goes in a footer after a blank line.
The subject feeds the release notes, so it never carries the number:

```
fix(orders): keep the discount when editing an order

AB#<id>
```

Every commit on a linked branch carries the footer, docs and chore commits included, so each commit stays linked when
it is rebased or cherry-picked. A squash commit stays linked only if its final message keeps the `AB#<id>` footer. A
commit already pushed without it stays as it is; rewriting pushed history is the user's call.

## Pull requests

With a ticket, the PR description starts with `AB#<id>` on its own line, then a blank line and the paragraph on what
changed and why.
