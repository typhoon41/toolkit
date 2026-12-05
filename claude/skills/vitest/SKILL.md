---
name: vitest
description: Vitest specifics on top of the testing skill - describe and it naming, it.each with named input objects and $field titles, one toEqual on an outcome object, long row lists in sources/ classes, a faked clock, TypeScript-only tests. Apply whenever writing, refactoring or reviewing a *.spec.ts file run by Vitest.
---

# Vitest

The `testing` skill sets the shape of every test; this skill adds how Vitest expresses it. `typescript` applies to
spec and source files.

## Names

`describe` names the unit and `it` reads as the rest of the sentence:
`describe('CalendarDate')` + `it('moves $day back to Monday $monday')`.

## The one expectation

- One `expect` per test. When the behavior has several observable parts, build one plain object from them (a small
  `stateOf(...)` helper when several tests need it) and compare it once with `toEqual`.
- `toMatchObject` only when the row deliberately pins a subset of the outcome.

## Rows

- **Tests that differ only in values are one `it.each`** over named input objects, never repeated `it` blocks or
  positional arrays. The title interpolates the fields:
  `it.each([{ time: '13:40', slot: 10 }])('maps $time to slot $slot', ({ time, slot }) => ...)`. A row carries its
  expected value, even when that is a whole state object.
- **Long lists move out**: more than about five rows, or any list in a spec that is already large, goes to
  `sources/<unit>.source.ts` beside the spec, as a `static readonly` member of a `<Unit>Source` class
  (`CalendarDateSource.mondays`). The app's tsconfig excludes `**/sources/**` and the spec tsconfig includes it, so
  sources never reach the production build.
- A repeated act with a count (click twice) is a recursive or reducing helper in the spec, never a loop in the test
  body.

## Setup

- Shared providers and global setup live in the configured providers and setup files, not in each spec.
- Use a faked clock (`vi.useFakeTimers({ toFake: ['Date'] })` plus `vi.setSystemTime(...)`) instead of computing
  expectations from today, and restore real timers after each test.

## Files

Every test and source is TypeScript. Never add `.js` or `.mjs` test files: they escape the type check. Explanations go
in JSDoc on the helper or class, not in `//` line comments.
