#!/usr/bin/env bash
# picnic-mechanix.sh - cross-build mechanix-comp, mechanix-launcher and mxbrightnessd at their
# PKGBUILDs' _commit and stage them for those thin packages, in each one's git-ignored staged/.
#
#   MECHANIX_SRC   optional: build the trees in this folder instead (mechanix-comp/,
#                  mechanix-launcher/, mxbrightnessd/), uncommitted changes included
#
# A pinned build's pkgver is <crate version>.r<commit date>.g<commit>. A local tree's is
# <crate version>.r<UTC time>, renewed only when its sources change.
set -euo pipefail

source "$(dirname "$0")/lib.sh"

TARGET=aarch64-unknown-linux-gnu
PKGS="${POCKNIX_ROOT}/packages/shared"
FETCHED="${POCKNIX_ROOT}/build/mechanix-src"
need_tool cross
need_tool podman
need_tool git

# The trees' own cross images: comp's lacks PulseAudio, PAM and Hunspell, launcher's is Fedora's.
export CROSS_CONTAINER_ENGINE=podman
export CROSS_TARGET_AARCH64_UNKNOWN_LINUX_GNU_DOCKERFILE="${POCKNIX_ROOT}/scripts/picnic-mechanix.Dockerfile"
export CROSS_TARGET_AARCH64_UNKNOWN_LINUX_GNU_DOCKERFILE_CONTEXT="${POCKNIX_ROOT}/scripts"

pkgvar() { sed -n "s/^$2=\([^ ]*\).*/\1/p" "${PKGS}/$1/PKGBUILD" | head -1; }

# fetch <package>: its _repo at _commit, in build/mechanix-src/<package>; prints the tree.
fetch() {
  local repo commit tree="${FETCHED}/$1"
  repo="$(pkgvar "$1" _repo)" commit="$(pkgvar "$1" _commit)"
  [ -n "${repo}" ] && [ -n "${commit}" ] || die "$1: no _repo/_commit in its PKGBUILD"
  [ -d "${tree}/.git" ] || git init -q "${tree}"
  git -C "${tree}" cat-file -e "${commit}^{commit}" 2>/dev/null \
    || git -C "${tree}" fetch -q --depth 1 "${repo}" "${commit}" >&2
  git -C "${tree}" checkout -q --force --detach "${commit}"
  git -C "${tree}" clean -qfdx -e target/
  printf '%s\n' "${tree}"
}

# What a local build of <tree> depends on: HEAD, the uncommitted diff and untracked files,
# including those of sibling trees its Cargo.toml [patch] points at.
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

# stage <package> <binary>: cross-build, then copy the binary and record the version.
stage() {
  local pkg="$1" bin="$2" out="${PKGS}/$1/staged" tree hash old
  if [ -n "${MECHANIX_SRC:-}" ]; then
    tree="${MECHANIX_SRC}/${pkg}"
    [ -f "${tree}/Cargo.toml" ] || die "no ${pkg} in ${MECHANIX_SRC}"
  else
    tree="$(fetch "${pkg}")"
  fi
  log "${pkg}: building ${tree}"
  # Our own target dir: the tree's usual builds stay untouched.
  (cd "${tree}" && cross build --release --target "${TARGET}" --target-dir "${tree}/target/picnic-cross")
  # Only the version bookkeeping carries over: a file a tree stopped shipping must not linger.
  mkdir -p "${out}"
  find "${out}" -mindepth 1 -maxdepth 1 ! -name version ! -name inputs -exec rm -rf {} +
  cp "${tree}/target/picnic-cross/${TARGET}/release/${bin}" "${out}/${bin}"
  cp "${tree}/LICENSE" "${out}/LICENSE"
  git -C "${tree}" rev-parse HEAD > "${out}/commit"
  if [ -n "${MECHANIX_SRC:-}" ]; then
    : > "${out}/local"
    hash="$(inputs "${tree}")"
    old="$(cat "${out}/inputs" 2>/dev/null || true)"
    if [ "${hash}" != "${old}" ] || [ ! -s "${out}/version" ]; then
      printf '%s.r%s\n' "$(crate_version "${tree}")" "$(date -u +%Y%m%d%H%M)" > "${out}/version"
      printf '%s\n' "${hash}" > "${out}/inputs"
    fi
  else
    rm -f "${out}/local" "${out}/inputs"
    printf '%s.r%s.g%s\n' "$(crate_version "${tree}")" \
      "$(git -C "${tree}" show -s --format=%cd --date=format:%Y%m%d HEAD)" \
      "$(git -C "${tree}" rev-parse --short=7 HEAD)" > "${out}/version"
  fi
  printf '%s\n' "$(git -C "${tree}" describe --always --dirty)" > "${out}/source"
  ok "${pkg} $(cat "${out}/version") from $(cat "${out}/source")"
  STAGED_TREE="${tree}"
}

stage mechanix-comp compositor
mkdir -p "${PKGS}/mechanix-comp/staged/resources"
cp "${STAGED_TREE}/resources/org.mechanix.comp.toml" "${PKGS}/mechanix-comp/staged/resources/"
stage mechanix-launcher launcher
# The PIN stacks are distro-neutral; the password one is Fedora's, so the package carries Arch's.
mkdir -p "${PKGS}/mechanix-launcher/staged/pam.d"
cp "${STAGED_TREE}/crates/lockscreen/resources/pam.d/mechanix-pin" \
   "${STAGED_TREE}/crates/lockscreen/resources/pam.d/mechanix-pin-check" \
   "${PKGS}/mechanix-launcher/staged/pam.d/"
stage mxbrightnessd mxbrightnessd
mkdir -p "${PKGS}/mxbrightnessd/staged/data"
cp "${STAGED_TREE}/data/mxbrightnessd.service" "${STAGED_TREE}/data/90-mxbrightnessd.rules" \
   "${STAGED_TREE}/schema/org.mechanix.brightness.toml" "${PKGS}/mxbrightnessd/staged/data/"
