#!/usr/bin/env bash
# mymods.sh — build, collect and install the packages this branch changes, as a pacman repo that
# sits above [pocknix] on a device. The package set is derived from `git diff` against the base
# branch, so it always matches the tree; nothing here depends on a particular device's state.
# Only committed changes count: a build always corresponds to a commit.
#
#   scripts/mymods.sh list                 what differs from the base, as package names + versions
#   scripts/mymods.sh build                build them (the kernel unprivileged, packages via sudo)
#   scripts/mymods.sh repo <dir>           rebuild <dir> as the `mymods` repo from build/localrepo
#   scripts/mymods.sh install <user@host> <dir>
#                                          copy <dir> to the device, register [mymods] above
#                                          [pocknix] once, then pacman -Syu there
#
# MYMODS_BASE names the base ref (default upstream/main; fetch it with
#   git fetch https://github.com/shuuri-labs/pocknix-os main:refs/remotes/upstream/main).
source "$(dirname "$0")/lib.sh"
set -euo pipefail

BASE="${MYMODS_BASE:-upstream/main}"
REPO_NAME=mymods

# Package dirs touched since the base; the kernel tree maps to the kernel package's dir.
changed_dirs() {
  git -C "${POCKNIX_ROOT}" rev-parse --verify --quiet "${BASE}" >/dev/null \
    || die "base ref ${BASE} not found (see the header for the fetch command)"
  git -C "${POCKNIX_ROOT}" diff --name-only "${BASE}"...HEAD | while read -r f; do
    case "${f}" in
      packages/shared/*/*|packages/soc/*/*|packages/gpu/*/*) cut -d/ -f1-3 <<<"${f}" ;;
      devices/"${DEVICE}"/packages/*/*)                       cut -d/ -f1-4 <<<"${f}" ;;
      kernel/"${SOC}"/*|kernel/common/*)                      echo packages/soc/linux-pocknix ;;
    esac
  done | sort -u
}

# "<name> <version> <localrepo dir>" for one package dir.
describe() {
  local dir="${POCKNIX_ROOT}/$1"
  [ -f "${dir}/PKGBUILD" ] || return 0
  if [ "$1" = packages/soc/linux-pocknix ]; then
    # shellcheck source=/dev/null
    ( . "${KERNEL_DIR}/kernel.conf"; echo "${KERNEL_PKG} ${KERNEL_VERSION}-${KERNEL_PKGREL} ${LOCALREPO_DIR}" )
    return 0
  fi
  local repo="${LOCALREPO_DIR}"
  case "$1" in packages/shared/*) repo="${LOCALREPO_SHARED_DIR}" ;; esac
  # shellcheck disable=SC2154 # set by the PKGBUILD
  ( cd "${dir}" && startdir="${dir}" && . ./PKGBUILD >/dev/null 2>&1
    echo "${pkgname} ${epoch:+${epoch}:}${pkgver}-${pkgrel} ${repo}" )
}

packages() { changed_dirs | while read -r d; do describe "${d}"; done; }

cmd_list() { packages | awk '{print $1, $2}'; }

# What `make kernel` reads, as committed: the SoC and common kernel trees, the build script and
# the global pins (the regulatory database the Image embeds).
# Empty when any of it has uncommitted changes, so a dirty tree always rebuilds.
KERNEL_INPUTS=("kernel/${SOC}" kernel/common scripts/build-kernel.sh scripts/lib.sh config/pocknix.conf)
kernel_stamp() {
  [ -z "$(git -C "${POCKNIX_ROOT}" status --porcelain -- "${KERNEL_INPUTS[@]}")" ] || return 0
  local p
  for p in "${KERNEL_INPUTS[@]}"; do git -C "${POCKNIX_ROOT}" rev-parse "HEAD:${p}"; done | paste -sd' '
}

# Whether "<name> <version> <repo>" is already built at exactly that version. Every change here is
# a commit with a version bump, so a match is the same build (MYMODS_FORCE=1 rebuilds anyway).
built() { [ -n "$(find "$3" -maxdepth 1 -name "$1-$2-*.pkg.tar.*" ! -name '*.sig' -print -quit)" ]; }

cmd_build() {
  local names stamp stampfile="${KERNEL_BUILD_DIR}/out/mymods-stamp" name ver repo
  [ -n "$(packages)" ] || die "nothing differs from ${BASE}"
  names="$(packages | while read -r name ver repo; do
             if [ "${MYMODS_FORCE:-0}" = 1 ] || ! built "${name}" "${ver}" "${repo}"; then echo "${name}"
             else ok "${name} ${ver}: already built" >&2; fi
           done | paste -sd' ')"
  [ -n "${names}" ] || { ok "everything is already built"; return 0; }
  if grep -qx "${KERNEL_PKG}" <<<"${names// /$'\n'}"; then
    stamp="$(kernel_stamp)"
    # out/ is wiped at the start of every kernel build, so a stamp there means that build finished.
    if [ -n "${stamp}" ] && [ "$(cat "${stampfile}" 2>/dev/null)" = "${stamp}" ]; then
      ok "${KERNEL_PKG}: already built from these sources"
    else
      log "building ${KERNEL_PKG}"
      make -C "${POCKNIX_ROOT}" kernel DEVICE="${DEVICE}"
      [ -z "${stamp}" ] || printf '%s\n' "${stamp}" > "${stampfile}"
    fi
  fi
  log "packaging: ${names}"
  sudo make -C "${POCKNIX_ROOT}" packages DEVICE="${DEVICE}" PKG="${names}"
}

cmd_repo() {
  local out="${1:?usage: mymods.sh repo <dir>}" name ver repo f
  need_tool repo-add
  mkdir -p "${out}"
  rm -f "${out}"/*.pkg.tar.* "${out}/${REPO_NAME}".db* "${out}/${REPO_NAME}".files*
  while read -r name ver repo; do
    f="$(find "${repo}" -maxdepth 1 -name "${name}-${ver}-*.pkg.tar.*" ! -name '*.sig' | head -1)"
    [ -n "${f}" ] || die "${name} ${ver} is not built in ${repo} (run: mymods.sh build)"
    cp "${f}" "${out}/"
    ok "${name} ${ver}"
  done < <(packages)
  repo-add -q "${out}/${REPO_NAME}.db.tar.gz" "${out}"/*.pkg.tar.*
  ok "repo ready: ${out}"
}

cmd_install() {
  local host="${1:?usage: mymods.sh install <user@host> <dir>}" dir="${2:?usage: mymods.sh install <user@host> <dir>}"
  [ -f "${dir}/${REPO_NAME}.db.tar.gz" ] || die "no ${REPO_NAME} repo in ${dir} (run: mymods.sh repo ${dir})"
  rsync -aL --delete "${dir}/" "${host}:/tmp/${REPO_NAME}/"
  # One sudo session: copy into place, add the stanza above [pocknix] if it is not there yet, update.
  ssh -t "${host}" "sudo sh -c '
    set -e
    mkdir -p /var/lib/${REPO_NAME}
    rm -f /var/lib/${REPO_NAME}/*
    cp /tmp/${REPO_NAME}/* /var/lib/${REPO_NAME}/
    grep -q \"^\\[${REPO_NAME}\\]\" /etc/pacman.conf || sed -i \
      \"0,/^\\[pocknix\\]/s//[${REPO_NAME}]\\nSigLevel = Optional TrustAll\\nServer = file:\\/\\/\\/var\\/lib\\/${REPO_NAME}\\n\\n[pocknix]/\" \
      /etc/pacman.conf
    pacman -Syu'"
}

case "${1:-}" in
  list)    cmd_list ;;
  build)   cmd_build ;;
  repo)    shift; cmd_repo "$@" ;;
  install) shift; cmd_install "$@" ;;
  *) sed -n '2,16p' "$0"; exit 2 ;;
esac
