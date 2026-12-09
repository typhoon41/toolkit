---
name: ef-migrations
description: EF Core migration housekeeping - squash a context's migrations into one before its 7th is added (or the project's own limit), only after the user confirms every environment applied the latest one, keeping the oldest migration id so deployed databases see nothing pending. Apply whenever adding, removing, squashing or reviewing an EF Core migration.
---

# EF Core migrations

`dotnet` owns the rule that a schema change ships with its migration. This skill keeps the migrations folder short.

## Squash at 7 migrations

When adding a migration would make it the 7th of its `DbContext` (counted in that context's migrations folder,
wherever the project puts it), merge that context's existing ones into one first. The project's `CLAUDE.md` may set
another limit.

1. **Stop and ask the user** to confirm that every environment (local, test, production, ...) has applied the latest
   migration. Never squash without that answer: a database that is behind silently skips everything folded into the
   merged migration.
2. **Squash the model the latest migration describes, nothing newer.** `dotnet ef migrations
   has-pending-model-changes` must report none before you start. If the model already holds the change that prompted
   the new migration, set that change aside (stash or revert it) first: folded into the oldest id, every existing
   database would treat it as applied and never run it.
3. Note the **oldest** migration id (`<timestamp>_<Name>`). Delete every migration file and the
   `<Context>ModelSnapshot.cs`, then build so the old migrations leave the assembly.
4. `dotnet ef migrations add InitialCreate`, with the `--project` and `--startup-project` the project's `CLAUDE.md`
   documents, plus `--context` and `--output-dir` when the project has several contexts or a custom folder.
5. Rename the two generated files and the `[Migration("...")]` attribute to the oldest id. Every existing database
   already has it in `__EFMigrationsHistory`, so the deploy finds nothing pending.
6. Verify the new snapshot equals the old one, and `has-pending-model-changes` again reports none.
7. Restore the set-aside change and add its migration as usual, as the second one after the merged migration.

Data SQL in the old migrations that only reshaped existing rows is dropped: it has already run everywhere. Reference
or seed data a freshly created database still needs moves into the merged migration (`HasData` or `migrationBuilder`
SQL) or the project's seeding, never away.
