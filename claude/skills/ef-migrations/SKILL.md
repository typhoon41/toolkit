---
name: ef-migrations
description: EF Core migration housekeeping - squash the migrations into one before the 7th is added, only after the user confirms every environment applied the latest one, keeping the oldest migration id so deployed databases see nothing pending. Apply whenever adding, removing, squashing or reviewing an EF Core migration.
---

# EF Core migrations

`dotnet` owns the rule that a schema change ships with its migration. This skill keeps the migrations folder short.

## Squash at 7 migrations

When adding a migration would make it the 7th in the `Migrations/` folder, merge the existing ones into one first.

1. **Stop and ask the user** to confirm that every environment (local, test, production, ...) has applied the latest
   migration. Never squash without that answer: a database that is behind silently skips everything folded into the
   merged migration.
2. Note the **oldest** migration id (`<timestamp>_<Name>`). Delete every migration file and the
   `<Context>ModelSnapshot.cs`, then build so the old migrations leave the assembly.
3. `dotnet ef migrations add InitialCreate`, with the `--project` and `--startup-project` the project's `CLAUDE.md`
   documents.
4. Rename the two generated files and the `[Migration("...")]` attribute to the oldest id. Every existing database
   already has it in `__EFMigrationsHistory`, so the deploy finds nothing pending.
5. Verify the new snapshot equals the old one, and `dotnet ef migrations has-pending-model-changes` reports none.

Data SQL in the old migrations that only reshaped existing rows is dropped: it has already run everywhere. Reference
or seed data a freshly created database still needs moves into the merged migration (`HasData` or `migrationBuilder`
SQL) or the project's seeding, never away.
