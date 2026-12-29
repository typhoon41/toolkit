# Adopting code analysis in a project

A checklist for wiring a project (Claude can follow it). Steps 2–4 are done once and shared by every project that
follows; step 5 is per repository. Placeholders: `<org>` and `<project>` are the Azure DevOps organization and
project, `<owner>/<repo>` the GitHub repository.

## 1. Prerequisites

- The repository is on GitHub and builds in an Azure DevOps project.
- A **GitHub service connection** in `<project>` that can read `typhoon41/toolkit`, for the `toolkit` resource.
  A project using `release/` already has one: reuse it. Otherwise: **Project settings → Service connections →
  New service connection → GitHub → Grant authorization (OAuth) or Personal Access Token** → name it (e.g. after
  the GitHub owner) → tick **Grant access permission to all pipelines** → **Save**.
- Free use needs a public GitHub repository and, for unlimited agent minutes, a public Azure DevOps project
  ([README](../README.md#free-or-paid)). A private repository: see §6 first.

## 2. Once per Azure DevOps organization

**Organization settings → Extensions → Browse marketplace**, install into `<org>`:

1. **SonarQube Cloud** (publisher SonarSource): the `SonarCloudPrepare/Analyze/Publish` tasks. Skip it when no
   project uses `sonarCloud`.
2. **SARIF SAST Scans Tab** (publisher Microsoft DevLabs): the *Scans* tab on each run.

## 3. Once per GitHub owner: the code scanning token

GitHub → avatar → **Settings → Developer settings → Personal access tokens → Fine-grained tokens → Generate new
token**:

- **Token name** `code-analysis-sarif`; **Expiration** 1 year at most, with a reminder to rotate it (§3 again, then
  update every variable group that holds it).
- **Resource owner** `<owner>`; **Repository access → Only select repositories** → every repository that runs the
  analysis.
- **Repository permissions → Code scanning alerts → Read and write**. Nothing else (Metadata: Read is added by
  itself).
- **Generate token** and copy it; GitHub shows it once.

A later repository: open the token → **Edit → Repository access** → add it → **Update**. The value doesn't change.

## 4. Once per Azure DevOps project

1. **Pipelines → Library → + Variable group**: name `code-analysis` (or your `variableGroup`), **+ Add** variable
   `GitHubSarifToken` with the token from §3, click the **lock** icon to make it secret → **Save**. Leave
   *Allow access to all pipelines* off; each pipeline is authorized on its first run (§5.4).
2. With `sonarCloud`: get a token at **sonarcloud.io → avatar → My Account → Security → Generate Tokens** (name it
   after the Azure DevOps project), then **Project settings → Service connections → New service connection →
   SonarQube Cloud** → paste the token → **Verify** → name `SonarCloud` (or your `sonarCloud.serviceConnection`) →
   tick **Grant access permission to all pipelines** → **Save**.

## 5. Per repository

1. **GitHub → `<owner>/<repo>` → Settings → Advanced Security** (*Code security and analysis* in older layouts):
   - **CodeQL analysis → Set up → Default** → keep the detected languages → **Enable CodeQL**. It also turns
     code scanning on, which the SARIF upload needs (without it the upload answers 403 or 404).
   - **Secret Protection / Secret scanning → Enable**, then **Push protection → Enable**.
   - Dependabot alerts, security updates and version updates are not needed: OSV-Scanner, `npm audit` and the
     NuGet check report the same advisories without opening issues or pull requests.
2. **SonarQube Cloud** (with `sonarCloud`): sonarcloud.io → **Log in with GitHub** → **+ → Analyze new project**.
   The first time for `<owner>`: **Import an organization** → choose `<owner>` → **Free** plan → install the
   SonarQube Cloud GitHub app with access to the repositories to analyse. Then pick `<repo>` → **Set up** → new
   code: **Previous version** → **Create project**. In the project: **Administration → Analysis Method** → turn
   **Automatic Analysis** off (it rejects CI analysis while on) → choose **With Azure DevOps Pipelines**. The
   **Information** page shows the organization key and project key for the YAML.
3. **The pipeline file**: copy the matching [example](../examples/) to e.g. `Deployment/code-analysis.yml`, set
   the `endpoint` to the connection from §1 and fill in the parameters ([README](../README.md#parameters-templatesstagescode-analysisyml)).
   Commit it on a branch.
4. **The pipeline**: Azure DevOps → **Pipelines → New pipeline → GitHub (YAML)** → `<owner>/<repo>` → **Existing
   Azure Pipelines YAML file** → choose the branch and the file → **Save** (not Run) → **⋮ → Rename/move** to
   `code-analysis`. To move an existing pipeline to the file instead: **Edit → ⋮ → Settings → YAML file path**.
   Then **Run pipeline** on the branch. The first run waits for permission to use the `code-analysis` group and
   the `SonarCloud` connection: open the run → **View → Permit** for each.
5. **Triggers**: **Edit → ⋮ → Triggers** must not define a schedule and must leave **Override the YAML scheduled
   trigger** unchecked, or the YAML schedules are ignored. Schedules start once the file is on `main`.

## 6. Private repositories

- `githubCodeScanning: false`: GitHub code scanning needs GitHub Advanced Security on a private repository. Skip
  §3, §4.1 and the CodeQL part of §5.1; results stay in the *Scans* and *Summary* tabs.
- Leave `sonarCloud` out unless the SonarQube Cloud organization is on a paid plan; skip §4.2 and §5.2.
- A private Azure DevOps project has 1,800 free agent minutes a month: consider `skipTools: [ mutation ]` or a
  longer weekly interval.

## 7. First run and tuning

1. Run the pipeline manually (a manual run includes the weekly jobs) and check every job finished. Report-only
   tools end *succeeded with issues* when they find something; that is expected.
2. Read the results ([README](../README.md#where-the-results-are)). Silence false positives where the tool reads them,
   in the repository: `.gitleaks.toml` (allowlist), `.semgrepignore`, a `knip.json`, `stryker-config.json`
   (thresholds), `.zap/rules.tsv` (`<rule id>\tIGNORE|WARN|FAIL\t<comment>`), `lighthouserc.json` (assertions),
   or dismiss the alert in GitHub code scanning with a reason.
3. Once a tool is clean, add it to `blockingTools` so a new finding fails the run.

## 8. Troubleshooting

| Symptom | Cause and fix |
|---|---|
| Upload to GitHub code scanning: HTTP 403 | The token lacks *Code scanning alerts: Read and write* or the repository (§3), or it expired |
| Upload: HTTP 404 | Code scanning is off for the repository (§5.1), or the token can't see it |
| Warning "GitHubSarifToken is not set" | The variable group lacks the variable, or the pipeline wasn't permitted to use the group (§5.4) |
| SonarQube Cloud: "You are running CI analysis while Automatic Analysis is enabled" | Turn Automatic Analysis off (§5.2) |
| SonarQube Cloud: "Project not found" | The `organization`/`projectKey` in the YAML differ from the **Information** page |
| Warning "The front-end tests did not run" | Set `node.coverageCommand` to the command that runs them with coverage |
| `Test-CodeChange.ps1` or `New-AnalysisSummary.ps1` not found | The toolkit is a fork with another name: set `toolkitPath` to `$(Build.SourcesDirectory)/<fork name>` |
| No scheduled runs | A UI trigger overrides the YAML (§5.5), or the file isn't on `main` yet |
| Warning "The run keeps its default name" | No CI run of `main` with its own `name:` yet, or the main pipeline is in another Azure DevOps project ([README](../README.md#run-names)) |
| The weekly run did nothing | Expected when the *Change gate* log shows 0 commits in the window under `changePaths` |
| InspectCode fails to load a project | Point `dotnet.inspectCodeSolution` at a solution or filter without it |
