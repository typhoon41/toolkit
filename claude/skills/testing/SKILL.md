---
name: testing
description: Stack-independent rules for automated tests - test levels (unit, integration, system), AAA with one assertion on one outcome object, short behavior names, the duplication ladder (private method, shared builder, code book, source), test data, shared test code roles, folder grouping, few comments, determinism, parallel-safe tests and proving a test can fail. Apply whenever writing, refactoring or reviewing any test, in any language; the nunit and vitest skills add the framework specifics.
---

# Testing

`code-design` applies to test code as to any other code. This skill adds how tests are shaped; framework specifics
are in the `nunit` and `vitest` skills.

## Test levels

- **Unit**: one class or function, with collaborators replaced. Exhaustive rule matrices (every boundary, both sides
  of it, invalid, empty and null input) belong here.
- **Integration**: the real pipeline and container in process, through an in-memory test host (ASP.NET Core
  `WebApplicationFactory`, for example), with out-of-process edges (mail, external HTTP, the clock) replaced and, by
  default, an in-memory database. It proves routing, DI, authorization, validation registration, serialization, error
  translation and orchestration, for representative happy paths and every error contract a client reacts to. An
  in-memory database proves nothing about SQL translation, constraints, collation or transactions. Where one of those
  is the behavior, add a test at this level against a disposable real database (a container); where a rule depends on
  one and has no such test, say so in the project's rule or coverage documentation.
- **System (end to end)**: the deployed app driven like a user, one happy path per user-facing flow plus at most one
  or two business-critical negative cases. Every test creates its own records with unique keys and removes them, even
  after a failure; shared seed data is read-only.
- Write the lowest level that can prove the behavior.

## Shape of a test

- **Arrange, Act, Assert**, separated by blank lines, never by `// Arrange` comments. One behavior per test; Act is one
  statement.
- **Exactly one assertion.** Several assertions, or a multiple-assert scope, are an antipattern. Gather everything the
  behavior affects into one outcome object, build the expected outcome, and compare the two once as whole objects.
- **Behavior, not implementation.** Assert what a caller or collaborator can observe, never internal state or the steps
  taken to get there. Verify a call to a collaborator only when making that call is the behavior (an order is saved, a
  mail is sent), not when it merely fetched something the result already shows.
- **A few to several lines.** A longer test hides setup: apply the duplication ladder.
- **No logic choosing the expectation or the act**: no `if`, ternary, `switch` or `??`. Different cases are rows of one
  parameterized test carrying their expected value.
- **Deterministic**: no wall-clock sleeps or polling without a bounded timeout, no uncontrolled randomness where the
  value affects the outcome, explicit culture when formatting or parsing, a fixed clock instead of "today" where the
  code under test allows it.
- **Parallel-safe**: a test owns its data (unique keys, its own dates or ranges) and never counts state other tests can
  change. When tests clash in parallel, fix the tests or the shared resource, never serialize the run.

## Names

- Say what the behavior does in **4-5 words** (6-7 at most), in the language's naming style (`RejectEmptyCart` in C#,
  `reject_empty_cart` in Python), without `Should`, `Test` or `When_` prefixes and without underscore-separated
  sections (`Method_Scenario_Result`). A framework that discovers tests by name keeps the prefix it needs: pytest's
  `test_reject_empty_cart`.
- **Don't repeat the context**: a test in a fixture or `describe` about orders doesn't say "Order".
- **No ticket or rule ids**: they carry no domain meaning. Rules link to their tests in one document of the project;
  renaming a test updates it in the same change.

## Duplication ladder

Remove duplication in this order, and always search before adding a step:

1. **Parameterize** tests whose bodies differ only in values into one test with named rows.
2. **A private method** in the test file, only after searching the other test files: a method with the same signature
   or behavior elsewhere is promoted to step 3 instead of copied.
3. **A shared builder or helper** in the test project, for inputs (request bodies, entities) and for expected
   outcomes. A builder starts from valid defaults and exposes only what a test changes.
4. **A code book** for a recurring named value or object (see Test data).
5. **A source** for a case set too long to read inline or shared between tests.

## Test data

- **Builders** produce valid objects by default; a test states only the values that matter to it. Build invalid input
  directly.
- **Code books**: one static class per domain concept (`Currency`, `Language`, `OrderStatus`) whose members are named
  for their meaning (`Euro`, `English`, `Shipped`), never for the test that first needed them. Members are constants or
  expression-bodied, returning a fresh object on every access: never cache a mutable object in a static
  field. Promotion: inline while one test needs it, a test-file member when that file reuses it, a code book once a
  second file needs it.
- **Sources** hold data only, no assertion logic, and are computed without depending on setup that runs later.
- Unique values (emails, names) come from one builder, so parallel tests never collide.

## Shared test code

Integration and system tests share code by role, each role in its own folder:

| Role | Holds |
|---|---|
| Host | The in-memory host or app driver, recording replacements for the out-of-process edges, the comparison extensions |
| Actors | Who uses the system (a visitor, a signed-in clerk, an administrator), each exposing the actions that user takes |
| Readers | Reading state back (stored records, a rendered page) for the outcome |
| Requests | Builders for input bodies and wire-format helpers |
| Outcomes | The outcome records tests compare, with their expected-outcome builders, grouped by feature |
| Code books | Named domain values (see Test data) |

A test reads as an actor acting and a reader collecting the outcome; it never builds raw requests or queries inline.

## Files and folders

- Test files mirror what they test and group by feature.
- **Group a folder into subfolders by function once it grows** past a screenful of files: tests, their sources, and
  the shared test code roles above. Namespaces or import paths follow the folders.

## Comments

Keep comments rare. Needing many means the test or helper is unclear, too complex or doing too much: rename, extract
or simplify instead. What stays is a documentation comment on the type or member (XML `<summary>` / `<remarks>`,
JSDoc), never a loose line comment.

## Proving a test can fail

A test that never failed proves nothing. When adding or reshaping one, break the code or the expected value it pins
once (a single-character change), watch it go red, and revert.
