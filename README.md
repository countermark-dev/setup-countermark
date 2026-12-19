# setup-countermark

A GitHub Action that installs [Countermark](https://countermark.sh), runs your tests against a data agent, and fails the job when the score is below your gate.

On each run it:

- installs a pinned Countermark version, after checking the release signature (when the release has one) and the sha256 checksum, and caches the binary;
- runs `countermark run` in your repo, with your `countermark.yaml` and tests file;
- writes a job summary: the score, pass, fail and unclear counts, the top failure causes, and what changed since the last run on your default branch;
- uploads the HTML report and the JSON results as an artifact;
- can post the result on the pull request, and updates that comment on every run.

Not released yet. Until then, the examples below show `@v1` in place of a commit.

## Quick start

```yaml
- uses: actions/checkout@<commit>
- uses: countermark-dev/setup-countermark@v1
  with:
    version: 0.2.13
    gate: 75
```

The repo needs a `countermark.yaml` and a tests file from `countermark gen`. Commit both.

## Cost

Every test sends one question to your agent, and some platforms bill for each one. To keep pull requests cheap:

- on pull requests, the action asks a sample of 20 tests by default (`sample: auto`). The sample is picked across every source and kind of question, and is the same sample each time;
- on pushes, schedules and manual runs, it asks every test.

The log says how many questions the run sends before it sends any. Set `sample: 0` to ask every test on pull requests too, or a number to ask that many on every event.

## Inputs

| Input | Default | What it does |
|---|---|---|
| `version` | `0.2.13` | Countermark version to install. Pin it, so a new release can't change your results. |
| `run` | `true` | Set to `false` to only install Countermark and add it to `PATH`. |
| `working-directory` | `.` | Folder with `countermark.yaml` and the tests file. |
| `config` | | Config file, if not `countermark.yaml`. |
| `gate` | | Fail the job below this score. Empty uses `score.gate` from the config. |
| `sample` | `auto` | `auto` asks 20 tests on pull requests and every test otherwise. A number asks that many. `0` asks every test. |
| `args` | | More arguments for `countermark run`, such as `--concurrency 2`. |
| `comment` | `false` | On pull requests, post the result as a comment and update it on later runs. |
| `baseline` | `true` | Compare with the last run on the baseline branch. |
| `baseline-branch` | default branch | Branch whose runs are the baseline. |
| `upload` | `true` | Upload the report and JSON results as the `countermark-report` artifact. |
| `artifact-suffix` | | Added to artifact names, for matrix jobs. |
| `verify-signature` | `auto` | `auto` checks the signature when the release has one. `always` fails without one. `never` checks only the checksum. |
| `release-url` | GitHub releases | Where release files come from. Change it only for a mirror. |
| `archive-dir` | | A folder with a build's archives and `checksums.txt`, used instead of downloading. For testing builds that aren't released. |
| `github-token` | `github.token` | Used for the comment and the baseline download. |

## Outputs

| Output | What it is |
|---|---|
| `version` | The installed version. |
| `path` | Full path to the `countermark` binary. |
| `score` | The score, 0 to 100. |
| `gate-passed` | `true` when the score is at or above the gate. |
| `flip-rate` | With `--repeat` in `args`, the percent of questions whose runs gave different answers. Empty otherwise. |
| `pass`, `fail`, `unclear` | Test counts. |
| `report` | Path to the HTML report. |
| `json` | Path to the JSON results. |

## Exit codes

The action fails the job when the score is below the gate, when the flip rate is above `--min-consistency`, and when Countermark can't finish (a config problem, a missing secret, or an agent it can't reach). The summary and the comment say which. The report and JSON are still uploaded when the score is below the gate.

## Repeated questions

An agent can give different answers to the same question. To check, pass `--repeat` (in the next Countermark release):

```yaml
        with:
          args: --repeat 3 --min-consistency 5
```

Each question is asked 3 times, and passes only if every run is right. The comment adds "Right every time", the flip rate and each question that changed, with every run's answer. `--min-consistency 5` fails the job when more than 5% of questions gave different answers.

## The credit line

The comment ends with a small "Tested with Countermark" link. To leave it out, set `report.credit: false` in `countermark.yaml` (in the next Countermark release).

## Baseline

Runs on the baseline branch (push, schedule or manual runs) save their results as the `countermark-baseline` artifact, kept for 90 days. Other runs of the same workflow download the newest one and show what got better and what got worse. This needs `actions: read`. Until the baseline branch has a run, the summary says there's nothing to compare with yet.

## Secrets

The action reads secrets only from its inputs and the environment. Countermark reads them from `${VAR}` references in `countermark.yaml`; set them on the step with `env:` from your repository's secrets. Keep secrets out of `countermark.yaml`, which is committed.

