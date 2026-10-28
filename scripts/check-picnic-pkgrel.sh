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

exit "${rc}"
