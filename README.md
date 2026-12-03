# openziti-builds

This repository builds `ziti-edge-tunnel` from Chronolite's OpenZiti forks for internal testing. The forks of the OpenZiti C SDK (software development kit), [ziti-sdk-c](https://github.com/chronolite-technologies/ziti-sdk-c), and of the tunneler, [ziti-tunnel-sdk-c](https://github.com/chronolite-technologies/ziti-tunnel-sdk-c) stay unchanged; all build configuration lives here.

The builds are not official OpenZiti releases. The workflow publishes no release, tag or package; its results are workflow artifacts that expire after the repository's retention period.

## Build definition

[`builds.json`](builds.json) pins the source:

- `sdk` and `tunnel`: the fork repository, a `base` commit and a list of commits to `merge` on top, in order.
- `label`: the marker in the package release, for example `1.extauth.42` (label `extauth`, run 42).

[`scripts/assemble.sh`](scripts/assemble.sh) checks out both trees, merges the listed commits and points the tunnel's `FetchContent` declaration at the merged SDK. A merge conflict stops the build. The script writes the resulting commits to `BUILD-SOURCES.txt`.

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
