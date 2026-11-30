# HPA-689 cast art

The portraits and `assets/sprites/villagers.png` were generated with the
built-in image generation tool. The runtime portraits are fitted to a 300×420
transparent canvas; the three world sprites are cropped, alpha-thresholded,
and resized with nearest-neighbour sampling into 32×48 frames in Sato, Gen,
Hana order. Their visible feet align with the player sprite.

Portrait prompt shared by all three: transparent waist-up character portrait
for a cozy rural Japan farming game; 3/4 view, expressive face, refined 16-bit
Japanese farming RPG pixel art, warm earthy palette, dark brown outlines,
crisp pixel clusters, no scenery, text, or border.

- Sato-san: Japanese male shopkeeper in his 50s, short dark hair lightly
  graying, cream work apron over a muted indigo shirt, pencil and ledger pocket.
- Gen-san: Japanese retired farmer in his 70s, weathered skeptical face, gray
  hair, broad woven straw hat, moss-green farm jacket, earthy work clothes.
- Hana: Japanese station cafe owner in her late twenties, thoughtful expression,
  dark brown shoulder-length hair, dusty rose blouse, beige cafe apron.

World sprite prompt: use the matching generated portrait for character identity
and the existing player walk sheet for style and proportions; create one idle,
full-body sprite on a transparent background, with crisp low-resolution pixel
clusters and the portrait's clothing and colors. No ground or shadow.


# HPA-1361 world sprites at 2x

`assets/sprites/player-walk-2x.png` (256×384, a 4×4 grid of 64×96 frames, rows Up,
Right, Down, Left; column 0 idle, columns 1–3 the strides) and
`assets/sprites/villagers-2x.png` (192×96, Sato-san, Gen-san, Hana) redraw the
four characters at twice the pixel density, to match the 2x props of HPA-1362.
HPA-1384 switched the scenes over (scale 0.5, offset `(0, -40)`, linear filter) and
deleted the old 32×48 `player-walk.png` and `villagers.png`; the 1x sheets and the
nearest-neighbour recipe above survive only in git history.

