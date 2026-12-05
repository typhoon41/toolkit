---
name: vitest
description: Vitest specifics on top of the testing skill - describe and it naming, it.each with named input objects and $field titles, one toEqual on an outcome object, long row lists in sources/ classes, a faked clock, TypeScript-only tests. Apply whenever writing, refactoring or reviewing a test file run by Vitest (*.spec.* or *.test.*).
---

# Vitest

The `testing` skill sets the shape of every test; this skill adds how Vitest expresses it. `typescript` applies to
spec and source files.

## Names

`describe` names the unit and `it` reads as the rest of the sentence:
`describe('PriceFormatter')` + `it('formats $amount as $text')`.

## Comparing the outcome

- The single assertion `testing` requires is one `expect(...).toEqual(...)` on a plain outcome object (built by a
  small `stateOf(...)` helper when several tests need it).
- `toMatchObject` only when the row deliberately pins a subset of the outcome.

## Rows

- **Tests that differ only in values are one `it.each`** over named input objects, never repeated `it` blocks or
  positional arrays. The title interpolates the fields:
  `it.each([{ amount: 1234.5, text: '€1,234.50' }])('formats $amount as $text', ({ amount, text }) => ...)`. A row carries its
  expected value, even when that is a whole state object.
- **Long lists move out**: more than about five rows, or any list in a spec that is already large, goes to
  `sources/<unit>.source.ts` beside the spec, as a `static readonly` member of a `<Unit>Source` class
  (`PriceFormatterSource.amounts`). The app's tsconfig excludes `**/sources/**` and the spec tsconfig includes it, so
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
