#!/usr/bin/env bash
# This script updates the icon files from the svg file.
# It assumes that the svg file is square.
set -euo pipefail
set -x
cd "$(git rev-parse --show-toplevel)/assets/icon"

src="${VC_TERMINAL_ICON_SRC:-../../vc_terminal.svg}"

conv_opts="-colors 256 -background none -density 300"
if [[ -n "${CONVERT_BIN:-}" ]]; then
  convert_bin="$CONVERT_BIN"
elif command -v magick >/dev/null 2>&1; then
  convert_bin="magick"
else
  convert_bin="convert"
fi

render_png() {
  local dim="$1"
  local output="$2"
  if command -v rsvg-convert >/dev/null 2>&1; then
    rsvg-convert -w "$dim" -h "$dim" "$src" -o "$output"
  else
    "$convert_bin" $conv_opts -resize "!${dim}x${dim}" "$src" "$output"
  fi
}

# the linux icon
render_png 128 ../icon/terminal.png

for dim in 16 32 128 256 512 1024 ; do
  render_png "$dim" "icon_${dim}px.raw.png"
  "$convert_bin" "icon_${dim}px.raw.png" -border '10%' -bordercolor 'rgba(0,0,0,0)' -resize "!${dim}x${dim}" "icon_${dim}px.png"
done
if command -v png2icns >/dev/null 2>&1; then
  png2icns ../macos/WezTerm.app/Contents/Resources/terminal.icns icon_*px.png
elif command -v iconutil >/dev/null 2>&1; then
  rm -rf terminal.iconset
  mkdir terminal.iconset
  cp icon_16px.png terminal.iconset/icon_16x16.png
  cp icon_32px.png terminal.iconset/icon_16x16@2x.png
  cp icon_32px.png terminal.iconset/icon_32x32.png
  render_png 64 terminal.iconset/icon_32x32@2x.raw.png
  "$convert_bin" terminal.iconset/icon_32x32@2x.raw.png -border '10%' -bordercolor 'rgba(0,0,0,0)' -resize "!64x64" terminal.iconset/icon_32x32@2x.png
  cp icon_128px.png terminal.iconset/icon_128x128.png
  cp icon_256px.png terminal.iconset/icon_128x128@2x.png
  cp icon_256px.png terminal.iconset/icon_256x256.png
  cp icon_512px.png terminal.iconset/icon_256x256@2x.png
  cp icon_512px.png terminal.iconset/icon_512x512.png
  cp icon_1024px.png terminal.iconset/icon_512x512@2x.png
  iconutil -c icns terminal.iconset -o ../macos/WezTerm.app/Contents/Resources/terminal.icns
  rm -rf terminal.iconset
else
  echo "png2icns or iconutil is required to build terminal.icns" >&2
  exit 1
fi

# Clean up
rm -f icon_*px.png icon_*px.raw.png

# The Windows icon
"$convert_bin" ../icon/terminal.png -define icon:auto-resize=256,128,96,64,48,32,16 ../windows/terminal.ico
