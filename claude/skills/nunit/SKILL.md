---
name: nunit
description: NUnit specifics on top of the testing skill - Fixture-suffixed classes, the constraint model, one whole-object comparison through a ShouldEqual extension over UsingPropertiesComparer, Data records and Source classes for TestCaseSource rows, an in-memory API host per fixture, parallel fixtures and cancellation tokens. Apply whenever writing, refactoring or reviewing an NUnit test project.
---

# NUnit

The `testing` skill sets the shape of every test; this skill adds how NUnit expresses it.

## Fixtures

- **One fixture per file, named `<Subject>Fixture`**. Public classes are discovered without `[TestFixture]`, so don't
  add it unless it carries arguments. Every test method still needs `[Test]` or `[TestCaseSource]`: NUnit has no
  name-based discovery.
- A shared expensive resource (an in-memory API host) is a `private readonly` field of the fixture, disposed in
  `[OneTimeTearDown]`. Tests in a fixture share it, so each test creates its own data.
- Pass `TestContext.CurrentContext.CancellationToken` to every awaited I/O call.

## The in-memory API host

- **One host per fixture.** Each host owns everything it writes: its own in-memory database name, mail pickup folder
  and log file, so parallel fixtures never share state.
- The host runs in a dedicated environment (`Test`) whose settings live in the test project's
  `appsettings.Test.json`, with fake values only. Production-only edges (captcha, server-side rendering processes)
  stay off there; mail and published events go through recording decorators the tests read back.
- Under VSTest the entry assembly is `testhost`: an API that loads `<entry assembly>.xml` (Swagger XML comments)
  needs the test project to copy the API's documentation file to `testhost.xml` after each build.

## Comparing the outcome

- **Constraint model only**, never the classic asserts.
- The single assertion `testing` requires compares whole objects through one extension in the test project, so a
  test never repeats the comparer boilerplate:

  ```csharp
  public static void ShouldEqual<T>(this T actual, T expected) =>
      Assert.That(actual, Is.EqualTo(expected).UsingPropertiesComparer());
  ```

  A behavior that only promises two results differ gets the matching `ShouldDiffer(other)`; add an extension like
  these rather than repeating a constraint chain in tests.

  The outcome is a named record built from what the act produced (status code, stored rows, sent emails, published
  events); the expected value is the same record from its expected-outcome builder:
  `stored.ShouldEqual(StoredOrder.ExpectedFor(order))`.
- No anonymous projections as the outcome. NUnit's multiple-assert scopes are `Assert.EnterMultipleScope` and
  `Assert.Multiple`.

## Rows

- **Parameterized tests use a `*Data` record and a `*Source` class**, never inline `[TestCase]` rows:
  - `<Concept>Data` is a record holding one row's values, its expected value included
    (`StartTimeData(TimeOnly Start, HttpStatusCode Expected)`).
  - `<Concept>Source` has one `static IEnumerable<TestCaseData> Cases`, used as
    `[TestCaseSource(typeof(StartTimeSource), nameof(StartTimeSource.Cases))]`, with a readable `SetName` /
    `SetArgDisplayNames` per row.
  - The test method takes the `Data` record.
- They live in a `Sources/` folder under the fixtures' folder, one type per file.
- Sources run at discovery, before any setup: keep them static and self-contained, and never cache their output in a
  `static readonly` field.

## Parallel runs

- The assembly runs fixtures in parallel: `[assembly: Parallelizable(ParallelScope.Fixtures)]`. Never lower it to
  `None` to hide a clash: make each fixture own its resources (host, database name, files, log path) and each test
  its data.
- Tests inside one fixture share the fixture instance, so they stay sequential unless the fixture is built for
  `[FixtureLifeCycle(LifeCycle.InstancePerTestCase)]`.

## Comments

`/// <summary>` on types and helpers, `/// <remarks>` on a test that needs a reason (for example, it pins behavior
known to be wrong and due to change). No `//` line comments.
