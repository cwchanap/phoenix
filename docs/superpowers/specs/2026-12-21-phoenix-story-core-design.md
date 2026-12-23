# HPA-957: Story core, shared scene player and Messages app (design)

**Status:** Implemented in this PR.
**Linear:** [HPA-957: Story core: shared scene player, Messages phone app, and the chapter 1 openers S1 and S2](https://linear.app/cwchanap/issue/HPA-957/story-core-shared-scene-player-messages-phone-app-and-the-chapter-1)
**Baseline:** main `eec95ff9c3028a1305dbe7fc3b8cf8f824d714db`
**Story source:** Notion [script v3](https://app.notion.com/p/438586265aa981509417ce7ed30ebf11) and [event table v2.2](https://app.notion.com/p/438586265aa981b3ba35c6c5c97f2592)
**Relations:** HPA-1113 (shortcut table), HPA-955 (yen) and HPA-956 (Kenta's avatar) are merged. HPA-958 adds S3 to S5 on this core, and HPA-959 adds its sounds.
**Plan:** [2026-12-21-phoenix-story-core-implementation.md](../plans/2026-12-21-phoenix-story-core-implementation.md)

## Goal and scope

The game has a prologue and then no story. This ticket adds the small core that chapter 1 runs on, and proves it with the first two beats: Kenta's first chat (S1) and the first Turnip harvest (S2). One PR.

**In scope**

- `StoryRules`: one stateless table of story beats.
- Two saved fields in `GameSession`: which beats played on which day, and how many chats were read. The save schema goes from 12 to 13.
- `LinePlayer`: the prologue's line playback, moved out of `OnboardingOverlay`. The prologue and a new `StoryScenePanel` both use it.
- `MessagesPanel`: a phone app on J with one chat, Kenta's.
- Unread badges on the HUD and phone tiles, and a banner when a chat arrives.
- The phone home change: Messages takes the Controls slot, and Controls moves beside Resume.
- S1 and S2 copy in English, zh_TW and ja.

**Non-goals**

- S3 to S5, farm story spots, story talks with residents and season-morning scenes (HPA-958).
- The Clues tab, the Local news chat and "ask / show a clue" (chapter 2).
- New sounds or music (HPA-959), and new art.
- Story Phase. It can be derived from the played beats, but nothing reads it yet, so no code is added for it.
- Save migration. Schema 12 saves leave Continue disabled, as with every earlier schema change.
- Deferred hardening: a queue of several waiting scenes, a chat list, typing indicators, timed message delivery, clicking the banner, and saving when a message is read.

**Visual targets** (attached to the ticket)

| Surface | Target | Notes |
| --- | --- | --- |
| HUD tiles, badge, banner | `Messages.png`, `Messages.html` | The banner text there is a spacing placeholder. |
| Phone home | `Messages-home.png`, `Messages.html` | |
| Messages app | `story-v2-mockup/stages/2-messages.html` | Its dates and copy are out of date. |
| Story scene | `story-v2-mockup/stages/5-scene-farm.html` | It shows S5; S2 uses the same box. |

`stages/1-hud.html` is replaced by `Messages.png`. `stages/3-clues.html` is chapter 2. Where a mockup disagrees with the ticket on dates or copy, the ticket and the Notion script win.

## Design

### Story table: `StoryRules`

A new file, `scripts/game/story_rules.gd` (`class_name StoryRules extends RefCounted`), stateless like `CraftRules`.

| id | Trigger | Condition | Content |
| --- | --- | --- | --- |
| `s1_chat` | `EVENING` | from 18:00 | 22 messages |
| `s2_harvest` | `CROP_HARVESTED` | Turnip | 12 scene lines |
| `s2_chat` | `EVENING` | from 21:00, after `s2_harvest` | 7 messages |

- Each row has `id`, `kind`, `chapter`, `trigger`, that trigger's condition (`minutes` or `crop`), and its content. `Kind` is a closed enum, like `CraftRules.Kind`: a `SCENE` row has `lines` and a `CHAT` row has `messages`.
- Scene lines use the prologue's `{kind, text}` shape with `ContentRules.LineKind`.
- A message is `{from, text}` or `{from, photo}`. `from` is the closed enum `Sender` (`KENJI`, `KENTA`) and `photo` is a `CropKind`.
- A row may also have these prerequisites:
  - `after`: beat ids that must have played;
  - `from_day`: the first running day it may play;
  - `seasons`: the `CalendarRules.Season` values it may play in;
  - `cooldown`: true to wait `COOLDOWN_DAYS` (10) after the last beat that played;
  - `lapsed_by`: a beat id that stops this one for good once it has played.
- S1 and S2 use only `after`. The ticket asks the table to carry the others, and they are one condition each. Unit tests cover them with rows written in the test.
- Functions:
  - `is_due(beat, trigger, value, played, day) -> bool`: `value` is the crop kind or the clock minutes. A beat that already played is never due.
  - `beat(id) -> Dictionary`.
  - `chats(played) -> Array[Dictionary]`: the arrived chats with their day, sorted by day, then hour, then table order.
  - `unread_count(snapshot) -> int`: arrived chats minus the read marker. Both badges and the app call it, so they cannot disagree.
  - `banner_preview(beat_id) -> String`: Kenta's first text message in that chat. S2's chat opens with Kenji's photo and Kenji's own text, so the first message is not safe to use.

HPA-958 adds its own `Trigger` values and rows. No hook for it is built here.

### Session state and commands

`GameSession` gains three fields:

| Field | In `state()` | In `snapshot()` | Meaning |
| --- | --- | --- | --- |
| `story` | yes | yes | beat id → running day it played |
| `messages_read` | yes | yes | how many arrived chats were read |
| `pending_scene` | no | yes | the scene waiting to be shown, or `&""` |

**Playing beats.** One private `_play_beats(trigger, value)` records every due beat with today's day. If the beat is a scene, it also sets `pending_scene`. While one scene waits, another scene beat stays unplayed until its next trigger. It is called from three places, each after all of the command's refusals:

- `harvest()`, with the harvested crop kind.
- `use_door()`, on the way into the house, with the clock.
- `sleep()`, before `_end_day()`, with 24:00 as the clock. A chat that had not arrived yet is therefore dated that evening, not the next morning.

The ticket suggests firing inside `_commit()`. `_commit()` receives only a result code, so it cannot see the crop, and by the time `sleep()` calls it the day has already moved on. The three calls keep the rule that matters: a refused command never plays a beat.

**Recorded when it fires.** A scene counts as played at the harvest, and `acknowledge_scene()` only clears `pending_scene`. This gives three results the ticket asks for:

- Esc and finishing end in the same state.
- A waiting scene refuses nothing, so the balance routes that harvest on day 4 and sleep run unchanged.
- A second Turnip harvest cannot fire S2 again.

`pending_scene` is not saved. The scene blocks the world until it is closed, and the game saves only overnight, so a real save never holds one. Quitting mid-scene rolls back to the morning, harvest included.

**Commands**

- `acknowledge_scene()` returns `SCENE_ACKNOWLEDGED`, or `NO_SCENE` when none is waiting.
- `read_messages()` sets `messages_read` to the number of arrived chats and returns `MESSAGES_READ`.
- Neither costs time or stamina. The success codes are silent and show no toast.

Reading is saved by the overnight save, like every other daytime command.

**Market night.** If the first Turnip is harvested on a month's last day and the night ends at the Harvest Market, Kenji neither enters the house nor lies down. S2's chat then arrives on the next evening. This follows from the ticket's rule and needs no code.

**Validation.** `SessionStateValidator` accepts `story` only with known beat ids and days from 1 to today, and `messages_read` only from 0 to the number of arrived chats. `restore_state()` turns the JSON values back into `StringName` and `int`.

### Shared line player: `LinePlayer`

`scripts/ui/line_player.gd` (`class_name LinePlayer extends Control`) takes over the generic half of `OnboardingOverlay`. The code moves; it is not copied.

| Moves to `LinePlayer` | Stays in `OnboardingOverlay` |
| --- | --- |
| the dock, name tag, role pill and body | `PrologueStage` and letterbox bars |
| portrait, narration with its scrim, and note card | scene tag, scene dots, fade through black |
| typing, name pop, note drop, portrait motion | Continue hint, Begin Day 1 and its glow |
| the line index and "finish the line, then advance" | the scene index |
| Enter, Space, click and Esc | the tutorial card |
| the keyed tween helpers | |

- `play(lines, portrait := -1, typing_delay := 0.0)` starts a list of lines. The delay applies to the first line only: the prologue passes `TYPING_DELAY_SECONDS` to wait out its fade from black, and a story scene passes nothing.
- `reshow()` redraws the current line after a language change. `stop()` kills every tween and settles.
- `advance(by_click := false)` and `skip()` are what the keys call, and what both owners' buttons call.
- `dock_footer()` and `dock_overlay()` are mounts for the owner's controls, in the way `PhoneFrame` offers mounts. The prologue puts Begin Day 1 in the footer; the story scene puts its dots and buttons there and its chapter pill in the overlay.
- `visible_text()` returns the text on screen, translated. The MCP driver uses it instead of private fields.
- Signals: `line_shown(index, first)`, `finished(by_click)` when the player advances past the last line, and `skipped` on Esc.
- `by_click` exists because a click on the prologue's last page does nothing today; only Enter, Space or the button begins Day 1. The overlay ignores `finished(true)` on its last scene.
- `locked` holds back only `advance()` (Enter, Space, click) while the prologue fades between scenes. Esc and `skip()` always work while the player is visible, as they do today.
- The overlay runs its own tweens (scene fade, tag, hint, glow) through the player's keyed helpers. One `stop()` therefore also cancels a scene fade in progress, so a skipped prologue cannot open its next scene.
- `animate` keeps its meaning. `OnboardingOverlay.animate` stays as the fixture switch and passes its value on.
- The overlay's `OpeningPanel` node becomes a `LinePlayer` with the same name, so the `find_child()` paths in today's tests keep working. The player builds all of its own nodes. The overlay then only **appends** the bars, the header and the fade on top, and never reorders the player's children. The picture is the same as today, because the bars and the header do not overlap the portrait, note or dock.

The look is a closed enum, `LinePlayer.new(Mode.PROLOGUE)` or `LinePlayer.new(Mode.STORY)`. The scrim, the floating narration and the note card are built only in `PROLOGUE`. `STORY` differs in these ways:

- Narration goes in the white box, with no name tag.
- Kenji's thoughts get a violet-to-blue name tag, a "Thinking" pill, and violet slanted text in parentheses. M PLUS 1 has no italic, so the slant is a `FontVariation` transform.
- A resident keeps the pink tag and their portrait. S2 does not use this; it is the code already moved from the prologue.

### Story scene: `StoryScenePanel`

`scripts/ui/story_scene_panel.gd` with a root-only scene file, like the other panels. It draws over the live game view, with no painting and no camera change.

- **Box:** 1680 px wide and at least 300 px tall, 120 px from the sides and 40 px from the bottom.
- **Top line:** violet to blue for thoughts, pink to orange otherwise.
- **Scene tag:** place and time ("Farm · 09:40") at (120, 44). The place comes from a new `GameRules.MAP_NAMES`, one name per `MapId` including Farmhouse. It replaces `TruckPanel.NAMES`, which has no name for the house.
- **Chapter pill:** "CHAPTER 1 · SPRING", top right of the box. The season comes from the day.
- **Footer:** one dot per line and "9 / 12", then Esc skip and an Enter Next button.

It is a session-driven modal like the morning summary, and it joins `_primary_modals`, so the farmer and the clock stop. `_open_modal()` and `close_modals()` treat it like the morning summary, so no other panel replaces it and a map swap does not restart it. `WorldShell` turns its `scene_acknowledged` signal into `acknowledge_scene()`.

**One session modal at a time.** `GameHud.render()` picks the winner in this order: month report, morning summary, story scene. It hides the others **before** it opens the winner. Without that order, a night that ends while a scene is showing would lock up: `_open_modal()` refuses the summary while another session modal is visible. The scene comes back once the summary is closed. Presenting the same beat again keeps the current line.

The harvest pose and pop still play, under the box, because `PlayerController` advances a pose while input is off. A held Space does not skip lines, because repeated key events are ignored.

### Messages app: `MessagesPanel`

`scripts/ui/messages_panel.gd` on the shared `PhoneFrame`, opened and closed with J like Kumo Mart.

- **Header:** "Messages" / メッセージ on a green-to-blue band, with an "N new" pill while there are new chats.
- **Contact card:** Kenta's avatar at 54 px, "Takahashi Kenta" and "Former colleague".
- **Chat:** a date pill per chat ("Mon 1 Mar · 18:00", from `DateText.with_weekday()` and the row's hour), Kenta's light bubbles on the left with a 40 px avatar, and Kenji's green bubbles on the right.
- **Photo:** a framed bubble with three Turnips from `UiStyle.crop_texture()`.
- **Scrolling:** W and S, holding repeats, with the held-key check `DecoratePanel` already uses. The whole history stays. The app opens at the first unread chat, or at the end if there is none.
- **Reading:** opening the app reads everything. Kenta's first message in each chat that was unread keeps a NEW tag, and the header keeps its pill, until the app closes. Marking the chats read re-renders the open panel at once, so `open_panel()` stores the old read count in `_unread_from` **before** the read signal goes out, and `present()` uses that stored value until the app closes.
- **Empty state:** before S1 the chat area shows "No messages yet."
- **Footer:** the scroll keys, and a clickable "J close" button named `CloseButton` like Kumo Mart's. The HUD and phone tiles are hidden while the app is open, so the mouse needs this one.

"1 unread" means one chat, not 22 messages, as the ticket's acceptance says.

### Shortcuts, badges and banner

- `AppShortcuts.APPS` gains `messages` between Kumo Mart and Settings: key J, action `toggle_messages`, icon `dialogue.png`, hue `#91ddff`, on both surfaces. The global key loop then handles J by itself; `GameHud._toggle_app()` gains one case.
- `controls` leaves the phone grid (`phone: false`). `PausePanel` builds its tile beside Resume with `AppShortcuts.entry(&"controls")`. Resume narrows from 414 to 348 px and the tile is 80 px. The Controls view hides the tile and shows Back at the same size. `?` and `/` work as before.
- `AppShortcuts.set_unread(tile, count)` shows a red 34 px circle (`#ea3155`, 3 px white border) at the tile's top left, 6 px outside its corner. It is clear of the J badge, which is bottom right on the HUD and top right on the phone. Zero hides it.
- **Banner:** part of `HudChrome`, so it hides under modals with the rest of the HUD.
  - It shows Kenta's avatar, "Kenta" and `StoryRules.banner_preview()` of the newest chat, cut to one line.
  - It is 496×80 px at the top centre, 28 px down. When a wide wallet would reach it, it moves left to stay 16 px clear of the wallet and the clock card.
  - It slides down, stays 5 seconds and slides back up. It ignores the mouse, plays no sound and is not a modal, so the clock and farming go on.
  - `GameHud.render()` shows it when the number of arrived chats grew since the last snapshot and no morning summary is waiting. A Continue has no earlier snapshot, so it shows only the badge. So does a chat that arrived as Kenji lay down.
  - It is dismissed as soon as nothing is unread. Otherwise, closing Messages within the 5 seconds would show it again for a chat the player just read.

### Copy

All rows go into `assets/i18n/strings.csv` with the English text as the key. The zh_TW column is the Notion script; English and Japanese are written for this ticket.

**S1, Monday 1 March, 18:00**

| | en | zh_TW | ja |
| --- | --- | --- | --- |
| Kenta | Hey. I saw you quit the work chat yesterday, just like that. I nearly hit the button myself. | 喂喂，昨天看到你直接把公司群組退掉，我手差點也跟著按下去。 | おいおい、昨日いきなり会社のグループ抜けただろ。俺までつられて押しそうになったぞ。 |
| Kenta | At standup this morning, the PM tried to @ you about the old system's config file. Your name didn't even come up. | 今天早上九點 Standup，PM 想 @ 你問舊系統設定檔，結果名字根本跳不出來。 | 今朝9時のスタンドアップで、PMが旧システムの設定ファイルのことでお前に@しようとしたら、名前すら出てこなかった。 |
| Kenta | He froze and stared at the screen for ten seconds. I nearly hurt myself trying not to laugh. | 他整個人盯著螢幕僵了十秒，我在旁邊憋笑憋到內傷。 | 画面を見たまま10秒固まってた。隣で笑いをこらえるの、死ぬかと思った。 |
| Kenji | (Auto-reply) Offboarding is complete. Revoking access is standard procedure. | （自動回覆）離職流程走完了，權限撤銷本來就是標準 SOP。 | （自動返信）退職手続きは完了しています。権限の取り消しは標準手順です。 |
| Kenji | Besides, I put it all in the wiki last month. He just never read it. | 而且文件我上個月就寫進 Wiki 了，是他自己不看。 | それに、資料は先月ちゃんとWikiに書いた。読んでないほうが悪い。 |
| Kenta | Haha, classic Kenji. Merciless. So, are you settled in? How was your first day of farming? | 哈哈，標準健司式無情。話說你已經安頓好了嗎？第一天種田感覺怎樣？ | ははっ、さすがケンジ、容赦ないな。で、もう落ち着いたか？ 農業1日目はどうだった？ |
| Kenta | Is there still signal up in the mountains? Don't tell me even 4G is down to one bar. | 山裡收訊還活著吧？不會連 4G 都飄到剩一格？ | 山の中でも電波は生きてるか？ 4Gまでアンテナ1本とか言うなよ。 |
| Kenji | Just got back inside after day one. Two bars, surprisingly. | 剛忙完第一天回到屋裡。收訊意外地還有兩格。 | ちょうど初日を終えて家に戻ったところ。電波は意外にも2本ある。 |
| Kenji | But after dark there isn't a single streetlight out there. It's so quiet I thought my ears had stopped working. | 不過天一黑窗外完全沒有路燈，安靜到我差點以為耳朵出問題。 | ただ、日が暮れると外に街灯がひとつもない。静かすぎて耳がおかしくなったかと思った。 |
| Kenta | Sounds like a countryside documentary... Hey, are you really not going to take any freelance work? | 聽起來超像鄉村紀錄片……欸，話說回來，你真的打算就這樣不接案了喔？ | まるで田舎のドキュメンタリーだな……。なあ、本当にもう案件は受けないのか？ |
| Kenta | I know the overtime nearly killed us these past few years, but that's a lot of land. Will you have enough to live on? | 雖然這幾年我們加班加到快爆肝，但買這麼大一塊地，之後生活費夠撐嗎？ | ここ数年、残業で倒れそうだったのはわかるけどさ、あんな広い土地を買って、この先の生活費は足りるのか？ |
| Kenji | My savings and investments from those years are all locked away for later. Hard rule: I don't touch them. | 這幾年存的積蓄跟投資全鎖起來當老本了，設了死規矩絕不動。 | ここ数年の貯金と投資は、全部老後の元手として封印した。絶対に手をつけないと決めてる。 |
| Kenji | Living out here is cheap. If I'm careful, I can last a long time. | 鄉下開銷低，省點花撐很久沒問題。 | 田舎は生活費が安い。節約すれば長く持つ。 |
| Kenji | As for this farm, call it my retirement side project. | 至於這座農場——就當作我的退休 Side Project。 | この農場は、まあ、引退後のサイドプロジェクトだな。 |
| Kenji | I only set aside ¥15,000 to start it up. The goal is a positive cash flow, just from selling vegetables. | 我只先撥了 ¥15,000 當啟動資金，目標是靠賣菜讓它自己跑出正現金流。 | 立ち上げ資金は¥15,000だけ。野菜の売上だけでキャッシュフローを黒字にするのが目標だ。 |
| Kenta | ...Normal people escape the tech industry by zoning out at the beach. | ……正常人逃離科技業都是去海邊放空。 | ……普通、IT業界から逃げたやつは海辺でぼーっとするもんだろ。 |
| Kenta | Only you would give farming a KPI and a budget cap. | 只有你連種田都要設 KPI 跟預算上限。 | 農業にまでKPIと予算上限をつけるの、お前くらいだよ。 |
| Kenji | Waking up every day with nothing to do would make me anxious too. | 不然每天醒來沒事幹也很容易焦慮啊。 | 毎朝やることがないのも、それはそれで不安になるんだよ。 |
| Kenji | And the last owner left a note. It said this soil has only been lonely too long. So I'll start by tidying it up. | 而且前屋主留了張字條，說這片土只是寂寞太久了。先試著整理看看吧。 | それに、前の持ち主が書き置きを残しててさ。この土は長いこと寂しかっただけだって。まずは手を入れてみるよ。 |
| Kenta | All right. As long as you're happy. | 行吧，反正你開心就好。 | まあ、お前が楽しいならいいよ。 |
| Kenta | When the farm engineer actually grows something, send me a photo. Give this office drone something to drool over. | 等田園工程師真的種出什麼成果，記得傳照片讓我這個社畜流個口水。 | 田園エンジニアが本当に何か収穫したら、写真送れよ。この社畜によだれを垂らさせてくれ。 |
| Kenta | Get some rest. No nine o'clock standup hunting you down anymore. Must be nice. | 早點休息吧，不用再被九點的 Standup 追殺，真好啊。 | 早く休めよ。もう9時のスタンドアップに追われないんだもんな。いいなあ。 |

**S2, at the field, right after the first Turnip harvest** (N is narration, K is Kenji's thought)

| | en | zh_TW | ja |
| --- | --- | --- | --- |
| N | Kenji grips the green stems in both hands and pulls gently. With a crisp, muffled pop, a round white turnip comes up, damp black soil and all. | 健司雙手抓緊翠綠的葉柄稍微使力，一聲清脆的悶響，圓滾滾的白色蕪菁帶著濕潤的黑土被拔了出來。 | ケンジは青々とした茎を両手で握り、軽く力を込めた。小気味よい音がして、まるまるとした白いカブが湿った黒土ごと抜けた。 |
| K | ...Oh? That's got some weight to it. | ……哦？還挺有份量的。 | ……お？ けっこう重いな。 |
| N | He brushes the mud off the roots, turns it once in the morning sun, and can't help raising an eyebrow. | 他拍掉根鬚上的泥塊，對著早晨的陽光轉了一圈，忍不住挑了挑眉。 | 根についた泥を払い、朝の光にかざしてくるりと回すと、思わず眉が上がった。 |
| K | Isn't this a little too pretty? | 長得也太漂亮了吧？ | いや、きれいすぎないか？ |
| K | The skin is so white it shines. It's as plump as the top-grade ones in the front row at the supermarket. | 表皮白得發亮，形狀飽滿得跟超市最前面那一排特級品一樣。 | 皮は光るほど白いし、形もスーパーの最前列に並ぶ特級品みたいにふっくらしてる。 |
| K | I haven't even bought fertilizer. I just watered it like the instructions said, and there isn't a single bug hole. | 我連肥料都還沒買，就只是照著說明澆水而已，竟然連一個蟲咬的小洞都沒有。 | 肥料もまだ買ってない。説明どおりに水をやっただけなのに、虫食いの穴ひとつない。 |
| K | And... it went from sprout to this a lot faster than I remember. | 而且……出芽到長成也比我印象中快了好多。 | それに……芽が出てから育つまで、記憶よりずっと早かった。 |
| K | Oh well. When it comes to farming, I'm a complete amateur. | 好吧，農業這領域我本來就是徹頭徹尾的外行。 | まあいいか。農業に関しては、もともと正真正銘の素人だ。 |
| K | I've only ever seen turnips in the produce aisle or in pickles. How would I know how fast they really grow? | 以前只在超市生鮮區或漬物裡看過蕪菁，哪知道人家實際長起來有多快。 | カブなんてスーパーの野菜売り場か漬物でしか見たことがない。実際どれだけ早く育つかなんて、知るわけがない。 |
| K | It's probably like moving an old project onto a top-spec server... | 大概就跟把老舊專案搬上頂規伺服器一樣吧—— | たぶん、古いプロジェクトを最高スペックのサーバーに載せ替えたようなものだ—— |
| K | Black soil built up over ten years of lying fallow. With the right hardware, of course the output changes. | 荒廢十年累積下來的黑土，硬體規格對了，產出效率自然就不一樣。 | 10年放置されて積もった黒土。ハードの条件が揃えば、生産効率だって変わる。 |
| K | Moriyama-san's note was right after all. Tonight I'll cut it in half and try it in miso soup. | 森山先生那張字條果然沒騙人。晚上乾脆切一半煮味噌湯試試味道吧。 | 森山さんの書き置きは本当だったな。今夜は半分に切って、味噌汁で味見してみるか。 |

**S2, that evening, 21:00**

| | en | zh_TW | ja |
| --- | --- | --- | --- |
| Kenji | *photo of three Turnips* | | |
| Kenji | First deliverables are live. The performance of this country soil is wilder than I expected. | 第一批交付成果上線。鄉下黑土的效能比想像中誇張。 | 最初の成果物、リリース完了。田舎の黒土のパフォーマンス、想像以上だ。 |
| Kenta | Whoa, those look way too good. You didn't just buy seedlings in town and stick them in, did you? | 哇靠，這賣相也太好了吧？你該不會是直接去鎮上買現成菜苗來插的吧？ | うわ、見た目よすぎだろ。まさか町で苗を買ってきて挿しただけじゃないよな？ |
| Kenji | Raised them from seed myself. I just made miso soup with half of one. It's ridiculously sweet. | 自己從種子開始顧的。剛剛切了一半煮味噌湯，甜得要命。 | 種から自分で育てた。さっき半分を味噌汁にしたけど、めちゃくちゃ甘い。 |
| Kenta | Damn it. Nine at night, still at the office, and I have to look at this. It's torture... | 可惡，晚上九點還在公司加班，看到這種照片根本是精神折磨…… | くそ、夜9時にまだ会社で残業してるのに、こんな写真を見せられるとか拷問だろ……。 |
| Kenta | The test environment finally went green, and now production's blown up. Off to fight the fire. | 測試環境好不容易剛綠燈，Production 又炸了，先去救火。 | やっとテスト環境がグリーンになったのに、今度は本番が落ちた。火消しに行ってくる。 |
| Kenta | Next long holiday, I'm taking the train over for a free meal, big farmer. | 改天放長假再搭車去蹭飯啊，大農夫。 | 今度の連休、電車でメシをたかりに行くからな、大農家さん。 |

**Interface**

| en | zh_TW | ja |
| --- | --- | --- |
| Messages | 訊息 | メッセージ |
| Kenta | 健太 | 健太 |
| Takahashi Kenta | 高橋健太 | 高橋健太 |
| Former colleague | 前同事 | 元同僚 |
| %d new | %d 則新訊息 | 新着%d件 |
| NEW | 新 | 新着 |
| No messages yet. | 還沒有訊息。 | まだメッセージはありません。 |
| scroll | 捲動 | スクロール |
| Thinking | 心想 | 心の中 |
| (%s) | （%s） | （%s） |
| CHAPTER %d · %s | 第%d章・%s | 第%d章・%s |
| skip | 跳過 | スキップ |
| Next | 下一句 | 次へ |
| Farmhouse | 農舍 | 母屋 |

**Changes from the script**

- **Kenji's name:** the script writes "Kenji" and, once, 健二. The shipped game calls him 健司, so the zh_TW rows use 健司.
- **Starting money:** 幾萬日圓 becomes ¥15,000, the amount the player really starts with. The script's own note allows this. A test compares it with `GameRules.STARTING_MONEY`.
- **S1's opening and closing narration** is left out, because a chat has nowhere to show it.
- **One stage direction** in S2 (輕笑一聲，自嘲地搖搖頭) is left out for the same reason.

## Points for the owner

None of these blocks the work. The PR repeats them.

1. **Turnip or any spring crop.** S2 fires on Turnip, as agreed in the ticket. Notion's event table still says any spring crop and should be updated.
2. **"Morning sun" in S2.** The script says morning, but a Turnip can be harvested in the evening or in the rain. The line is kept as written.
3. **健二 or 健司.** If 健二 is the intended name, the prologue needs changing too, in its own ticket.

## Trade-offs

- **One pending scene, not a queue.** Only one scene beat exists here, and a beat that has to wait keeps its trigger.
- **A read count, not a flag per chat.** Chats arrive in order and opening the app reads them all, so one number is enough. If a later beat could be dated before a chat that was already read, this would need to change; none of the chapter 1 beats can.
- **`LinePlayer` has two looks behind one enum,** not a style object. There are exactly two users.
- **`GameHud` works out arrivals by comparing snapshots,** so the session needs no "just arrived" field.
- **Kenji's chat bubble is a solid #14bc89,** not the mockup's gradient. A gradient surface clips its children, and Godot does not nest that inside the chat's scroll.
- **The chat list has no fade at its top.** The mockup masks the top 56 px; here the scroll cuts the list at its edge.
- **The story scene's place tag and active dot are flat fills** where the mockup has gradients. The tag matches the prologue's, and the active dot is 34 px wide, not 28.
- **`kenta-avatar.png` imports with mipmaps,** because the 256 px portrait is drawn at 40 to 54 px.
