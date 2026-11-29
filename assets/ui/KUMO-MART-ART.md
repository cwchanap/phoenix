# HPA-1338 Kumo Mart art

Store icons, the three specialty crops' UI art and their farm growth frames.

Everything was generated on 2026-11-28 with codex (`codex exec --model gpt-6-luna -c
model_reasoning_effort=xhigh --sandbox workspace-write`), using codex's built-in
image generation tool. The OpenAI Image API was the planned route, but the cloud
container could not reach it, so codex was used with the user's approval. The raw
files carry OpenAI's C2PA provenance chunk; codex does not report the image
model id.

Raw generations, the generator and the post-processing scripts live in the
Phoenix project files (`online-orders/hpa-1338/`), not in git. The review
evidence (contact sheets, 1080p captures and the atlas comparison) is attached
to HPA-1338 in Linear.

## Files

| File | Size | Raw pick |
| -- | -- | -- |
| `icons/kumo-mart.png` | 64×64 | `kumo-mart-1`, face painted out |
| `icons/light-hoe.png` | 64×64 | `light-hoe-1` |
| `icons/harvest-basket.png` | 64×64 | `harvest-basket-1` |
| `icons/parcel.png` | 64×64 | `parcel-1` |
| `crops/<crop>.png` | 64×64 | `crop-<crop>-1` |
| `crops/seed-packet-<crop>.png` | 64×64 | `packet-<crop>-1` |
| `crops/<crop>-art.png` | 320×200 | komatsuna `-2`, eggplant `-1`, melon `-1` |
| `../sprites/world-v2/crops.png` rows 4–6 | 256×576 atlas (2x; was 128×288) | `growth-<crop>-1` |

`<crop>` is komatsuna, eggplant and melon. Two candidates were generated per
item, and the pick was made by eye. The other candidates
are in the project files. Rows 1–3 of `crops.png` are unchanged.

## Icon size

The ticket asked for 32×32 icons. Cut from the 1254 px generations, they came out
distorted (ragged outlines, blended colours), and a hand-drawn 32×32 redraw was still too
low resolution for the owner, who asked for more resolution on 2026-11-28. The four icons
are therefore 64×64, cut with the same recipe as the crop icons (58 px box on a 64×64
canvas, below), which gave clean results there. `UiStyle.icon()` draws every icon through
a nearest-filtered `TextureRect` that scales to its box, so no UI code changed: the Kumo
Mart tiles and the Pause tile show them at 64 px (1:1) and the order sheet at 128 px
(2:1). `test_catalog_rules.gd` pins the new size. The hand-drawn 32×32 set
(`post/hand_icons.py`) and the with-face cloud (`post/out64/kumo-mart-with-face.png`)
are kept in the project files as alternates.

## Prompts

Every item sent one reference sheet with `-i`: existing art enlarged 8× with
nearest-neighbour on a grey backdrop (`ref-icons.png` for the icons, `ref-crop-icons.png`,
`ref-packets.png`, `ref-almanac.png` stacked at 3×, `ref-atlas.png` for the growth
frames). The wrapper told codex to use the image tool only, to copy the result
unchanged, and to treat the reference as a style sheet. Each brief ended with a
flat magenta background (`#FF00FF`, no gradient, shadow or ground) because the tool
does not return alpha: the squares came back 1254×1254 and the landscape items
1536×1024, all RGB on about (253,3,251), except `almanac-eggplant`, which came back
as real RGBA.

Shared blocks (the same text in every brief that names them):

- `[STYLE]`: refined 16-bit Japanese farming-RPG pixel art that matches the reference
  image exactly in palette, outline weight, shading and light direction (light from the
  top-left); crisp square pixel clusters on a regular grid, no anti-aliasing, no blur,
  no soft gradients, shade with flat colour steps; dark brown outlines about one pixel
  wide, warm earthy saturated colours; the reference is a contact sheet on a grey
  backdrop, so copy the style only; no text, letters, frame, border, cast shadow or
  scenery.
- `[SINGLE]`: draw one subject, centred, filling about 80 percent of the canvas.
- `[ICON_NOTE]`: a 32 by 32 pixel UI icon shown at 2× to 4×, so keep it bold and simple,
  with at most about 16 colours.
- `[CROP_NOTE]`: a 64 by 64 harvested-crop inventory icon with the same framing, size,
  detail and slight diagonal tilt as the reference turnip, potato and pumpkin.
- `[PACKET_NOTE]`: a 64 by 64 seed packet with the same shape, fold, tilt, paper colour and
  detail as the three reference packets; folded top, cream label panel with a small crop
  illustration, a border in the crop's colour and a small round seal.
- `[ALMANAC_NOTE]`: the same composition, detail and soil strip as the three stacked
  reference illustrations; wide landscape, no frame.
- `[GROWTH_NOTE]`: a four-stage growth sprite sheet in one horizontal row, each plant in
  its own quarter of the canvas on one shared baseline, no soil or shadow, stage 1 a tiny
  two-leaf sprout and stage 4 about eight times its area, recognisable from stage 2.

