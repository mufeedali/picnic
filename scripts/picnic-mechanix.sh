#!/usr/bin/env bash
# picnic-mechanix.sh - cross-build mechanix-comp and mechanix-launcher from local trees and stage
# them for their thin packages (packages/shared/mechanix-*/staged, git-ignored).
#
#   MECHANIX_SRC   the folder holding mechanix-comp/ and mechanix-launcher/ (~/Projects/mecha)
#
# The trees are built as they stand, uncommitted changes included. A tree whose sources changed
# since the last stage gets a new pkgver (<crate version>.r<UTC time>); an unchanged one keeps it.
set -euo pipefail

source "$(dirname "$0")/lib.sh"

SRC="${MECHANIX_SRC:-${HOME}/Projects/mecha}"
TARGET=aarch64-unknown-linux-gnu
PKGS="${POCKNIX_ROOT}/packages/shared"
need_tool cross
need_tool podman

# The trees' own Cross.toml images lack PulseAudio and PAM.
export CROSS_CONTAINER_ENGINE=podman
export CROSS_TARGET_AARCH64_UNKNOWN_LINUX_GNU_DOCKERFILE="${POCKNIX_ROOT}/scripts/picnic-mechanix.Dockerfile"
export CROSS_TARGET_AARCH64_UNKNOWN_LINUX_GNU_DOCKERFILE_CONTEXT="${POCKNIX_ROOT}/scripts"

# What a build of <tree> depends on: HEAD, the uncommitted diff and untracked files, including
# those of sibling trees its Cargo.toml [patch] points at.
inputs() {
  local tree="$1" dir
  for dir in "${tree}" $(sed -n 's/^[a-z-]* = { path = "\(\.\.\/[^"/]*\)".*/\1/p' "${tree}/Cargo.toml" | sort -u); do
    dir="$(cd "${tree}" && cd "${dir}" && pwd)"
    git -C "${dir}" rev-parse HEAD
    git -C "${dir}" diff HEAD
    (cd "${dir}" && git ls-files --others --exclude-standard -z | xargs -0 -r sha256sum --)
  done | sha256sum | cut -d' ' -f1
}

crate_version() { sed -n '/^\[package\]/,/^\[/s/^version = "\(.*\)"/\1/p' "$1/Cargo.toml" | head -1; }

# stage <tree> <package> <binary>: cross-build, then copy the binary and record the version.
stage() {
  local tree="${SRC}/$1" out="${PKGS}/$2/staged" bin="$3" hash old
  [ -f "${tree}/Cargo.toml" ] || die "no $1 in ${SRC} (set MECHANIX_SRC)"
  log "$2: building ${tree}"
  # Our own target dir: the tree's usual builds stay untouched.
  (cd "${tree}" && cross build --release --target "${TARGET}" --target-dir "${tree}/target/picnic-cross")
  hash="$(inputs "${tree}")"
  mkdir -p "${out}"
  cp "${tree}/target/picnic-cross/${TARGET}/release/${bin}" "${out}/${bin}"
  cp "${tree}/LICENSE" "${out}/LICENSE"
  old="$(cat "${out}/inputs" 2>/dev/null || true)"
  if [ "${hash}" != "${old}" ] || [ ! -s "${out}/version" ]; then
    printf '%s.r%s\n' "$(crate_version "${tree}")" "$(date -u +%Y%m%d%H%M)" > "${out}/version"
    printf '%s\n' "${hash}" > "${out}/inputs"
  fi
  printf '%s\n' "$(git -C "${tree}" describe --always --dirty)" > "${out}/source"
  ok "$2 $(cat "${out}/version") from $(cat "${out}/source")"
}

stage mechanix-comp mechanix-comp compositor
rm -rf "${PKGS}/mechanix-comp/staged/session" "${PKGS}/mechanix-comp/staged/resources"
cp -r "${SRC}/mechanix-comp/session" "${SRC}/mechanix-comp/resources" "${PKGS}/mechanix-comp/staged/"
stage mechanix-launcher mechanix-launcher launcher