Neither the action nor Countermark prints a secret's value. When one is missing, the error names the variable, not its value.

Pass secrets with `env:`, never with `with:` or in `args`. Inputs are written to the log. GitHub hides values that come straight from `secrets`, but not values built from them.

When a variable the config names isn't set, Countermark stops before asking anything, with exit code 2.

## Workflows

### Pull request check on a sample

```yaml
name: countermark
on:
  pull_request:

permissions:
  contents: read
  actions: read          # download the baseline
  pull-requests: write   # comment on the pull request

jobs:
  countermark:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@<commit>
      - uses: countermark-dev/setup-countermark@v1
        with:
          version: 0.2.13
          gate: 75
          comment: true
        env:
          AGENT_TOKEN: ${{ secrets.AGENT_TOKEN }}
```

### Nightly full run

This run also saves the baseline that pull requests compare with. Put both jobs in the same workflow file, because the baseline is looked up by workflow.

```yaml
name: countermark
on:
  pull_request:
  push:
    branches: [main]
  schedule:
    - cron: "0 3 * * *"

permissions:
  contents: read
  actions: read
  pull-requests: write

jobs:
  countermark:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@<commit>
      - uses: countermark-dev/setup-countermark@v1
        with:
          version: 0.2.13
          gate: 75
          comment: ${{ github.event_name == 'pull_request' }}
        env:
          AGENT_TOKEN: ${{ secrets.AGENT_TOKEN }}
```

### Microsoft Fabric (service principal)

```yaml
# countermark.yaml
auth:
  method: service-principal
  tenant: contoso.onmicrosoft.com
  client_id: ${FABRIC_CLIENT_ID}
  client_secret: ${FABRIC_CLIENT_SECRET}
```

```yaml
- uses: countermark-dev/setup-countermark@v1
  with:
    version: 0.2.13
  env:
    FABRIC_CLIENT_ID: ${{ secrets.FABRIC_CLIENT_ID }}
    FABRIC_CLIENT_SECRET: ${{ secrets.FABRIC_CLIENT_SECRET }}
```

A Fabric admin must let service principals use the Fabric and Power BI APIs, and the service principal must be in the workspace.

### Microsoft Foundry (service principal)

```yaml
# countermark.yaml
auth:
  method: service-principal
  tenant: contoso.onmicrosoft.com
  client_id: ${AZURE_CLIENT_ID}
  client_secret: ${AZURE_CLIENT_SECRET}
```

```yaml
- uses: countermark-dev/setup-countermark@v1
  with:
    version: 0.2.13
  env:
    AZURE_CLIENT_ID: ${{ secrets.AZURE_CLIENT_ID }}
    AZURE_CLIENT_SECRET: ${{ secrets.AZURE_CLIENT_SECRET }}
```

Give the service principal the Foundry User role on the project. Raise the model deployment's tokens-per-minute limit before a full run; at a low limit a full run can take hours.

### Databricks Genie (token or service principal)

```yaml
# countermark.yaml
agent:
  kind: genie
  workspace: https://adb-1234567890123456.7.azuredatabricks.net
  name: Sales Genie
auth:
  method: token
  token: ${DATABRICKS_TOKEN}
```

```yaml
- uses: countermark-dev/setup-countermark@v1
  with:
    version: 0.2.13
  env:
    DATABRICKS_TOKEN: ${{ secrets.DATABRICKS_TOKEN }}
```

For a Databricks service principal, use `method: service-principal` with `client_id: ${DATABRICKS_CLIENT_ID}` and `client_secret: ${DATABRICKS_CLIENT_SECRET}`.

### Snowflake Cortex (key pair)

```yaml
# countermark.yaml
auth:
  method: keypair
  user: CM_TESTER
  private_key: ${SNOWFLAKE_PRIVATE_KEY}
  private_key_passphrase: ${SNOWFLAKE_PRIVATE_KEY_PASSPHRASE}
```

```yaml
- uses: countermark-dev/setup-countermark@v1
  with:
    version: 0.2.13
  env:
    SNOWFLAKE_PRIVATE_KEY: ${{ secrets.SNOWFLAKE_PRIVATE_KEY }}
    SNOWFLAKE_PRIVATE_KEY_PASSPHRASE: ${{ secrets.SNOWFLAKE_PRIVATE_KEY_PASSPHRASE }}
```

Store the whole PEM key, with its first and last lines, as the secret.

## Runners

Linux, Windows and macOS runners, on x64 and arm64. The scripts run in bash, which every GitHub-hosted runner has, and use `jq` and `curl`, which they have too. On self-hosted runners, install those first.

## Licence

Apache 2.0. See [LICENSE](LICENSE).
