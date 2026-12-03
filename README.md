# openziti-builds

This repository builds `ziti-edge-tunnel` from Chronolite's OpenZiti forks for internal testing. The forks of the OpenZiti C SDK (software development kit), [ziti-sdk-c](https://github.com/chronolite-technologies/ziti-sdk-c), and of the tunneler, [ziti-tunnel-sdk-c](https://github.com/chronolite-technologies/ziti-tunnel-sdk-c) stay unchanged; all build configuration lives here.

The builds are not official OpenZiti releases. The workflow publishes no release, tag or package; its results are workflow artifacts that expire after the repository's retention period.

## Build definition

[`builds.json`](builds.json) pins the source:

- `sdk` and `tunnel`: the fork repository, the `upstream` tag, a `base` commit that contains that tag, the upstream pull requests (`prs`) behind the commits in `base`, and a list of commits to `merge` on top, in order. Each merge entry names its `commit` and its upstream `pr`.
- `label`: the marker in the package release, for example `1.extauth.42` (label `extauth`, run 42).

[`scripts/assemble.sh`](scripts/assemble.sh) checks out both trees, merges the listed commits and points the tunnel's `FetchContent` declaration at the merged SDK. The script stops on a merge conflict, on a `base` without the `upstream` tag, and on commits on top of the tag without a pull request link. It writes the pull requests and every commit on top of the upstream tag to `BUILD-SOURCES.txt`.

## Checks

- The SDK unit tests (`all_tests`) run on the merged SDK in a pinned Debian image ([`test/Containerfile`](test/Containerfile)). No build starts while they fail.
- The workflow pins every external action to a commit. The upstream build actions inside the tunnel tree keep their own references.
- The `SHA256SUMS` artifact lists the hash of every bundle and package.
- Changes to `main` go through a pull request.

## Workflow

[`build.yml`](.github/workflows/build.yml) runs on a change to `builds.json` or the scripts, or manually. It uses the upstream build actions from the assembled tunnel tree:

- `bundle-*`: zip bundles for macOS (x64, arm64), Windows (x64, arm64) and Linux (x64, arm, arm64).
- `<distro>-<version>-<arch>-<type>`: DEB and RPM packages from the upstream package matrix. The x86_64 jobs install the package and run `ziti-edge-tunnel version`.
- `source`: the assembled source tree and `BUILD-SOURCES.txt`.

The Windows and macOS binaries are unsigned command-line builds. The desktop applications (Ziti Desktop Edge) and mobile clients are separate upstream projects and are not built here.

## Local check

```sh
scripts/assemble.sh /tmp/ziti-src
cmake --preset ci-linux-x64 -S /tmp/ziti-src -B /tmp/ziti-src/build
```
