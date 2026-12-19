---
name: dotnet-build
description: Merge the toolkit's shared .NET build settings (Directory.Build.props and .targets, .editorconfig, banned symbols) into the current repository, keeping its own project values, then fix what the stricter rules report. Run only when the user types /dotnet-build.
disable-model-invocation: true
---

# Merge the shared .NET build settings

`template/`, next to this file, holds the shared settings. This command brings a repository in line with them: the first
time it adopts them, and later it applies only what changed in the template. Keep the work in a worktree and follow
`code-design`, `dotnet`, `testing` and `nunit` for every fix.

## 1. Compare

Read the template, then the repository's `Directory.Build.props`, `Directory.Build.targets`, `Directory.Packages.props`,
`.editorconfig`, every `.csproj`, the `GlobalUsings.cs` files and the pipeline's restore, build and test steps. Search the
subfolders too: MSBuild stops at the nearest `Directory.Build.props`, `.targets` and `Directory.Packages.props`, and a
nested `.editorconfig` overrides the root one. If nothing differs, say so and stop.

## 2. Merge

| File | How |
|---|---|
| `Directory.Build.props` | The first `PropertyGroup` holds the repository's values; everything below it is the template's, unchanged |
| `Directory.Build.targets`, `BannedSymbols.txt`, `BannedSymbols.Tests.txt` | The template's; repository additions stay at the end |
| `.editorconfig` | The template's; repository-only sections stay at the end |
| `Directory.Packages.props` | Add a version for each package the targets file references that has none: the current stable release |

- **Repository values**: `TargetFramework`, `Product`, `Authors`, `RepositoryUrl`, `CopyrightHolder`, `CopyrightStartYear`,
  and any setting the template doesn't know, such as `RuntimeIdentifier`. Replace every placeholder of the template.
  `<Version>` stays where the release tooling reads it.
- **A nested build file** that still has settings of its own imports the one above it as its first line; one left empty is
  deleted. The same import works for `.targets` and `Directory.Packages.props`, with the file name changed:
  `<Import Project="$([MSBuild]::GetPathOfFileAbove('Directory.Build.props', '$(MSBuildThisFileDirectory)../'))" />`.
- **A setting that contradicts the template** is listed for the user with its reason, if one is written down, and the user
  decides. Never drop or keep one silently. The guard in the targets file cannot see all of them, so search for `NoWarn`,
  `#pragma warning disable`, lowered severities in any `.editorconfig` or `.globalconfig`, and
  `ImportDirectoryBuildProps` / `ImportDirectoryBuildTargets` set to `false`.
- **Remove the copies** the shared files replace: properties and test packages in `.csproj` files, `Using` items and
  `GlobalUsings.cs` lines, and the description of these settings in `AGENTS.md` / `CLAUDE.md`, which names this
  command instead.
- Test projects are recognised by a name ending in `.Tests`.
- Commit the lock file of every project: the pipeline restores in locked mode (`TF_BUILD`).

## 3. Fix what the rules report

Build in Release and fix the cause of each diagnostic. Never add a `NoWarn`, a `#pragma` or a lowered severity to get
through. When a rule is wrong for every project, propose changing it in the template, with the reason in its
`.editorconfig` line.

## 4. Verify

- `dotnet restore --locked-mode`, a Release build with 0 warnings, and all tests.
- `dotnet pack` for a package: its documentation file is included and no analyzer or test package is a dependency.
- Once per repository, see the rules fail the build: a temporary `DateTime.Now`, an unused using, and
  `-p:AnalysisMode=Default`. Remove the temporary code.

## 5. Report

What was added, what stayed as a repository value, which contradictions the user decided, and which diagnostics were
fixed. Commit the settings and each kind of fix separately.
