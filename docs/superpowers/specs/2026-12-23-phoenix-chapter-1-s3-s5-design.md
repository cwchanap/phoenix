# HPA-958: Chapter 1, the stone, three town talks and the 1 June morning (design)

**Status:** Implemented in this PR.
**Linear:** [HPA-958](https://linear.app/cwchanap/issue/HPA-958)
**Baseline:** main `11719b5`
**Story source:** Notion [script v3](https://app.notion.com/p/438586265aa981509417ce7ed30ebf11) and [event table](https://app.notion.com/p/438586265aa981b3ba35c6c5c97f2592)
**Builds on:** [the story core (HPA-957)](2026-12-21-phoenix-story-core-design.md). HPA-959 adds the sounds.

## Goal and scope

Finish chapter 1: Kenji finds a cracked stone (S3), three residents each say something slightly off (S3, S3.5, S4), and on 1 June the field has withered overnight (S5). One PR.

**Non-goals:** new sounds or music, new art, Komatsuna withering at every season change, clues, save migration (schema 13 saves leave Continue disabled), and a queue of waiting scenes.

## Beats

All are `SCENE` rows in `StoryRules.BEATS`, chapter 1.

| id | Trigger | Prerequisites | Lapses at S5 |
| --- | --- | --- | --- |
| `s3_stone` | E at the brush clump | from day 32 (1 April), cooldown | no |
| `s3_gen_san` | talk to Gen-san | after `s3_stone` | yes |
| `s35_cafe` | talk to Hana | after `s2_harvest`, spring, cooldown | yes |
| `s4_ledger` | talk to Sato-san | after `s3_stone`, days 76 to 92 (15 to 31 May), cooldown | yes |
| `s5_withered` | Kenji is on the farm | from day 93 (1 June) | n/a |

- `s2_harvest` and `s2_chat` also lapse at S5.
- New `Trigger` values: `STONE`, `VILLAGER_TALK` (the row's `villager` must match) and `ON_FARM`. `to_day` joins `from_day` as the last running day a row may play.
- "Cooldown" is the core's rule: 10 days after the last beat that played, whichever it was. Gen-san's talk has none, because it answers the find.
- `StoryRules.due_beat()` answers "is a beat waiting for this trigger" without changing anything. The farm uses it for the clump's prompt.

**S5's two openings.** A line may carry `field` (`FieldOpening.WITHERED` or `CLEAN`), `after` (a beat id that must have played) or `lapsed_by` (a beat id that must not have). `StoryRules.scene_lines(beat, snapshot)` returns the lines that apply, and the HUD hands those to the scene panel. S5 uses the first two: two openings and the flashback to Sato-san's ledger. S3's closing "I'll ask Gen-san" uses the third, because his talk lapses at S5 while the stone never does.

S5's row also has `quiet` (the music stops while it waits or plays) and `shows_field` (the camera frames the field above the text box, because the house door is a screen away from it).

## Session

New saved fields, schema 14:

| Field | Meaning |
| --- | --- |
| `husks` | `{cell, kind, growth}` for each crop the season change cleared last night |
| `last_season_withered` | how many crops the last season change cleared; S5's opening |
| `last_month_weather` | the closed month's weather, one entry per day; empty in the first month |

- `_end_day()` empties `husks`, then on a season's first morning fills it with what it clears and sets `last_season_withered`. If Kenji sleeps through 1 June indoors, the husks and the sunny weather stay while S5 still waits, so its scene shows the plants and the dry soil it speaks of; `acknowledge_scene()` then clears them.
- Planting on a husk's cell drops it. No other field action can reach a husk's cell: it is already tilled and has no crop.
- Tomorrow is always sunny when it is a season's first or last day (`GameRules.weather_for_day()`): S5's lines speak of dry, pale soil and dew on 1 June. The night's roll is still drawn, so other days keep their rolls.
- `inspect_stone(target)`: plays S3 at `WorldContract.STONE_CELL` when it is due (`STONE_FOUND`), and otherwise answers `NOTHING_TO_INTERACT`. No time or stamina.
- `talk_to()` marks the day's talk and gives the point as today, then plays a waiting beat instead of the daily line. The close-friend talk is not used up by it.
- `ON_FARM` beats play in `use_door()` on the way out and in `acknowledge_morning_summary()` when Kenji woke on the farm, and never while a morning summary is pending. The second also covers a market night and a Continue on 1 June. `pending_scene` stays unsaved.

## World and HUD

- **The stone stands at cell `(21, 16)`**, on the grass one cell west of the path between the yard gate and the field, so its bare ring stays on the grass. It is one blocking prop, `BoundaryStone`: the bush cutout until S3's scene has closed, then the cracked stone, with the flat bare ring under the farmer. Which one shows is derived from `story` and `pending_scene`.
- Its E region is in `WorldContract.interact_regions()`. `FarmMap.interact_regions()` leaves it out unless S3 waits, so an ordinary bush never takes E from the shipping bin.
- `FarmView` draws a husk with its own crop frame, greyed by a small shader (a modulate only scales channels, so it cannot take the green out of a leaf). Husks have no sparkle and no prompt of their own.
- The Calendar draws last month's weather on last month's page, also on its market day, so 31 May reads as sunny on 1 June.
- The story talk opens the story scene and not the dialogue card, so there is no gift row and no hearts. The resident's portrait stays up while Kenji speaks, darkened but opaque: the prologue's see-through dim would show the town through it.

## Copy

Every line is in `assets/i18n/strings.csv` in English, zh_TW and ja, translated from the Notion script. Changes from the script:

- 健二 is 健司, and 源叔 is 阿源伯, the names the game already uses.
- Stage directions that carry the story are narration lines (Kenji pulling his hand back, Hana's apron string, Sato-san lowering his voice and looking away, Kenji's deep breath). The small ones are left out.
- Moriyama's note in the prologue gains "Please don't let it go hungry."

## Points for the owner

1. The script names times of day ("that afternoon", "three in the afternoon"), but the scenes can play at any hour. The lines are kept as written.
2. The cooldown lets S3.5 play from 14 March, before the stone, if the player talks to Hana then. The stone then waits 10 days after it.
3. S4 needs a visit between 15 and 31 May. A beat played after 21 May pushes it past the end of May, and it is then missed.
