#!/bin/bash
# The compositor's rotation and scale, from the board's device.conf, once per user: a config the
# user (or a settings app) already wrote wins. The kscreen tokens map to wl_output transforms.
case ":${XDG_CURRENT_DESKTOP:-}:" in *:mechanix:*) ;; *) exit 0 ;; esac

conf="${XDG_CONFIG_HOME:-${HOME}/.config}/mechanix-comp/config.toml"
[ -e "${conf}" ] && exit 0

for _dc in /usr/lib/pocknix/device.conf /etc/pocknix/device.conf; do
  [ -r "${_dc}" ] && . "${_dc}"
done
case "${POCKNIX_DESKTOP_ROTATE:-left}" in
  left)     transform=90 ;;
  right)    transform=270 ;;
  inverted) transform=180 ;;
  *)        transform=normal ;;
esac
# An unknown board's panel may already be upright: guessing a rotation would fight it.
[ "${POCKNIX_BOARD_UNKNOWN:-0}" = 1 ] && transform=

mkdir -p "$(dirname "${conf}")"
{
  echo "[output]"
  [ -n "${transform}" ] && echo "transform = \"${transform}\""
  echo "scale = ${POCKNIX_DESKTOP_SCALE:-2.5}"
} > "${conf}"
