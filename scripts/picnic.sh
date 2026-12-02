#!/usr/bin/env bash
# picnic.sh — build and install this branch's committed changes as a [picnic] repo above [pocknix].
#
#   scripts/picnic.sh list                     changed packages and versions
#   scripts/picnic.sh mechanix                 cross-build Mechanix at its PKGBUILDs' _commit for build
#                                              (MECHANIX_SRC=<dir>: local trees instead)
#   scripts/picnic.sh build                    build them (pin-only changes are repackaged, see repin)
#   scripts/picnic.sh repo <dir>               make <dir> the `picnic` repo from build/localrepo
#   scripts/picnic.sh install <user@host> <dir> [pkg...]
#                                              copy <dir> to the device, add [picnic], pacman -Syu,
#                                              then [picnic] packages to picnic's version (even down)
#                                              (plus any named packages not installed yet)
#
# PICNIC_BASE is the base ref (default upstream/main).

source "$(dirname "$0")/lib.sh"
set -euo pipefail

BASE="${PICNIC_BASE:-upstream/main}"
REPO_NAME=picnic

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

# What `make kernel` reads (config/pocknix.conf for the embedded regdb).
KERNEL_INPUTS=("kernel/${SOC}" kernel/common scripts/build-kernel.sh scripts/lib.sh config/pocknix.conf)
kernel_stamp() {
  [ -z "$(git -C "${POCKNIX_ROOT}" status --porcelain -- "${KERNEL_INPUTS[@]}")" ] || return 0
  local p
  for p in "${KERNEL_INPUTS[@]}"; do git -C "${POCKNIX_ROOT}" rev-parse "HEAD:${p}"; done | paste -sd' '
}

# Whether "<name> <version> <repo>" is already built at exactly that version. Every change here is
# a commit with a version bump, so a match is the same build (PICNIC_FORCE=1 rebuilds anyway).
built() { [ -n "$(find "$3" -maxdepth 1 -name "$1-$2-*.pkg.tar.*" ! -name '*.sig' -print -quit)" ]; }

# A base move that only changes a shadow package's pin and pkgrel repackages its last build
# instead of an hour-long rebuild, unless one of its dependencies changed version.
LOCK=packages/shared/pocknix-base-lock/pocknix-base.lock

# The lock file of base snapshot $1, from the newest commit that has it.
lock_at() {
  local c
  for c in $(git -C "${POCKNIX_ROOT}" log --format=%H -- "${LOCK}"); do
    git -C "${POCKNIX_ROOT}" show "${c}:${LOCK}" | head -1 | grep -qF "snapshot $1 (" || continue
    git -C "${POCKNIX_ROOT}" show "${c}:${LOCK}"; return 0
  done
  return 1
}

