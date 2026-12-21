#!/usr/bin/env bash
# Run from the repository root with ImageMagick 7. Reductions use area averaging.
set -eu
src=assets/sprites/hpa-956-review
props=assets/sprites/world-v2/cutouts
magick "$src/stone-source.png" -crop 456x500+391+128 +repage -scale 34x37! \
  -background none -gravity South -extent 192x192 -strip PNG32:"$props/boundary-stone-cracked.png"
magick "$src/stone-source.png" -crop 962x380+146+796 +repage -scale 184x92! \
  -background none -gravity Center -extent 192x96 -strip PNG32:"$props/boundary-stone-ring.png"
magick "$src/kenta-source.png" -scale 256x256 \
  \( -size 1024x1024 xc:black -fill white -draw 'circle 511.5,511.5 511.5,0' -scale 256x256 \) \
  -alpha off -compose CopyOpacity -composite -strip PNG32:assets/ui/portraits/kenta-avatar.png
