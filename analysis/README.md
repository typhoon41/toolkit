# analysis

Scheduled code analysis for Azure Pipelines, built from free tools: one stage template that a project configures
for its stack (back end, front end or both) and runs daily and weekly, only when its code changed.

- Setting it up in a project: [docs/ADOPTING.md](docs/ADOPTING.md)
- Adding a tool: [docs/CONTRIBUTING.md](docs/CONTRIBUTING.md)
- Pipelines to copy: [examples/](examples/) (`fullstack`, `backend`, `frontend`)

## What runs

What a project passes decides what runs; there is no profile switch.

| Tool (name in `skipTools` / `blockingTools`) | Runs when | Daily | Weekly | Results |
|---|---|:-:|:-:|---|
| Build, tests with coverage, SonarQube Cloud (`quality`) | `dotnet` or `node`; front-end tests only with `node.coverageCommand`; SonarQube Cloud with `sonarCloud` | ✓ | ✓ | Code Coverage tab, SonarQube Cloud |
| JetBrains InspectCode, the free ReSharper CLI (`inspectcode`) | `dotnet` | ✓ | ✓ | code scanning, Scans tab |
| Vulnerable and outdated NuGet packages (`dotnet-packages`) | `dotnet` | ✓ | ✓ | log, warning on the run |
| `npm audit`, production dependencies, high and up (`npm-audit`) | `node` | ✓ | ✓ | log |
| knip: unused files, exports, dependencies (`knip`) | `node` | ✓ | ✓ | log |
| OSV-Scanner: vulnerabilities in every lock file (`osv-scanner`) | always | ✓ | ✓ | code scanning, Scans tab |
| Gitleaks: secrets in the whole history (`gitleaks`) | always | ✓ | ✓ | code scanning (redacted), Scans tab |
| Semgrep CE: OWASP Top 10 + stack rules (`semgrep`) | always | ✓ | ✓ | code scanning, Scans tab |
| Stryker.NET / `node.mutationCommand` (`mutation`) | `dotnet.testProjects` / `node.mutationCommand` | | ✓ | `mutation` artifact (HTML) |
| OWASP ZAP baseline, passive (`zap`) | `siteUrl` | | ✓ | `zap` artifact (HTML, JSON) |
| Lighthouse CI (`lighthouse`) | `siteUrl` | | ✓ | `lighthouse` artifact, temporary public link in the log |

CodeQL and GitHub secret scanning are repository settings, not pipeline jobs (ADOPTING.md §5). Tool versions are
pinned in the job templates and installed during the run, so a project adds no tooling packages; it adds only what
its own tests need to report coverage (`coverlet.collector`, a Vitest or Jest coverage provider).

All tools are report-only until named in `blockingTools`. SARIF tools (InspectCode, OSV-Scanner, Gitleaks,
Semgrep) then fail the Report stage on an error or a warning; the others fail their own job.

## When it runs

The project's pipeline holds the schedules (templates can't), as in the examples:

- **Daily** (`always: false`): Azure Pipelines skips it when the branch has no commit since the last successful
  scheduled run.
- **Weekly** (`always: true`, display name `weeklyScheduleName`): the *Change gate* stage counts the commits of the
  last `weeklyWindowDays` days under `changePaths` and skips everything else when there are none. `always: false`
  can't do this: Azure tracks the last scheduled run per pipeline, so a daily run would hide the week's changes.
  The weekly run adds the weekly jobs to the daily ones.
- **Manual**: everything, weekly jobs included.

## Run names

A run is named after the last CI run of `releaseBranch`, with a counter per version: `0.10.1.4-analysis.1`,
`0.10.1.4-analysis.2`. That main run counts whatever its result, and the analysed commit can be newer than it. The
main pipeline must be in the same Azure DevOps project and build the same repository.

A pipeline that sets its own `name:` keeps it, unless that name looks like Azure's default (`20261227.1`). Without a
main run to name it after, a run keeps the default name and warns.

## Where the results are

1. **GitHub → Security → Code scanning**: SARIF of InspectCode, OSV-Scanner, Gitleaks and Semgrep, one category
   per tool, next to CodeQL's own alerts; alerts close when fixed and can be dismissed with a reason.