# Repackages "<name> <version> <repo>" from package dir $4 into staging dir $5, or says why not.
repin() {
  local name="$1" ver="$2" repo="$3" d="$4" out="$5" pkgver="${2%-*}" rel="${2##*-}"
  local f old info oldbase newbase c rev="" n a b changed="" t arch
  f="$(find "${repo}" -maxdepth 1 -name "${name}-${pkgver}-*.pkg.tar.*" ! -name '*.sig' | sort -V | tail -1)"
  [ -n "${f}" ] || return 1
  old="${f##*/}"; old="${old#"${name}-${pkgver}-"}"; old="${old%%-*}"
  info="$(bsdtar -xOf "${f}" .PKGINFO)"
  oldbase="$(sed -n 's/^conflict = pocknix-base-lock<//p' <<<"${info}")"
  newbase="$( . "${POCKNIX_ROOT}/${d}/PKGBUILD" >/dev/null 2>&1
              printf '%s\n' "${conflicts[@]}" | sed -n 's/^pocknix-base-lock<//p')"
  [ -n "${oldbase}" ] && [ -n "${newbase}" ] || return 1
  [ "$(vercmp "${old}" "${rel}")" -lt 0 ] || return 1
  for c in $(git -C "${POCKNIX_ROOT}" log --format=%H -- "${d}"); do
    git -C "${POCKNIX_ROOT}" show "${c}:${d}/PKGBUILD" 2>/dev/null | grep -qxF "pkgrel=${old}" && { rev="${c}"; break; }
  done
  [ -n "${rev}" ] || { warn "${name}: no commit has pkgrel=${old}, building"; return 1; }
  local diff oldlock newlock
  [ "$(git -C "${POCKNIX_ROOT}" diff --name-only "${rev}" HEAD -- "${d}")" = "${d}/PKGBUILD" ] || return 1
  diff="$(git -C "${POCKNIX_ROOT}" diff "${rev}" HEAD -- "${d}" | grep '^[+-]' | grep -v '^\(+++\|---\) ' || true)"
  ! grep -qvE "^[+-]([[:space:]]*#.*|[[:space:]]*|pkgrel=.*|conflicts\+=\('pocknix-base-lock<[^']*' 'pocknix-base-lock>[^']*'\))$" \
    <<<"${diff}" || return 1
  oldlock="$(lock_at "${oldbase}")" || { warn "${name}: no lock for base ${oldbase} in git, building"; return 1; }
  newlock="$(cat "${POCKNIX_ROOT}/${LOCK}")"
  for n in $(sed -n 's/^\(make\)\{0,1\}depend = //p' <<<"${info}" | sed 's/[<>=].*//' | sort -u); do
    a="$(awk -v n="${n}" '$1 == n {print $2}' <<<"${oldlock}")"
    b="$(awk -v n="${n}" '$1 == n {print $2}' <<<"${newlock}")"
    [ "${a}" = "${b}" ] || changed="${changed} ${n} ${a:-none}->${b:-none}"
  done
  [ -z "${changed}" ] || { warn "${name}: base ${oldbase}->${newbase} moved${changed}, building"; return 1; }

  t="$(mktemp -d)"
  sed -e "s/^pkgver = .*/pkgver = ${ver}/" -e "s/^\(conflict = pocknix-base-lock[<>]\).*/\1${newbase}/" \
    <<<"${info}" > "${t}/.PKGINFO"
  bsdtar -xOf "${f}" .BUILDINFO | sed -e "s/^pkgver = .*/pkgver = ${ver}/" \
    -e "s/^pkgbuild_sha256sum = .*/pkgbuild_sha256sum = $(sha256sum "${POCKNIX_ROOT}/${d}/PKGBUILD" | cut -d' ' -f1)/" \
    > "${t}/.BUILDINFO"
  touch -d "@$(sed -n 's/^builddate = //p' "${t}/.PKGINFO")" "${t}/.PKGINFO" "${t}/.BUILDINFO"
  ( cd "${t}"
    export LANG=C
    bsdtar -cf meta.tar --uid 0 --gid 0 --uname root --gname root .BUILDINFO .PKGINFO
    bsdtar -cf data.tar --exclude .BUILDINFO --exclude .MTREE --exclude .PKGINFO @"${f}"
    bsdtar -cf body.tar @meta.tar @data.tar
    bsdtar -cf - --format=mtree --options='!all,use-set,type,uid,gid,mode,time,size,sha256,link' \
      @body.tar | gzip -c -f -n > .MTREE
    touch -r .PKGINFO .MTREE
    bsdtar -cf mtree.tar --uid 0 --gid 0 --uname root --gname root .MTREE
    arch="${f##*-}"; arch="${arch%%.*}"
    bsdtar -cf - @mtree.tar @body.tar | xz -c -z -T0 > "${out}/${name}-${ver}-${arch}.pkg.tar.xz" )
  rm -rf "${t}"
  ok "${name} ${ver}: repackaged from ${f##*/} (pin ${oldbase} -> ${newbase}, no dependency moved)" >&2
}

