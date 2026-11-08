# retroarch patches

What this package carries and why, one entry per patch. How each patch works is in its header.

## Base

v1.22.2 tag (Arch's build, its retroarch-config.patch and ffmpeg-9.patch kept verbatim)

It shadows the base by repo order and conflicts with any pocknix-base-lock but the one it was
built against (a base move stops -Syu until it is rebuilt).

Last rebased: 2026-11-08 (initial).

## Carried

- **0001** With automatic fullscreen size (video_fullscreen_x/y 0) on a scaled or rotated Wayland
  output, the menu opens zoomed with only a corner on screen: the first size query returned the
  raw wl_output mode where set_video_mode wants surface coordinates. It now returns the mode
  rotated for the output transform and divided by the scale. Source: ours; upstream: not filed.
  Drop: the condition is in the patch header.

## Not taken

None.

## Retired numbers

None.
