# es-de patches

What this package carries and why, one entry per patch. How each patch works is in its header.

## Base

v3.5.0 tag tarball, with FreeImage 3.18.0 and libgit2 1.9.4 built in (upstream's macOS pins)

It links the base's ffmpeg, icu and poppler and conflicts with any pocknix-base-lock but the one
it was built against (a base move stops -Syu until it is rebuilt).

Last rebased: 2026-11-08.

## Carried

- **0001** ES-DE renders at the output's physical resolution on a scaled Wayland output (1920x1080
  at scale 2.5) even where SDL sizes windows in logical units (a real SDL2, or sdl2-compat with
  SDL_VIDEO_WAYLAND_SCALE_TO_DISPLAY=0); otherwise it drew 768x432, stretched blurred. Source: ours;
  upstream: not filed. Drop: the condition is in the patch header.

## Not taken

None.

## Retired numbers

None.
