#!/usr/bin/env bash
# Picnic packages that upstream also ships carry pkgrel=<upstream's pkgrel>.<n> once they differ
# from upstream: never equal to an upstream version, and the base they were built on is readable.
# The kernel's KERNEL_PKGREL follows the same rule. Exit 2 when there is no upstream ref to compare.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
ref="${PICNIC_BASE:-upstream/main}"
base="$(git -C "${root}" merge-base HEAD "${ref}" 2>/dev/null)" || exit 2
rc=0

# Whether $@ (paths) differ from the base beyond pkgrel lines, uncommitted changes included.
differs() {
  local rest
  # No grep -q at the end: its early exit would SIGPIPE the pipeline under pipefail.
  rest="$(git -C "${root}" diff "${base}" -- "$@" | grep '^[+-]' | grep -v '^\(+++\|---\) ' \
    | grep -vE '^[+-](pkgrel=|: "\$\{KERNEL_PKGREL:=)' || true)"
  [ -n "${rest}" ]
}

# $1 label, $2 ours, $3 upstream's, $4 1 if the package differs from upstream.
judge() {
  if [ "$4" = 1 ]; then
    [[ "$2" =~ ^$3\.[1-9][0-9]*$ ]] || { echo "$1: pkgrel=$2 but it differs from upstream; want $3.<n>"; rc=1; }
  else
    [ "$2" = "$3" ] || { echo "$1: pkgrel=$2 but it matches upstream; want $3"; rc=1; }
  fi
}

while read -r f; do
  [ -f "${root}/${f}" ] || continue
  ours="$(sed -n 's/^pkgrel=//p' "${root}/${f}" | head -1)"
  up="$(git -C "${root}" show "${base}:${f}" | sed -n 's/^pkgrel=//p' | head -1)"
  [[ "${up}" =~ ^[0-9]+$ ]] || continue
  d=0; differs "${f%/PKGBUILD}" && d=1
  judge "${f%/PKGBUILD}" "${ours}" "${up}" "${d}"
done < <(git -C "${root}" ls-tree -r --name-only "${base}" | grep '/PKGBUILD$')

kernel_rel() { sed -n 's/^: "\${KERNEL_PKGREL:=\([^}]*\)}"$/\1/p'; }
for conf in "${root}"/kernel/*/kernel.conf; do
  soc="$(basename "$(dirname "${conf}")")"
  up="$(git -C "${root}" show "${base}:kernel/${soc}/kernel.conf" 2>/dev/null | kernel_rel)" || continue
  [ -n "${up}" ] || continue
  d=0; differs "kernel/${soc}" kernel/common && d=1
  judge "kernel/${soc} KERNEL_PKGREL" "$(kernel_rel < "${conf}")" "${up}" "${d}"
done

# Versioned depends/conflicts on our own packages must hold against the tree's versions: a
# renumbered pkgrel otherwise leaves a dependency unsatisfiable or a conflict firing. The kernel
# recipe can't be sourced alone (its pkgrel comes from the build), so kernel.conf stands in for it.
declare -A ver
re='^([a-z0-9@._+-]+)(<=|>=|=|<|>)(.+)$'
while read -r name v; do ver[${name}]="${v}"; done < <(
  for f in "${root}"/packages/*/*/PKGBUILD "${root}"/devices/*/packages/*/PKGBUILD; do
    # shellcheck disable=SC1090,SC2154 # set by the PKGBUILD
    ( set +eu; cd "${f%/PKGBUILD}" && startdir="${PWD}" && . ./PKGBUILD >/dev/null 2>&1
      for n in "${pkgname[@]}"; do echo "${n} ${epoch:+${epoch}:}${pkgver}-${pkgrel}"; done ) || true
  done
  for conf in "${root}"/kernel/*/kernel.conf; do
    ( . "${conf}" && echo "${KERNEL_PKG:-linux-pocknix-$(basename "$(dirname "${conf}")")} ${KERNEL_VERSION}-${KERNEL_PKGREL}" ) || true
  done)
for f in "${root}"/packages/*/*/PKGBUILD "${root}"/devices/*/packages/*/PKGBUILD; do
  while read -r kind e; do
    [[ "${e}" =~ ${re} ]] || continue
    n="${BASH_REMATCH[1]}"; op="${BASH_REMATCH[2]}"; want="${BASH_REMATCH[3]}"
    [ -n "${ver[${n}]:-}" ] || continue
    c="$(vercmp "${ver[${n}]}" "${want}")"
    case "${op}" in
      '>=') [ "${c}" -ge 0 ] ;; '<=') [ "${c}" -le 0 ] ;; '=') [ "${c}" -eq 0 ] ;;
      '<') [ "${c}" -lt 0 ] ;; '>') [ "${c}" -gt 0 ] ;;
    esac && hit=1 || hit=0
    [ "${kind}" = depends ] && [ "${hit}" = 0 ] && { echo "${f#"${root}"/}: depends ${e}, but the tree has ${n} ${ver[${n}]}"; rc=1; }
    [ "${kind}" = conflicts ] && [ "${hit}" = 1 ] && { echo "${f#"${root}"/}: conflicts ${e}, which the tree's ${n} ${ver[${n}]} matches"; rc=1; }
  done < <(
    # shellcheck disable=SC1090,SC2154 # set by the PKGBUILD
    set +eu; cd "${f%/PKGBUILD}" && startdir="${PWD}" && . ./PKGBUILD >/dev/null 2>&1
    for e in "${depends[@]}"; do echo "depends ${e}"; done
    for e in "${conflicts[@]}"; do echo "conflicts ${e}"; done)
done

exit "${rc}"
