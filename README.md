# ci-workflows

Reusable GitHub Actions workflows for RISCfuture repositories.

## minerva-route

Decides whether macOS/iOS/visionOS jobs run on Minerva, a self-hosted runner,
or on GitHub-hosted runners. It runs on `ubuntu-latest` with `contents: read`
and needs no checkout.

### Trust rule

A run is trusted, and routed to Minerva, only when all of these hold:

- The event is `push`, `pull_request`, `schedule` or `workflow_dispatch`.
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

| Output         | Trusted                                                                                                           | Otherwise        |
| -------------- | ----------------------------------------------------------------------------------------------------------------- | ---------------- |
| `xcode-27`     | `["self-hosted","ARM64","studio-disposable","studio-macos-26","xcode-27.3","ios-simulator","visionos-simulator"]` | `"xcode-27"`     |
| `macos-26`     | same labels                                                                                                       | `"macos-26"`     |
| `macos-latest` | same labels                                                                                                       | `"macos-latest"` |
| `macos-27`     | same labels with `studio-macos-27`                                                                                | `"xcode-27"`     |
| `trusted`      | `true`                                                                                                            | `false`          |

### Usage

```yaml
jobs:
  route:
    uses: RISCfuture/ci-workflows/.github/workflows/minerva-route.yml@<reviewed-commit-sha>
    permissions:
      contents: read
  docs:
    needs: route
    runs-on: ${{ fromJSON(needs.route.outputs.xcode-27) }}
  tests:
    needs: route
    runs-on: ${{ (matrix.os == 'macos-26' || matrix.os == 'macos-latest') && fromJSON(needs.route.outputs[matrix.os]) || matrix.os }}
```

Trusted `xcode-27`, `macos-26` and `macos-latest` jobs use the macOS 26 pool.
Use `macos-27` for jobs that require macOS 27 itself. Keep cache keys on the
logical label (`matrix.os`). Both pools provide Homebrew and Xcode 27.3.
Route other Swift toolchains to hosted runners.

## swift-package

Builds, tests and lints a Swift package. The legs come from the package's own
manifest, read with `swift package dump-package`:

- macOS: one leg per supported toolchain whose Swift version can read the
  package's tools-version, each on the Xcode that bundles it (Swift 6.2 on
  Xcode 26.3, 6.3 on 26.6, 6.4 on 27). Xcode 26.3 also runs on macos-15 when
  the package supports macOS 15 or earlier. A package that requires macOS 27
  runs only on Xcode 27, on Minerva's macOS 27 pool when trusted.
- Linux: one `swift:<version>-noble` container per toolchain, and the newest
  toolchain on `swift:<version>-resolute` as well.
- SwiftLint 0.65.1, and `swift format lint --strict` with the shared
  configuration gist.

Xcode 27 legs are routed with `minerva-route`. The supported toolchains are
listed once, in the `plan` job; `test/swift-package-legs.sh` checks the legs
derived from fixture manifests.

| Input                   | Default | Purpose                                                             |
| ----------------------- | ------- | ------------------------------------------------------------------- |
| `tests`                 | `true`  | Run `swift test`; `false` builds only                               |
| `linux`                 | `test`  | `test`, `build` (build only) or `none` (no Linux legs)              |
| `linux-minimum-swift`   | `""`    | Oldest Swift on Linux, when it must be newer than the tools-version |
| `linux-build-arguments` | `""`    | Extra `swift build` arguments on Linux, such as `--target Foo`      |
| `macos-setup`           | `""`    | Shell commands run on macOS before building                         |
| `after-tests`           | `""`    | Shell commands run on both platforms after the tests                |
| `swift-format-paths`    | `.`     | Paths `swift format lint` checks                                    |

```yaml
jobs:
  swift:
    uses: RISCfuture/ci-workflows/.github/workflows/swift-package.yml@1.3.0
    permissions:
      contents: read
```

## periphery

Scans for unused code on the hosted `xcode-27` image, skipping pull requests
from forks. Pass `PERIPHERY_TOKEN` to use Periphery Pro; without it the
open-source Periphery runs. `macos-setup` runs shell commands before the scan.

```yaml
jobs:
  periphery:
    uses: RISCfuture/ci-workflows/.github/workflows/periphery.yml@1.3.0
    permissions:
      contents: read
    secrets:
      PERIPHERY_TOKEN: ${{ secrets.PERIPHERY_TOKEN }}
```

## swift-release

Cuts or updates the GitHub release for an existing tag, with the tag's
`CHANGELOG.md` section as its notes. Tags carry no "v" prefix.

```yaml
on:
  push:
    tags: ["[0-9]+.[0-9]+*"]
  workflow_dispatch:
    inputs:
      version:
        description: Version to release. Its tag must already exist.
        required: true
        type: string

permissions: {}

jobs:
  release:
    uses: RISCfuture/ci-workflows/.github/workflows/swift-release.yml@1.3.0
    permissions:
      contents: write
    with:
      version: ${{ inputs.version || github.ref_name }}
```
