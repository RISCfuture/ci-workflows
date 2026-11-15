# ci-workflows

Reusable GitHub Actions workflows for RISCfuture repositories.

## minerva-route

Decides whether macOS/iOS/visionOS jobs run on Minerva, a self-hosted runner,
or on GitHub-hosted runners. It runs on `ubuntu-latest` with `contents: read`
and needs no checkout.

### Trust rule

A run is trusted, and routed to Minerva, only when all of these hold:

- The event is `push`, `pull_request` or `workflow_dispatch`.
- For `pull_request`, the head repository is the repository itself (no forks).
- `github.actor` and `github.triggering_actor` are `RISCfuture`.
- The commit (the PR head SHA for `pull_request`, else `github.sha`) has
  `commit.verification.verified == true` with reason `valid`, and its author
  and committer are both `RISCfuture`.

Any API failure counts as not trusted and falls back to hosted runners.
`minerva-route` only decides routing: Minerva's coordinator enforces the same
rule independently.

### Outputs

Each output is JSON text, for use with `fromJSON()`.

| Output         | Trusted                                                                                                  | Otherwise         |
| -------------- | -------------------------------------------------------------------------------------------------------- | ----------------- |
| `xcode-27`     | `["self-hosted","ARM64","studio-disposable","studio-macos-27","xcode-27.2","ios-simulator","visionos-simulator"]` | `"xcode-27"`      |
| `macos-26`     | same labels with `studio-macos-26`                                                                            | `"macos-26"`      |
| `macos-latest` | same labels with `studio-macos-26`                                                                            | `"macos-latest"`  |
| `trusted`      | `true`                                                                                                   | `false`           |

### Usage

```yaml
jobs:
  route:
    uses: RISCfuture/ci-workflows/.github/workflows/minerva-route.yml@1.0.0
    permissions:
      contents: read
  docs:
    needs: route
    runs-on: ${{ fromJSON(needs.route.outputs.xcode-27) }}
  tests:
    needs: route
    runs-on: ${{ (matrix.os == 'macos-26' || matrix.os == 'macos-latest') && fromJSON(needs.route.outputs[matrix.os]) || matrix.os }}
```

Only `xcode-27`, `macos-26` and `macos-latest` are routed. Other labels stay
as they are. Keep cache keys on the logical label (`matrix.os`), not the routed
value. Minerva guests have Xcode, simulators, git and macOS system tools only,
so jobs that need Homebrew-installed tools stay on hosted runners.
