# HPA-956 · Chapter 1 art

The [S3 scene](https://app.notion.com/p/438586265aa981509417ce7ed30ebf11) describes a squared stone with a diagonal break through its worn lettering. Nothing grows in the soil immediately around it.

## Integration

- Place `boundary-stone-ring.png` (192×96) centered on the ground, below the player and marker. Its 184×92 oval spans about two cells across the isometric grid.
- Place `boundary-stone-cracked.png` (192×192) at the same position with its bottom center anchored to the ground. The visible stone occupies 34×37 pixels. Use one cell for its footprint. Both sprites use 0.5 scale and linear filtering.
- Use `kenta-avatar.png` (256×256) directly at 54 or 40 pixels. The circular crop is included.

## Generation and export

OpenAI built-in image generation in Codex Cloud, with the owner's approval for the fallback. The tool did not expose a model ID. Both original 1254×1254 PNGs live here in DVC. The stone sheet used native transparency. The avatar used an opaque sky blue background.

Run `bash assets/sprites/hpa-956-review/build.sh` from the repository root after restoring the two sources. The script separates the stone and soil, fits the soil to the 2:1 projection, pads both layers and applies a supersampled circular mask to Kenta. ImageMagick 7 uses area averaging for each reduction.

The [contact sheet](https://github.com/cwchanap/phoenix/blob/46991d6d922ffa09f77725ea541f5e1e9c233158/docs/superpowers/validation/hpa-956-comparison.png) composites Godot 4.7.2 imports with existing farm grass, fences, bushes, reeds and Kenji's right-facing idle frame at 3× camera zoom. The avatar samples use area averaging.

## Stone and soil

References in order were the farm mockup crop from HPA-956, world-v2 rocks and the stone lantern.

Generate a square transparent sprite sheet of just TWO distinct, isolated game assets, stacked vertically with clear transparent gap. The attachments are for style, illumination and isometric angle only. Match their cozy rural Japan pixel art, economical hand placed square pixels, distinct muted earthy colors, dark warm thin pixel outlines, upper left sunlight. TOP HALF centered: one short squat knee high rectangular squared ancient Japanese farm boundary stone slab standing upright, half buried, viewed isometric from above with broad front and narrow right face, warm chalky grey white weathered granite. Absolutely essential a prominent jagged deep dark diagonal open fracture from upper right through middle to lower left splitting the slab into two close matching halves with slight offset at the top, through the entire stone. A single vertical column of faint ancient eroded illegible engraved marks on its face interrupted by the split. A little old olive moss on a corner. Worn chipped but recognizably squared edges, small uneven dirt line flush to bottom, no ground, no base, no grass, no cast shadow. About as wide as tall, fills top 44 percent of image height. BOTTOM HALF centered: separate flat solid filled oval patch of dry warm umber sandy bare earth, width twice height, irregular broken pixel fringe, some scattered ochre crumbs, small stones, tiny sparse darker cracks. Entire center filled with dirt. Completely barren, no plants or grass, no object, no hole, no raised rim, no thickness or cliff. This is a ground decal beneath the marker but drawn separately with no marker on it here. No labels, divider lines, frame, backdrop, glow or text. Leave transparent margins all around both.

## Kenta

References in order were Sato and Hana from the cast portraits.

Create one square game avatar. Use the two attached cast sprites as exact art style references only. Draw an entirely new character in their expressive Japanese farming RPG pixel portrait style, warm dark brown ink outline, crisp chunky visible pixel clusters, subtle warm blush, economical cel shading. Tight closeup of Kenta, friendly tired 30 year old Japanese Tokyo software engineer, slight three quarter facing viewer, short tousled almost black hair with navy highlights and messy little cowlick, distinctive thick dark rectangular glasses with clear lenses, expressive slightly sleepy open eyes, subtle lower eyelid shadows, gentle wry closed mouth smile. Blue gray zip hoodie open over white collared office shirt with bright teal company lanyard visible on both sides of neck. Head and top of shoulders only. Big face is the focus, head including hair fills 74% of height, eyes centered, silhouette composed to read in a circle at 40px. Full bleed square with solid pale sky blue background all the way to all edges, shoulders extend off bottom. NO drawn circle, text, lettering, logo, scenery, badge, border or effects.
