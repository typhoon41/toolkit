# Adding a tool

Commits follow [../../release/docs/CONTRIBUTING.md](../../release/docs/CONTRIBUTING.md); template parameters stay
backward compatible (AGENTS.md).

1. **A job template** `templates/jobs/<tool>.yml`: checkout through `release/templates/steps/checkout.yml`, SDKs
   through `steps/install-sdks.yml`, the tool's version as a parameter with a pinned default. A Linux-only tool
   uses `ubuntu-latest`; a tool that builds the project uses the `pool` parameter.
2. **A name** in kebab case, the one `skipTools` and `blockingTools` use, listed in the stage template's header
   comment and the README table.
3. **Its condition** in `templates/jobs/analysis-jobs.yml`: the stack it needs (`dotnet.solution`, `node.path`,
   `siteUrl`) and `not(containsValue(parameters.skipTools, '<tool>'))`. A weekly tool adds
   `condition: and(succeeded(), eq(variables['AnalysisIsWeekly'], 'True'))` to its job.
4. **Its results**: a tool that writes SARIF names the file `<tool>.sarif`, exits 0 on findings and ends with
   `steps/publish-sarif.yml`; the Report stage uploads it, counts it and gates it. Any other tool fails its step on
   findings, with `continueOnError` unless it is blocking, and publishes its report as an artifact.
5. **Its job result** in the `AnalysisJobResults` list of `templates/jobs/report.yml`.
6. **Script logic** goes into `module/AnalysisTooling/Functions/<Folder>/<Verb-Noun>.ps1` with a Pester test in
   `tests/`; `Invoke-ScriptAnalyzer` must stay clean.
