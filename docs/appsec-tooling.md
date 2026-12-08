# Application security testing: tools and trade-offs

Data security protects the data at rest and in transit. Application security
stops the application itself from leaking it. The working pipeline for this
lives in [ozy31/k8s-supply-chain-security](https://github.com/ozy31/k8s-supply-chain-security)
(see its `docs/security-testing.md`); this page explains the choices.

## The three main types

| | SAST: Static Application Security Testing | SCA: Software Composition Analysis | DAST: Dynamic Application Security Testing |
|---|---|---|---|
| Looks at | Our own source code, without running it | Third-party dependencies (lock files, images) | The running application, from outside over HTTP |
| Finds | Injection, hardcoded secrets, unsafe APIs, weak crypto | Known CVEs, risky licences | Missing security headers, XSS, exposed endpoints, cookie flags, TLS issues |
| Runs | On every pull request | On pull requests, every build, and nightly | After deploy to staging |
| Strength | Early and points to the exact line | Covers code we did not write | Finds what is really exploitable; few false positives |
| Weakness | Many false positives; blind to runtime config | Noisy without reachability | Late; does not point to the line |

Related: **IAST** (Interactive AST) instruments the running app with an agent;
**RASP** (Runtime Application Self-Protection) blocks attacks in production;
**secret scanning** finds committed credentials; **IaC scanning** (Checkov in
this repo) finds insecure infrastructure settings.

## Tool choices

| Need | Chosen | Alternatives | Why |
|---|---|---|---|
| SAST | Semgrep (custom rules with tests) + CodeQL | SonarQube, Checkmarx, Veracode, Snyk Code | Semgrep rules are readable YAML and can be unit-tested, so we can encode our own patterns. CodeQL adds deep data-flow analysis for free on GitHub. Commercial tools add support and dashboards at significant cost. |
| SCA | govulncheck + GitHub dependency review | Trivy, Snyk Open Source, Mend, Dependabot alerts | govulncheck checks **reachability**: it only reports CVEs in functions we actually call, which cuts noise. Dependency review blocks a PR that adds a vulnerable package. |
| Image scan + SBOM | Trivy, Syft | Grype, Defender for Containers | Fast, offline-capable, one tool for OS and language packages. |
| Secrets | gitleaks (pre-commit + CI) | TruffleHog, GitHub push protection | Runs locally before the secret ever leaves the laptop. |
| DAST | OWASP ZAP baseline | ZAP full scan, Burp Suite, Nuclei, StackHawk | Baseline is passive, so it is safe to run on every deploy. Active scans send attack payloads and belong in staging only. |
| IaC | Checkov + tflint | Trivy config (former tfsec), KICS | Checkov has the broadest Azure coverage and supports inline skips with a reason. |

## How findings are handled

- **Gate on new findings only.** Existing debt goes to a backlog; the build
  fails when a change *adds* a high or critical finding.
- **Exceptions expire.** Every exception has an owner, a reason and an expiry
  date; CI fails when an exception expires. Inline skips (like the Checkov skips
  in this repo) always carry the reason next to them.
- **Tune instead of muting.** A noisy rule is fixed or removed, and custom rules
  have tests (`semgrep test`).
- **Pin the scanner, not just the action.** The first CI run of this repo used
  a marketplace Checkov action whose pinned release still shipped Checkov 2.0
  from 2022, so results differed from the local 3.x run. CI now installs an
  exact Checkov version and runs gitleaks from a pinned image, so local and CI
  results match and upgrades are deliberate.
- **Measure.** False-positive rate and mean time to remediate (MTTR) per
  severity show whether the tools help or just add noise.

## Where each one sits

```
pre-commit   pull request              build                     deploy (staging)     runtime
gitleaks  -> Semgrep, CodeQL        -> govulncheck, Trivy     ->  Kyverno admission -> Defender for Cloud
             dependency review         SBOM (Syft), cosign sign   OWASP ZAP baseline    logs + alerts
             Checkov, tflint
<- earlier and cheaper ................................................ later, but proves exploitability ->
```