cmd_build() {
  local names stamp stampfile="${KERNEL_BUILD_DIR}/out/picnic-stamp" name ver repo d stage f
  [ -n "$(packages)" ] || die "nothing differs from ${BASE}"
  stage="$(mktemp -d)"
  while read -r d; do
    read -r name ver repo < <(describe "${d}") || continue
    [ "${repo}" = "${LOCALREPO_SHARED_DIR}" ] && [ "${PICNIC_FORCE:-0}" != 1 ] || continue
    built "${name}" "${ver}" "${repo}" || repin "${name}" "${ver}" "${repo}" "${d}" "${stage}" || true
  done < <(changed_dirs)
  if [ -n "$(ls "${stage}")" ]; then
    # Into the local repo the way build-packages.sh registers a build: older versions out, then repo-add.
    sudo bash -c 'set -e; cd "$1"; shift
                  for f in "${@##*/}"; do n="${f%-*}"; n="${n%-*}"; n="${n%-*}"
                    rm -f "${n}"-[0-9]*.pkg.tar.* "${n}"-*:*.pkg.tar.*; done
                  cp "$@" .; LC_ALL=C repo-add -q pocknix-shared.db.tar.gz "${@##*/}"' bash \
      "${LOCALREPO_SHARED_DIR}" "${stage}"/*
  fi
  rm -rf "${stage}"
  names="$(packages | while read -r name ver repo; do
             if [ "${PICNIC_FORCE:-0}" = 1 ] || ! built "${name}" "${ver}" "${repo}"; then echo "${name}"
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
  local out="${1:?usage: picnic.sh repo <dir>}" name ver repo f
  need_tool repo-add
  mkdir -p "${out}"
  rm -f "${out}"/*.pkg.tar.* "${out}/${REPO_NAME}".db* "${out}/${REPO_NAME}".files*
  while read -r name ver repo; do
    f="$(find "${repo}" -maxdepth 1 -name "${name}-${ver}-*.pkg.tar.*" ! -name '*.sig' | head -1)"
    [ -n "${f}" ] || die "${name} ${ver} is not built in ${repo} (run: picnic.sh build)"
    cp "${f}" "${out}/"
    ok "${name} ${ver}"
  done < <(packages)
  repo-add -q "${out}/${REPO_NAME}.db.tar.gz" "${out}"/*.pkg.tar.*
  ok "repo ready: ${out}"
}

cmd_install() {
  local host="${1:?usage: picnic.sh install <user@host> <dir> [pkg...]}" dir="${2:?usage: picnic.sh install <user@host> <dir> [pkg...]}"
  shift 2
  local p
  for p in "$@"; do [[ "${p}" =~ ^[a-z0-9@._+-]+$ ]] || die "not a package name: ${p}"; done
  [ -f "${dir}/${REPO_NAME}.db.tar.gz" ] || die "no ${REPO_NAME} repo in ${dir} (run: picnic.sh repo ${dir})"
  rsync -aL --delete "${dir}/" "${host}:/tmp/${REPO_NAME}/"
  # Copy into place, add the stanza above [pocknix] if it is not there yet, update. -Syu keeps a
  # newer local version, so [picnic] packages installed at another version are then put on picnic's.
  ssh "${host}" "cat > /tmp/${REPO_NAME}-install.sh" <<EOF
set -e
mkdir -p /var/lib/${REPO_NAME}
rm -f /var/lib/${REPO_NAME}/*
cp /tmp/${REPO_NAME}/* /var/lib/${REPO_NAME}/
grep -q '^\[${REPO_NAME}\]' /etc/pacman.conf || sed -i \
  '0,/^\[pocknix\]/s//[${REPO_NAME}]\nSigLevel = Optional TrustAll\nServer = file:\/\/\/var\/lib\/${REPO_NAME}\n\n[pocknix]/' \
  /etc/pacman.conf
pacman -Syu --needed "\$@"
other="\$(pacman -Sl ${REPO_NAME} | sed -n 's/^${REPO_NAME} \([^ ]*\) .*\[installed: .*/${REPO_NAME}\/\1/p')"
[ -z "\${other}" ] || pacman -S \${other}
EOF
  ssh -t "${host}" "sudo sh /tmp/${REPO_NAME}-install.sh $*; rm -f /tmp/${REPO_NAME}-install.sh"
}

case "${1:-}" in
  list)    cmd_list ;;
  mechanix) "$(dirname "$0")/picnic-mechanix.sh" ;;
  build)   cmd_build ;;
  repo)    shift; cmd_repo "$@" ;;
  install) shift; cmd_install "$@" ;;
  *) sed -n '2,/^$/p' "$0"; exit 2 ;;
esac