Per-item subject text:

- `kumo-mart`: app icon for an online shop; a fluffy white cloud with soft sky-blue
  shading and a deep blue outline, a kraft-paper shopping bag with two handles tucked in
  front of its lower half, a tiny blue cloud mark on the bag, bright white cloud because
  it sits on a blue tile.
- `light-hoe`: a lighter, sleeker upgrade of the reference hoe, same diagonal composition,
  slim pale ash-wood handle with a short blue grip wrap, slim bright polished steel blade
  with a light blue tint.
- `harvest-basket`: woven wicker basket with an arched handle, leafy green tops, a purple
  and white turnip and a small orange pumpkin peeking over the rim.
- `parcel`: taped cardboard parcel, three-quarter isometric like the reference crate,
  lighter top face, pale blue tape across the top and down the front, small white label
  with a tiny blue cloud symbol.
- `crop-komatsuna`: one bunch, upright dark-green glossy leaves with wavy edges, thick pale
  lime stems, cut white root end, no soil.
- `crop-eggplant`: one slim, elongated, slightly curved glossy deep purple eggplant with a
  bright top-left highlight, green spiky calyx cap and short stem, angled diagonally.
- `crop-melon`: one round netted muskmelon, pale green to cream rind with a fine raised
  diamond net, a darker stripe or two, short brown T-shaped stem.
- `packet-komatsuna` / `packet-eggplant` / `packet-melon`: the crop's illustration on the
  label; borders and seals deep green and teal, dark indigo (apart from the turnip
  packet's violet), and warm yellow and lime.
- `almanac-komatsuna`: several upright dark-green leaf bunches on thick pale lime stems
  rising from the soil, a few smaller leaves beside them.
- `almanac-eggplant`: a stem tied to a wooden stake, broad green leaves with purple veins,
  two or three small purple star flowers, three glossy purple eggplants with green caps.
- `almanac-melon`: a vine along the soil, broad lobed leaves, curling tendrils, a couple of
  small yellow flowers, one big pale green netted melon with a T-shaped stem.
- `growth-komatsuna`: stage 2 a rosette of four leaves; stage 3 about seven leaves; stage 4
  about ten dark green leaves on thick pale lime stems, taller than wide, no bulb.
- `growth-eggplant`: stage 2 a small bushy plant with purple-tinted leaves; stage 3 taller
  with small purple star flowers; stage 4 tall and bushy with three hanging purple eggplants.
- `growth-melon`: stage 2 a low vine with round leaves; stage 3 a wider vine with a yellow
  flower and a small melon; stage 4 a wide low vine with one big pale netted melon, paler
  and rounder than the pumpkin.

## Post-processing

The 64×64 icons and crop art, the 320×200 Almanac art and the growth frames were cut from the
raw images in the cloud with Pillow, NumPy and SciPy:

1. Key out the background: pixels within a summed RGB distance of about 98 from the
   corner colour (magenta) go transparent everywhere, including pockets inside handles
   and leaves. `almanac-eggplant` used its own alpha.
2. Binarise alpha at 0.5 and erode the rim in proportion to the downscale (1 to 6 source
   pixels) so no magenta fringe survives; drop specks.
3. Crop to the content, fit it into a box on the target canvas, and downscale with a
   premultiplied box filter (colour taken from opaque pixels only). Final alpha is 0 or 255.
   - Icons and crop icons: a 58 px box on 64×64; packets: 52×58.
   - Almanac art: contained in 320×200 and bottom-aligned, so the soil rests on the edge.
   - Growth frames: split the row at its empty column gaps, one common scale chosen so the
     stage 4 plant fits 28×34 px, bottom-aligned at y = 47 like the existing frames
     (ground contact at the frame's bottom row). Per-crop tuning by eye on tilled soil:
     Eggplant stages 1 to 4 ×1.15, 1.4, 1.2 and 1.05; Melon stage 2 ×1.25 and stage 3
     ×1.1. Every stage then gets a selective outline (the value of opaque pixels that
     touch transparency is multiplied by 0.7, or 0.8 for eggplant) and a saturation lift
     (1.15, or 1.4 for eggplant), because the tiny sprites lost their dark outline in the
     downscale.
4. `kumo-mart.png`: codex drew a smiling face on the cloud. The face (eyes, cheeks, mouth)
   was painted out of the raw image with a flat white rectangle before processing. The
   with-face version is kept as an alternate.
5. `crops.png`: the old 128×144 atlas is pasted unchanged at the top and the three new
   rows are appended. Compared with `origin/main` at `f14af8a`, 0 of the 18,432 pixels
   in rows 1–3 differ.

The nine new crop PNGs have hand-built `.import` sidecars (same settings as the turnip
files, md5 path hash, fresh UIDs); a headless Godot 4.7.1 import left all of them
byte-identical.
