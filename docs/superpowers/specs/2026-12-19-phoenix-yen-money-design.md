# HPA-955: Money in yen (design)

**Status:** Implemented on this PR.
**Linear:** [HPA-955: Show all money in yen (every amount times 100)](https://linear.app/cwchanap/issue/HPA-955/show-all-money-in-yen-every-amount-times-100)
**Baseline:** main `2e21ddde072db3f8d72d2b0ae8c5e3823cba17af` (2026-12-19 planning).
**Relations:** HPA-955 has no blockers. It blocks HPA-957, the story core, whose copy quotes yen. HPA-1113 owns the new HUD layout and is not built yet.
**Plan:** [2026-12-19-phoenix-yen-money-implementation.md](../plans/2026-12-19-phoenix-yen-money-implementation.md)

## Goal and scope

The chapter 1 story, set in rural Japan, talks about money in yen. Every amount in the game switches from G to yen and is multiplied by 100. Balance and pacing do not change: a new run starts with ¥15,000 instead of 150G. One PR.

**In scope**

- Every money value in the rules tables, multiplied by 100 and stored as whole yen.
- One stateless formatter, `MoneyText`, that draws every amount on screen ("¥15,000"), the way `DateText` draws every date.
- Every player-facing string that shows G now gets its amount from the formatter. The changed CSV rows keep their en, zh_TW and ja columns.
- Save schema 11 → 12, so old G saves are refused. There is no migration.
- Tests and docs that quote G amounts now quote yen.

**Non-goals**

- Any balance change. Prices stay the same in real terms, and every ratio (profit per night, affordable quantity, the M maximum) is unchanged.
- The HPA-1113 HUD layout. This ticket keeps today's HUD and changes only its money text. The Yen.png parity check covers money format and placement, not HPA-1113's layout.
- Story copy, Messages and the banner (HPA-957).
- Per-locale currency forms such as "15,000円", or compact forms such as "¥1M". The ticket fixes "¥15,000" for all three languages.
- Migrating old saves, a G→yen conversion constant, or any legacy fallback.

## Money today (baseline)

**Values.** Five rules tables hold every amount:

| Table | Value | G | Yen |
| --- | --- | --- | --- |
| `GameRules` | `STARTING_MONEY` | 150 | 15,000 |
| `GameRules` | `SEED_PRICES` (12 crops) | 20, 30, 70, 15, 45, 110, 60, 30, 70, 35, 25, 50 | each × 100 |
| `GameRules` | `SALE_VALUES` (12 crops) | 35, 75, 140, 26, 80, 200, 110, 60, 145, 80, 55, 110 | each × 100 |
| `CatalogRules` | `DELIVERY_FEE` | 10 | 1,000 |
| `CatalogRules` | Efficient Can / Light Hoe / Harvest Basket `price` | 200 / 180 / 120 | 20,000 / 18,000 / 12,000 |
| `CraftRules` | Warehouse shelves upgrade `money`, steps 1–3 | 200 / 400 / 800 | 20,000 / 40,000 / 80,000 |
| `ItemRules` | Bamboo basket / Charcoal / Clay pot `value` | 25 / 45 / 20 | 2,500 / 4,500 / 2,000 |
| `ContentRules` | `PROMISING_SHIPPED_VALUE` / `HEART_SHIPPED_VALUE` | 150 / 300 | 15,000 / 30,000 |

Everything else derives from these: payouts, parcel totals, the cheapest-seed tip, the month report's tiers, and the affordable maximum. The affordable maximum is an integer division, `(money − fee) / price`. Multiplying every term by 100 leaves its result unchanged.

**Rendering.** About 42 places build money text by hand with `"%dG"`, in ten files: `hud_chrome.gd` (wallet, bin pill), `shop_panel.gd`, `shipping_panel.gd`, `kumo_mart_panel.gd`, `bag_panel.gd`, `almanac_panel.gd`, `workbench_panel.gd`, `morning_summary_panel.gd`, `month_report_panel.gd` and `ui_style.gd` (`need_chips()`, the warehouse upgrade cost chip). `strings.csv` has 14 `%dG` rows. Three of them are dead: no code uses them. One more row, the Japanese for "Best return per seed coin.", says "種代1G".

## Design

### `MoneyText`, the one formatter

`scripts/ui/money_text.gd`, `class_name MoneyText extends RefCounted`, sits beside `DateText`:

```gdscript
## "¥15,000": every amount on screen (HPA-955). The same in en, zh_TW and ja.
static func yen(amount: int) -> String
## "+¥7,000": a payout still to come.
static func gain(amount: int) -> String
```

- The output is "¥" (U+00A5), then the digits grouped in threes with commas. A negative amount, which no view shows today, starts with an ASCII hyphen: "-¥500". `gain()` adds "+" for 0 or more ("+¥0") and returns `yen()` as is for a negative amount, so it never writes "+-". M PLUS 1 and Noto Sans TC both carry ¥.
- `MoneyText` is not translated: all three languages write the same text, so a template row with three identical columns would only add noise. If a later locale needs another form, this one function changes.
- `TextServer.format_number()` is not used: it localises digits but does not group them.
- Views never format money by hand. A guard test fails on any `%dG` left in `scripts/` or `strings.csv`.

### Strings

Each money placeholder changes from `%dG` (an int) to `%s` (a `MoneyText` result), and each row's translations are kept:

| Old key | New key |
| --- | --- |
| `Shipping payout +%dG` | `Shipping payout %s` (with `MoneyText.gain()`) |
| `%d in bag · %dG each` | `%d in bag · %s each` |
| `Ship %d · %dG` | `Ship %d · %s` |
| `%dG each · %d nights · %d held` | `%s each · %d nights · %d held` |
| `Need %dG` | `Need %s` |
| `Buy %d · %dG` | `Buy %d · %s` |
| `%dG delivery` | `%s delivery` |
| `Paid %dG` | `Paid %s` |
| `Order · %dG` | `Order · %s` |
| `Sells %dG` | `Sells %s` |
| `Sells for %dG` | `Sells for %s` |

- The three dead rows are deleted: `%dG buy · %dG sell`, `Shipped: %d crops · %dG` and `Final money: %dG`.
- The Japanese for "Best return per seed coin." changes from "種代1Gあたり…" to "種代1円あたり…".
- Untranslated labels such as `"%dG" % x`, `"+%dG" % x`, the `"0G"` placeholders and Kumo Mart's `"%dG × %d"` call `MoneyText` directly.
- `ShopPanel.money_text()`, a test seam, returns the label as shown ("¥15,000"). It no longer strips a suffix.

### Values

Each table holds literal whole yen (for example `const STARTING_MONEY := 15000`), as the ticket asks, and stays the only source. There is no `× 100` constant, because nothing in G is left to convert.

### Save

`SaveFileCodec.SCHEMA_VERSION` goes from 11 to 12. No field changes: a v11 save would read its G amounts as yen, so the version bump refuses it, and Continue stays disabled for v11 saves. As before, there is no migration.

### Layout

"¥1,000,000" (10 characters) replaces strings such as "150G" (4 characters).

- The HUD wallet and bin pills sit in the top-right `SIZE_SHRINK_END` column, so they grow leftward. The bag and market pills below them stay put.
- The risk is in the fixed-width cards: the Seed Shop and shipping headers, the Kumo Mart wallet and receipt, the workbench header, the morning summary's Bank card (its named rows; the dense chips show counts only), the month report stats, and the warehouse upgrade chips.
- The fix rule: when a containment test fails, shrink only that label's font size or spacing. Redesign nothing. HPA-1113 owns the HUD layout.

### Parity target

Yen.png and the HTML study show HPA-1113's future HUD. Parity for this ticket means these, on today's HUD:

- A coin, then the yen amount, in the wallet pill.
- The pending payout reads "+¥7,000 tomorrow".
- Thousands separators.
- The bag count and the market countdown stay visible beside a ¥1,000,000 balance.

Differences in HUD layout from Yen.png are expected; HPA-1113 owns them.

## Testing

| What | Where |
| --- | --- |
| Formatter: 0, 999, 1,000, 15,000, 1,000,000, negative; `gain()` for positive, 0 and negative | new `tests/unit/test_money_text.gd` |
| No `%dG`/`<digits>G` money text in `strings.csv` (all columns) or in quoted string literals in `scripts/**/*.gd` (scenes hold no text) | added to `tests/unit/test_localisation.gd` |
| Every surface that shows money fits a ¥1,000,000 balance in en, zh_TW and ja, including the largest affordable actions ("Buy 500 · ¥1,000,000", "Order · ¥1,000,000"): text inside its button or card, card inside the viewport or phone | a ¥1,000,000 case added to each existing locale-loop containment test |
| Rules values, sale/payout/parcel/upgrade math | existing unit tests, exact values × 100; a value under test stays a literal |
| Promising and Heart routes | `test_representative_reinvestment_route_reaches_promising()`, `test_upgrade_purchase_keeps_reinvestment_route_intact()` and `test_real_command_route_reaches_heart_of_the_harvest()`: three distinct routes, every amount × 100, shipped totals as literals |
| Buy → ship → sleep → credit with real input | existing godot-e2e scenarios, with their strings moved to yen |
| Visual fit and parity | MCP-driven run on macOS (see the plan) |

No new e2e scenario is needed: the existing day-one and Kumo Mart scenarios already debit, ship and credit with real input.