Both sheets were generated on 2026-11-29 on the owner's Mac by codex (`codex exec
--model gpt-6-luna -c model_reasoning_effort=xhigh`), which called the OpenAI Image
API edits endpoint with `model=gpt-image-2` and `quality=high`, three candidates
per request; the picks were made by eye. The ticket named "gpt image 2.6"; the API has
no such model id, so `gpt-image-2`, the current GPT Image model, was used. Raw
generations, references, the generator and the post-processing scripts are in the
Phoenix project files (`hpa-1361-sources.zip`), not in git.

## References

- Player: the current `player-walk.png` enlarged 8× with nearest-neighbour on flat
  magenta. At 1024×1536 that is exactly the new 64×96 grid at 4×, so it fixes the
  cells, poses and baseline.
- Villagers: a 1536×1024 lineup on magenta, at one scale: the new player's Down idle
  (from the picked player take) beside today's three villagers enlarged 12×, plus the
  three portraits from `assets/ui/portraits/` side by side. A first attempt with the
  old sprites, the portraits and the old player sheet as references came back with
  adult proportions and tiny heads, which read worse than today's sprites, so it was
  dropped.

## Prompts

Player (picked take 2 of 3):

```text
Redraw this sprite sheet at twice the pixel density. It is the walk-cycle sheet of the player farmer in Phoenix, a cozy isometric farming game. The reference shows today's 4 by 4 grid of 32 by 48 pixel frames enlarged 8 times. Redraw it as a 4 by 4 grid of 64 by 96 pixel frames enlarged 4 times: every grid cell stays 256 by 384 canvas pixels, and one art pixel becomes a 4 by 4 canvas block instead of 8 by 8. Keep everything the reference fixes: the same character, the same sixteen poses in the same cells, the same proportions, the same silhouette size and position inside each cell, and every planted boot sole on the same baseline as the reference. Rows from the top: walking away from the viewer (back view, no face), facing screen right, facing the viewer, facing screen left. Column 1 is the relaxed idle; columns 2 to 4 are the walk strides: first contact stride, passing pose, opposite contact stride with the other leg and arm forward. The character: straw hat with a teal band, tousled chestnut-brown hair, warm tan skin, teal work shirt, dark blue-indigo overalls, brown work boots. Add the detail the doubled resolution allows: a readable face with eyes, brows, nose and mouth in the side and front views; separate hair locks; the woven straw texture and teal band of the hat; the shirt collar and rolled sleeves; overall straps, buckles, buttons and pocket seams; hands with a thumb; laced boots with darker soles. No tools or items, no shadows. Style: refined 16-bit Japanese farming-RPG pixel art in exactly the reference's palette, outline weight and shading, with light from the top-left. Crisp square pixel clusters on one regular grid, no anti-aliasing, no blur, no soft gradients, no painterly brushwork; shade in flat colour steps. Dark brown outlines one art pixel wide. This is NOT a smooth upscale of the reference: redraw it with pixels half the size, so there is room for more detail. Background: one flat solid pure magenta (#FF00FF) fill everywhere outside the characters. No gradient, no cast shadow, no ground, no grid lines, no frame, no labels, no text.
```

Villagers (picked take 2 of 3):

```text
The first image is a lineup drawn at one scale: on the far left the player farmer of Phoenix, a cozy isometric farming game, already redrawn at the new pixel density; to his right today's three town villagers, left to right Sato-san, Gen-san and Hana, still at the old, coarse resolution. Redraw the three villagers at exactly the farmer's pixel density, size and chibi proportions: the head including hair is about a third of the total height, a short sturdy body, short legs, a large readable face; the same outline weight, palette and light from the top-left as the farmer. Keep the farmer in the first column unchanged as the scale reference. Keep every figure in its own column, the same height as the farmer give or take a hat, with all boot soles on one shared baseline. Each villager stands in a relaxed idle, facing the viewer with a slight three-quarter turn. The second image holds their portraits, which fix each identity: follow them for face, hair and clothes, but not for proportions. Sato-san: Japanese shopkeeper in his 50s, short dark hair going gray, kind face, cream work apron over a muted indigo shirt with rolled sleeves, a pencil and a small ledger in the apron's chest pocket, dark trousers, brown shoes. Gen-san: retired Japanese farmer in his 70s, weathered face with a gray moustache and stubble, gray hair under a broad woven straw hat, white towel around his neck, moss-green farm jacket, brown work trousers and boots. Hana: Japanese station cafe owner in her late twenties, shoulder-length dark brown hair with a small white flower clip, gentle face, dusty rose blouse, beige cafe apron tied at the waist, brown skirt, small shoes. Use the doubled resolution for detail: eyes, brows and mouth, hair strands, hands with a thumb, apron ties, pockets and the clothing details above. Style: refined 16-bit Japanese farming-RPG pixel art in exactly the reference's palette, outline weight and shading, with light from the top-left. Crisp square pixel clusters on one regular grid, no anti-aliasing, no blur, no soft gradients, no painterly brushwork; shade in flat colour steps. Dark brown outlines one art pixel wide. This is NOT a smooth upscale of the reference: redraw it with pixels half the size, so there is room for more detail. Background: one flat solid pure magenta (#FF00FF) fill everywhere outside the characters. No gradient, no cast shadow, no ground, no grid lines, no frame, no labels, no text.
```

## Post-processing

The raw images came back as RGB on flat magenta. With Pillow, NumPy and SciPy:

1. Key out the background: pixels within a summed RGB distance of 98 from the corner
   colour go transparent; connected specks under 40 source pixels are dropped.
2. Alpha uses the whole keyed silhouette, so outlines keep their width; colour is
   averaged only from pixels that are one pixel inside it and not magenta-tinted, so
   no fringe survives.
3. Reduce each figure with a premultiplied area average (`Image.BOX`), then binarise
   alpha at 0.5. One scale for every frame of a sheet: the player's tallest frame
   becomes 72 px (today's 36, doubled), which keeps the walk bob; the villagers use
   the scale that makes the lineup's farmer as tall as the finished player's Down idle,
   so their art pixels match the player's.
4. Place each frame with its lowest opaque row on y = 87 (8 px of clear rows under the
   boots, today's 4 doubled) and its silhouette centred on x = 32.

No palette reduction: at half scale with the linear filter the averaged colours read
clean. The `.import` sidecars are the ones Godot 4.7.1 generated, with the same
settings as `player-walk.png.import`.
