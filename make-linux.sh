#!/bin/bash
# Builds the Linux app and packs it, with its icon and menu entry, into
# build/klondike-noir-linux-<arch>.tar.gz (unpack it over /usr, or let packaging/arch/PKGBUILD do so).
# Needs Swift 5.9 or later, and the GTK 4 (4.12+) and PulseAudio client development files.
set -euo pipefail
cd "$(dirname "$0")"

# Swift itself is linked in, so players only need GTK 4 and a PulseAudio or PipeWire client library.
OPTIONS=(-c release --product klondike-noir --static-swift-stdlib)
swift build "${OPTIONS[@]}"
BINARY="$(swift build "${OPTIONS[@]}" --show-bin-path)/klondike-noir"

ID=io.github.vanseters.KlondikeNoir
STAGE=build/linux
rm -rf "$STAGE"
install -Dm755 "$BINARY" "$STAGE/bin/klondike-noir"
strip "$STAGE/bin/klondike-noir"
install -Dm644 "packaging/linux/$ID.desktop" "$STAGE/share/applications/$ID.desktop"
install -Dm644 LICENSE "$STAGE/share/licenses/klondike-noir/LICENSE"
for size in 48 64 128 256 512; do
  install -Dm644 "packaging/linux/icon-$size.png" "$STAGE/share/icons/hicolor/${size}x$size/apps/$ID.png"
done

OUT="build/klondike-noir-linux-$(uname -m).tar.gz"
tar -C "$STAGE" --owner=0 --group=0 -czf "$OUT" bin share
echo "Built $OUT"
