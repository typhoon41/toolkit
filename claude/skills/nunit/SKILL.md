---
name: nunit
description: NUnit specifics on top of the testing skill - Fixture-suffixed classes, collaborators faked with FakeItEasy, the constraint model, one whole-object comparison through a ShouldEqual extension over UsingPropertiesComparer, Data records and Source classes for TestCaseSource rows, an in-memory API host per fixture when testing an API, parallel fixtures and cancellation tokens. Apply whenever writing, refactoring or reviewing an NUnit test project.
---

# NUnit

The `testing` skill sets the shape of every test; this skill adds how NUnit expresses it.

## Fixtures

- **One `internal sealed` fixture per file, named `<Subject>Fixture`**. Classes are discovered without `[TestFixture]`,
  so don't add it unless it carries arguments. Every test method still needs `[Test]` or `[TestCaseSource]`: NUnit has
  no name-based discovery.
- `[SetUp]` holds only what **every** test of the fixture needs. Anything else, the subject and its fakes included, is
  created in the test or by a private factory method, never in a field initialised with `= null!`.
- A shared expensive resource (an in-memory API host) is a `private readonly` field of the fixture, disposed in
  `[OneTimeTearDown]`. Tests in a fixture share it, so each test creates its own data.
- Pass `TestContext.CurrentContext.CancellationToken` to every awaited I/O call.

## Fakes

- **FakeItEasy fakes every collaborator**, delegates included (`A.Fake<ActionExecutionDelegate>()`). Never write a
  recording or stub class for what `A.Fake<T>()` gives in one line. A hand-written fake is only for what FakeItEasy
  cannot reach, such as a sealed class or a non-virtual member.
- **A protected member** is configured by name, for example on a faked `HttpMessageHandler`:
  `A.CallTo(handler).Where(call => call.Method.Name == "SendAsync").WithReturnType<Task<HttpResponseMessage>>()`.
- Configure only the answers the test depends on: `A.CallTo(() => orders.Find(Orders.Shipped)).Returns(order)`, with
  `A<T>._` for an argument that doesn't matter and `A<T>.That.Matches(...)` for one that does.
- **A call that is itself the behavior** is the test's single assertion, with the expected count coming from the row
  when the test is parameterized (`MustHaveHappened(row.ExpectedSaves, Times.Exactly)`):

  ```csharp
  [Test]
  public async Task SaveConfirmedOrder()
  {
      var unitOfWork = A.Fake<IUnitOfWork>();

      await new OrderConfirmation(unitOfWork).Confirm(Orders.Pending);

      A.CallTo(() => unitOfWork.SaveChangesAsync(A<CancellationToken>._)).MustHaveHappenedOnceExactly();
  }
  ```

- **A call that is part of a larger outcome** is read from `Fake.GetCalls(fake)` into the outcome record and compared
  with everything else by `ShouldEqual`, never asserted beside it. Only a call that is behavior belongs there, not one
  that fetched something the outcome already shows.

## An in-memory API host

When the tests host an ASP.NET Core API in process:

- **One host per fixture.** Each host owns everything it writes: its own database (a unique in-memory database name,
  or its own disposable real one), mail pickup folder and log file, so parallel fixtures never share state.
- The host gets fake settings only (from a test environment, the factory's configuration overrides, or both).
  Production-only edges stay off: register a fake for each in the host's container. A recording decorator is only for
  an edge that must also really run, such as published events whose handlers the test depends on.
- A host derived from `WebApplicationFactory` cleans up by overriding `Dispose(bool)`, never by declaring
  `IDisposable` again.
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

  A behavior that only promises two results differ gets the matching `ShouldDiffer(other)`, and an act expected to
  throw is captured in a lambda (`Action act = () => account.Deposit(Amounts.Negative);`) and checked by a
  `ShouldThrow<TException>()`; add an extension like these rather than repeating a constraint chain in tests.

  The outcome is a named record built from what the act produced (status code, stored rows, sent emails, published
  events); the expected value is the same record from its expected-outcome builder:
  `stored.ShouldEqual(StoredOrder.ExpectedFor(order))`.
- No anonymous projections as the outcome. NUnit's multiple-assert scopes are `Assert.EnterMultipleScope` and
  `Assert.Multiple`.

## Rows

- **Parameterized tests use a `*Data` record and a `*Source` class**, never inline `[TestCase]` rows:
  - `<Concept>Data` is a record holding one row's values, its expected value included
    (`QuantityData(int Quantity, HttpStatusCode Expected)`).
  - `<Concept>Source` has one `static IEnumerable<TestCaseData> Cases`, used as
    `[TestCaseSource(typeof(QuantitySource), nameof(QuantitySource.Cases))]`, with a readable `SetName` /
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
