#!/usr/bin/env bash
# Assemble the ziti-edge-tunnel source tree described by builds.json into $1.
# The tunnel tree gets the merged SDK as ./_sdk and builds against it instead of the upstream SDK release.
set -euo pipefail

manifest="$(realpath "${MANIFEST:-builds.json}")"
out="$1"
run="${BUILD_NUMBER:-0}"

fail() { echo "error: $*" >&2; exit 1; }

# Every change on top of upstream must name its upstream pull request.
check_manifest() {
  local key="$1" pr_pattern="^https://github\.com/openziti/[a-z0-9-]+/pull/[0-9]+$"
  jq -e ".${key}.upstream and .${key}.base" "${manifest}" >/dev/null \
    || fail "${key}: upstream and base are required"
  jq -r ".${key}.prs[]?, .${key}.merge[]?.pr" "${manifest}" | while read -r pr; do
    [[ "${pr}" =~ ${pr_pattern} ]] || fail "${key}: invalid pull request link '${pr}'"
  done
  jq -e ".${key}.merge | all(.commit and .pr)" "${manifest}" >/dev/null \
    || fail "${key}: each merge entry needs commit and pr"
}

# Check out `base` of a repository with all tags, then merge each listed commit.
assemble() {
  local key="$1" dir="$2"
  local repo base upstream custom
  repo="$(jq -er ".${key}.repository" "${manifest}")"
  base="$(jq -er ".${key}.base" "${manifest}")"
  upstream="$(jq -er ".${key}.upstream" "${manifest}")"
  git init -q "${dir}"
  git -C "${dir}" remote add origin "${repo}"
  git -C "${dir}" fetch -q --tags origin "${base}"
  git -C "${dir}" fetch -q --tags https://github.com/openziti/"$(basename "${repo}" .git)".git
  git -C "${dir}" checkout -q --detach "${base}"
  git -C "${dir}" merge-base --is-ancestor "${upstream}" HEAD \
    || fail "${key}: base does not contain upstream ${upstream}"
  jq -r ".${key}.merge[].commit" "${manifest}" | while read -r commit; do
    git -C "${dir}" fetch -q origin "${commit}"
    git -C "${dir}" -c user.name=build -c user.email=build@localhost \
      merge -q --no-edit "${commit}"
  done
  custom="$(git -C "${dir}" rev-list --no-merges --count "${upstream}..HEAD")"
  if [ "${custom}" -gt 0 ] && [ "$(jq ".${key}.prs + .${key}.merge | length" "${manifest}")" -eq 0 ]; then
    fail "${key}: ${custom} commits on top of ${upstream} without a pull request link"
  fi
}

# List the commits on top of the upstream tag and the pull requests behind them.
describe() {
  local key="$1" dir="$2" upstream
  upstream="$(jq -er ".${key}.upstream" "${manifest}")"
  echo "## ${key}: $(git -C "${dir}" rev-parse HEAD) on top of ${upstream}"
  jq -r ".${key}.prs[]?, .${key}.merge[]?.pr" "${manifest}" | sed 's/^/pr: /'
  git -C "${dir}" log --no-merges --format='%h %s' "${upstream}..HEAD"
  echo
}

check_manifest sdk
check_manifest tunnel
assemble tunnel "${out}"
assemble sdk "${out}/_sdk"
echo /_sdk >> "${out}/.git/info/exclude"

sdk_head="$(git -C "${out}/_sdk" rev-parse HEAD)"
label="$(jq -er .label "${manifest}")"

# Point FetchContent at the merged SDK and mark the package release.
cd "${out}"
sed -i -e "s|^set(ZITI_SDK_VERSION .*|set(ZITI_SDK_VERSION \"${sdk_head}\" CACHE STRING \"\")|" CMakeLists.txt
# shellcheck disable=SC2016 # CMake expands the variable
sed -i -e 's|GIT_REPOSITORY https://github.com/openziti/ziti-sdk-c.git|GIT_REPOSITORY ${CMAKE_SOURCE_DIR}/_sdk|' deps/CMakeLists.txt
sed -i -e "s|^set(CPACK_PACKAGE_RELEASE 1)|set(CPACK_PACKAGE_RELEASE 1.${label}.${run})|" \
  programs/ziti-edge-tunnel/package/CPackPackage.cmake
grep -q -F "set(ZITI_SDK_VERSION \"${sdk_head}\"" CMakeLists.txt
# shellcheck disable=SC2016
grep -q -F 'GIT_REPOSITORY ${CMAKE_SOURCE_DIR}/_sdk' deps/CMakeLists.txt
grep -q -F "set(CPACK_PACKAGE_RELEASE 1.${label}.${run})" programs/ziti-edge-tunnel/package/CPackPackage.cmake

{
  echo "release: 1.${label}.${run}"
  echo
  describe tunnel .
  describe sdk _sdk
} | tee BUILD-SOURCES.txt