2. **SonarQube Cloud**: quality gate, issues, duplication, coverage and their trends.
3. **The run in Azure DevOps**: *Summary* (findings per tool and severity, each job's result, links), *Code
   Coverage*, *Scans* (all SARIF, with the SARIF SAST Scans Tab extension) and the artifacts.

On a **public** Azure DevOps project, logs and artifacts are public, so treat them as such: Gitleaks redacts
secrets, and ZAP reports what anyone can observe of the site. Code scanning alerts are visible only to people with
write access to the repository.

## Free or paid

| | Public GitHub repository | Private GitHub repository |
|---|---|---|
| GitHub code scanning, CodeQL, secret scanning | free | GitHub Advanced Security (paid): set `githubCodeScanning: false` |
| SonarQube Cloud | free | paid plan: leave `sonarCloud` out |
| Every other tool | free (open source) | free (open source) |

Microsoft-hosted agents are free without a minute limit (10 parallel jobs) for a **public** Azure DevOps project;
a private one gets one free job and 1,800 minutes a month, which the weekly mutation testing can use up.

## Parameters (`templates/stages/code-analysis.yml`)

| Parameter | Default | Meaning |
|---|---|---|
| `dotnet` | `{}` | `solution` (required to enable .NET tools), `version` (`10.x`), `testProjects` (folders; tests with coverage and mutation testing; default: the solution's tests, no mutation), `buildArguments`, `inspectCodeSolution` (another solution or filter for InspectCode), `mutationArguments`, `mutationWindowDays` (Stryker.NET mutates only code changed in that many days, plus code covered by changed tests; any other changed file in the test project, even a lock file, means everything, unless `since.ignore-changes-in` in `stryker-config.json` leaves it out; default: everything), `mutationTimeoutMinutes` (limit per test project; a run that hits it leaves no report; default: only the job's 180 minutes) |
| `node` | `{}` | `path` (folder with `package.json`; required to enable front-end tools), `version` (`22.x`), `coverageCommand` (runs the front-end tests and writes `lcov.info` and `cobertura-coverage.xml`; without it they don't run, and the run warns if `package.json` has a `test` script), `coverageDirectory` (`coverage`, relative to `path`), `mutationCommand` |
| `siteUrl` | `''` | Deployed site for the weekly ZAP baseline and Lighthouse CI |
| `sonarCloud` | `{}` | `organization`, `projectKey` (enables it), `serviceConnection` (`SonarCloud`), `properties` (extra `key=value` lines) |
| `githubCodeScanning` | `true` | Upload SARIF to GitHub code scanning |
| `variableGroup` | `code-analysis` | Group holding the secret `GitHubSarifToken` (only with `githubCodeScanning`) |
| `changePaths` | `[ '.' ]` | What counts as a code change for the weekly gate |
| `weeklyScheduleName` | `Weekly` | Display name of the weekly schedule |
| `weeklyWindowDays` | `7` | The weekly gate's window |
| `releaseBranch` | `refs/heads/main` | The branch whose last CI run names the analysis run ([Run names](#run-names)) |
| `skipTools` | `[]` | Tools to leave out, by the names above |
| `blockingTools` | `[]` | Tools whose findings fail the run |
| `buildSteps` | `[]` | Steps every building job runs first (private feeds, code generation) |
| `pool` | `vmImage: ubuntu-latest` | Pool of the jobs that build the project; the Linux-only tools always use `ubuntu-latest` |
| `toolkitRepository` | `toolkit` | Alias of this repository under `resources.repositories` |
| `toolkitPath` | `$(Build.SourcesDirectory)/toolkit` | Where this repository is checked out. Azure names the folder after the repository, not the alias, so set it only for a fork with another name |

In the dotnet scanner mode SonarQube Cloud analyses only files inside MSBuild projects (an `.esproj` counts). A
front end outside them is left out of that project.

## Layout

Same layers as `release/`: `templates/` (stage → jobs → steps) call `scripts/` (one entry point per step), which
call `module/AnalysisTooling/` (one function per file; Git, GitHub API and pipeline logging come from
`release/module/ReleaseTooling`). Tests: `Invoke-Pester ./tests` from `analysis/`.
