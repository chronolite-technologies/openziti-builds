#!/usr/bin/env bash
# Assemble the ziti-edge-tunnel source tree described by builds.json into $1.
# The tunnel tree gets the merged SDK as ./_sdk and builds against it instead of the upstream SDK release.
set -euo pipefail

manifest="$(realpath "${MANIFEST:-builds.json}")"
out="$1"
run="${BUILD_NUMBER:-0}"

# Check out `base` of a repository with all tags, then merge each listed commit.
assemble() {
  local key="$1" dir="$2"
  local repo base
  repo="$(jq -er ".${key}.repository" "${manifest}")"
  base="$(jq -er ".${key}.base" "${manifest}")"
  git init -q "${dir}"
  git -C "${dir}" remote add origin "${repo}"
  git -C "${dir}" fetch -q --tags origin "${base}"
  git -C "${dir}" fetch -q --tags https://github.com/openziti/"$(basename "${repo}" .git)".git
  git -C "${dir}" checkout -q --detach "${base}"
  jq -r ".${key}.merge[]" "${manifest}" | while read -r commit; do
    git -C "${dir}" fetch -q origin "${commit}"
    git -C "${dir}" -c user.name=build -c user.email=build@localhost \
      merge -q --no-edit "${commit}"
  done
}

assemble tunnel "${out}"
assemble sdk "${out}/_sdk"
echo /_sdk >> "${out}/.git/info/exclude"

sdk_head="$(git -C "${out}/_sdk" rev-parse HEAD)"
label="$(jq -er .label "${manifest}")"

# Point FetchContent at the merged SDK and mark the package release.
cd "${out}"
sed -i -e "s|^set(ZITI_SDK_VERSION .*|set(ZITI_SDK_VERSION \"${sdk_head}\" CACHE STRING \"\")|" CMakeLists.txt
sed -i -e 's|GIT_REPOSITORY https://github.com/openziti/ziti-sdk-c.git|GIT_REPOSITORY ${CMAKE_SOURCE_DIR}/_sdk|' deps/CMakeLists.txt
sed -i -e "s|^set(CPACK_PACKAGE_RELEASE 1)|set(CPACK_PACKAGE_RELEASE 1.${label}.${run})|" \
  programs/ziti-edge-tunnel/package/CPackPackage.cmake
grep -q -F "set(ZITI_SDK_VERSION \"${sdk_head}\"" CMakeLists.txt
grep -q -F 'GIT_REPOSITORY ${CMAKE_SOURCE_DIR}/_sdk' deps/CMakeLists.txt
grep -q -F "set(CPACK_PACKAGE_RELEASE 1.${label}.${run})" programs/ziti-edge-tunnel/package/CPackPackage.cmake

{
  echo "tunnel: $(git rev-parse HEAD) ($(git describe --tags))"
  echo "sdk: ${sdk_head} ($(git -C _sdk describe --tags))"
  echo "release: 1.${label}.${run}"
} | tee BUILD-SOURCES.txt
