class_name StoryRules
extends RefCounted
## The story beat table (HPA-957): chapter 1 opens when Kenta's first chat
## arrives in the evening (s1_chat), and the first Turnip harvest plays a
## short scene at the field (s2_harvest) with Kenta's reaction chat that
## same evening (s2_chat). HPA-958 goes on: the cracked stone by the field
## (s3_stone), Gen-san, Hana and Sato-san each saying something slightly off
## when talked to (s3_gen_san, s35_cafe, s4_ledger), and the field on the
## morning of 1 June or later (s5_withered), after which the spring beats
## lapse. The session records due beats into `story` (beat id -> day); the
## phone, HUD, farm and scene read the helpers. Every text is English source
## copy, translated in assets/i18n/strings.csv. Stateless, like CraftRules.

enum Kind { SCENE, CHAT }
enum Sender { KENJI, KENTA }
enum Trigger { EVENING, CROP_HARVESTED, STONE, VILLAGER_TALK, ON_FARM }
## What a conditional scene line is about: the field the last season change
## cleared crops from, or one that had nothing on it to lose.
enum FieldOpening { WITHERED, CLEAN }
## What plays under a scene (HPA-959): the map's own music, the mystery loop, or
## the morning wind with the music stopped.
enum SceneSound { MAP_MUSIC, MYSTERY, WIND }

## Rows with `cooldown` wait this many days after the last beat that played.
const COOLDOWN_DAYS := 10

## Each row: `id`, `kind`, `chapter`, `trigger` with its condition (`minutes`
## is the clock time, s1 at 18:00 and s2's chat at 21:00; `crop` the
## harvested kind; `villager` who is talked to; the stone and being on the
## farm have none) and its content (`lines` for a scene, `messages` for a
## chat, each message `{from, text}` or `{from, photo}`). The optional
## prerequisites `after`, `from_day`, `to_day` (the last running day the row
## may play), `seasons`, `cooldown` and `lapsed_by` narrow a row further. A
## scene line may name its `villager`, and scene_lines() drops one whose
## `field`, `after` or `lapsed_by` does not hold. The boundary stone comes out
## of its bush as a line with `uncovers_stone` shows. `sound` is what plays while
## the scene is up (the map's music when it has none), `shows_field` frames the
## field behind it and `ends_chapter` closes its chapter on the last line.
const BEATS: Array[Dictionary] = [
    {
        "id": &"s1_chat",
        "kind": Kind.CHAT,
        "chapter": 1,
        "trigger": Trigger.EVENING,
        "minutes": 1080,
        "after": [],
        "messages": [
            {"from": Sender.KENTA, "text": "Hey. I saw you quit the work chat yesterday, just like that. I nearly hit the button myself."},
            {"from": Sender.KENTA, "text": "At standup this morning, the PM tried to @ you about the old system's config file. Your name didn't even come up."},
            {"from": Sender.KENTA, "text": "He froze and stared at the screen for ten seconds. I nearly hurt myself trying not to laugh."},
            {"from": Sender.KENJI, "text": "(Auto-reply) Offboarding is complete. Revoking access is standard procedure."},
            {"from": Sender.KENJI, "text": "Besides, I put it all in the wiki last month. He just never read it."},
            {"from": Sender.KENTA, "text": "Haha, classic Kenji. Merciless. So, are you settled in? How was your first day of farming?"},
            {"from": Sender.KENTA, "text": "Is there still signal up in the mountains? Don't tell me even 4G is down to one bar."},
            {"from": Sender.KENJI, "text": "Just got back inside after day one. Two bars, surprisingly."},
            {"from": Sender.KENJI, "text": "But after dark there isn't a single streetlight out there. It's so quiet I thought my ears had stopped working."},
            {"from": Sender.KENTA, "text": "Sounds like a countryside documentary... Hey, are you really not going to take any freelance work?"},
            {"from": Sender.KENTA, "text": "I know the overtime nearly killed us these past few years, but that's a lot of land. Will you have enough to live on?"},
            {"from": Sender.KENJI, "text": "My savings and investments from those years are all locked away for later. Hard rule: I don't touch them."},
            {"from": Sender.KENJI, "text": "Living out here is cheap. If I'm careful, I can last a long time."},
            {"from": Sender.KENJI, "text": "As for this farm, call it my retirement side project."},
            {"from": Sender.KENJI, "text": "I only set aside ¥15,000 to start it up. The goal is a positive cash flow, just from selling vegetables."},
            {"from": Sender.KENTA, "text": "...Normal people escape the tech industry by zoning out at the beach."},
            {"from": Sender.KENTA, "text": "Only you would give farming a KPI and a budget cap."},
            {"from": Sender.KENJI, "text": "Waking up every day with nothing to do would make me anxious too."},
            {"from": Sender.KENJI, "text": "And the last owner left a note. It said this soil has only been lonely too long. So I'll start by tidying it up."},
            {"from": Sender.KENTA, "text": "All right. As long as you're happy."},
            {"from": Sender.KENTA, "text": "When the farm engineer actually grows something, send me a photo. Give this office drone something to drool over."},
            {"from": Sender.KENTA, "text": "Get some rest. No nine o'clock standup hunting you down anymore. Must be nice."},
        ],
    },
    {
        "id": &"s2_harvest",
        "kind": Kind.SCENE,
        "chapter": 1,
        "trigger": Trigger.CROP_HARVESTED,
        "crop": GameRules.CropKind.TURNIP,
        "after": [],
        "lapsed_by": &"s5_withered",
        "lines": [
            {"kind": ContentRules.LineKind.NARRATION, "text": "Kenji grips the green stems in both hands and pulls gently. With a crisp, muffled pop, a round white turnip comes up, damp black soil and all."},
            {"kind": ContentRules.LineKind.INNER_VOICE, "text": "...Oh? That's got some weight to it."},
            {"kind": ContentRules.LineKind.NARRATION, "text": "He brushes the mud off the roots, holds it up and turns it around once, and can't help raising an eyebrow."},
            {"kind": ContentRules.LineKind.INNER_VOICE, "text": "Isn't this a little too pretty?"},
            {"kind": ContentRules.LineKind.INNER_VOICE, "text": "The skin is so white it shines. It's as plump as the top-grade ones in the front row at the supermarket."},
            {"kind": ContentRules.LineKind.INNER_VOICE, "text": "I haven't even bought fertilizer. I just watered it like the instructions said, and there isn't a single bug hole."},
            {"kind": ContentRules.LineKind.INNER_VOICE, "text": "And... it went from sprout to this a lot faster than I remember."},
            {"kind": ContentRules.LineKind.INNER_VOICE, "text": "Oh well. When it comes to farming, I'm a complete amateur."},
            {"kind": ContentRules.LineKind.INNER_VOICE, "text": "I've only ever seen turnips in the produce aisle or in pickles. How would I know how fast they really grow?"},
            {"kind": ContentRules.LineKind.INNER_VOICE, "text": "It's probably like moving an old project onto a top-spec server..."},
            {"kind": ContentRules.LineKind.INNER_VOICE, "text": "Black soil built up over ten years of lying fallow. With the right hardware, of course the output changes."},
            {"kind": ContentRules.LineKind.INNER_VOICE, "text": "Moriyama-san's note was right after all. Tonight I'll cut it in half and try it in miso soup."},
        ],
    },
    {
        "id": &"s2_chat",
        "kind": Kind.CHAT,
        "chapter": 1,
        "trigger": Trigger.EVENING,
        "minutes": 1260,
        "after": [&"s2_harvest"],
        "lapsed_by": &"s5_withered",
        "messages": [
            {"from": Sender.KENJI, "photo": GameRules.CropKind.TURNIP},
            {"from": Sender.KENJI, "text": "First deliverables are live. The performance of this country soil is wilder than I expected."},
            {"from": Sender.KENTA, "text": "Whoa, those look way too good. You didn't just buy seedlings in town and stick them in, did you?"},
            {"from": Sender.KENJI, "text": "Raised them from seed myself. I just made miso soup with half of one. It's ridiculously sweet."},
            {"from": Sender.KENTA, "text": "Damn it. Nine at night, still at the office, and I have to look at this. It's torture..."},
            {"from": Sender.KENTA, "text": "The test environment finally went green, and now production's blown up. Off to fight the fire."},
            {"from": Sender.KENTA, "text": "Next long holiday, I'm taking the train over for a free meal, big farmer."},
        ],
    },
    {
        "id": &"s3_stone",
        "kind": Kind.SCENE,
        "chapter": 1,
        "trigger": Trigger.STONE,
        "after": [],
        "from_day": 32,
        "cooldown": true,
        "lines": [
            {"kind": ContentRules.LineKind.NARRATION, "text": "With strength to spare, Kenji walks to the overgrown edge past the field and pushes apart the knee-high brush and dead vines."},
            {"kind": ContentRules.LineKind.INNER_VOICE, "text": "This plot really is huge..."},
            {"kind": ContentRules.LineKind.INNER_VOICE, "text": "Even just clearing a path along the edge would keep me busy for a good while."},
            {"kind": ContentRules.LineKind.NARRATION, "text": "His toe hits something hard, with a dull knock."},
            {"kind": ContentRules.LineKind.INNER_VOICE, "text": "Hm? A rock? No... the edges are too square. That's not a natural stone."},
            {"kind": ContentRules.LineKind.NARRATION, "text": "He crouches and brushes away the moss. Half buried in the dirt is an old gray-white stone marker, about knee high, split on a slant right down the middle.", "uncovers_stone": true},
            {"kind": ContentRules.LineKind.INNER_VOICE, "text": "There seem to be letters carved on it. But it's so weathered, and the crack runs right through them. I can't read a thing."},
            {"kind": ContentRules.LineKind.INNER_VOICE, "text": "It looks like old script. Or maybe some kind of sutra?"},
            {"kind": ContentRules.LineKind.INNER_VOICE, "text": "...Strange. The weeds are this thick all around, but the ring of soil right against the stone is completely bare."},
            {"kind": ContentRules.LineKind.NARRATION, "text": "He reaches out, hesitates, and pulls his hand back."},
            {"kind": ContentRules.LineKind.INNER_VOICE, "text": "Better leave it. Out here it could be an old boundary stone, or part of a roadside shrine. I shouldn't go moving things around."},
            {"kind": ContentRules.LineKind.INNER_VOICE, "text": "Next time I drive into town, I'll ask Gen-san about it.", "lapsed_by": &"s5_withered"},
        ],
    },
    {
        "id": &"s3_gen_san",
        "kind": Kind.SCENE,
        "chapter": 1,
        "trigger": Trigger.VILLAGER_TALK,
        "villager": VillagerRules.VillagerId.FARMER,
        "after": [&"s3_stone"],
        "lapsed_by": &"s5_withered",
        "sound": SceneSound.MYSTERY,
        "lines": [
            {"kind": ContentRules.LineKind.DIALOGUE, "villager": VillagerRules.VillagerId.FARMER, "text": "Hey, Tokyo. Those blisters on your hands gone yet?"},
            {"kind": ContentRules.LineKind.DIALOGUE, "villager": VillagerRules.VillagerId.FARMER, "text": "You're walking better today. Not limping like you were a couple of weeks back."},
            {"kind": ContentRules.LineKind.DIALOGUE, "text": "Thanks to you showing me how to hold a hoe, Gen-san. It's a lot easier now."},
            {"kind": ContentRules.LineKind.DIALOGUE, "villager": VillagerRules.VillagerId.FARMER, "text": "Hmph. Spring's only just begun, so don't get cocky. Slack off on a field for one day, and it'll sulk at you for ten."},
            {"kind": ContentRules.LineKind.DIALOGUE, "text": "I'll remember that. Oh, Gen-san, there's something I wanted to ask you."},
            {"kind": ContentRules.LineKind.DIALOGUE, "text": "I was in the brush at the edge of the farm, and I found an old stone marker, half buried and cracked down the middle."},
            {"kind": ContentRules.LineKind.DIALOGUE, "text": "There seemed to be letters carved on it. Is it a boundary stone the Moriyamas left behind?"},
            {"kind": ContentRules.LineKind.NARRATION, "text": "The town's breeze seems to go still for a beat. The faint mockery that was in Gen-san's voice is gone, and his eyes are strangely calm."},
            {"kind": ContentRules.LineKind.DIALOGUE, "villager": VillagerRules.VillagerId.FARMER, "text": "..."},
            {"kind": ContentRules.LineKind.DIALOGUE, "villager": VillagerRules.VillagerId.FARMER, "text": "You didn't move it, did you?"},
            {"kind": ContentRules.LineKind.DIALOGUE, "text": "No. It was already split in two. I just pushed the grass aside and had a look."},
            {"kind": ContentRules.LineKind.NARRATION, "text": "Gen-san pauses for a second and looks away. When he speaks again his voice is level, just an old farmer tired of a city boy's chatter."},
            {"kind": ContentRules.LineKind.DIALOGUE, "villager": VillagerRules.VillagerId.FARMER, "text": "...Good. Leave the stone over there alone, and don't go poking around in the wild parts for no reason."},
            {"kind": ContentRules.LineKind.DIALOGUE, "text": "Is there some story behind it? It was leaning over in the grass, so I was thinking of standing it back up..."},
            {"kind": ContentRules.LineKind.DIALOGUE, "villager": VillagerRules.VillagerId.FARMER, "text": "It's an old boundary stone the old folks put up. Where it stands and where it falls, there are rules for that."},
            {"kind": ContentRules.LineKind.DIALOGUE, "villager": VillagerRules.VillagerId.FARMER, "text": "Mess with it and you'll spoil the feng shui. Nothing but trouble."},
            {"kind": ContentRules.LineKind.DIALOGUE, "villager": VillagerRules.VillagerId.FARMER, "text": "Look after that field marked out by your house and plant on time every day. That's enough. The rest is no business of city folk."},
            {"kind": ContentRules.LineKind.NARRATION, "text": "Gen-san tugs down the brim of his hat and turns to look down the street, leaving no room for another question."},
            {"kind": ContentRules.LineKind.INNER_VOICE, "text": "...Did it just get a little cold, in those two seconds of silence?"},
            {"kind": ContentRules.LineKind.INNER_VOICE, "text": "But country elders do take old boundary stones and feng shui seriously, I guess... I'll do as he says and leave it alone."},
        ],
    },
    {
        "id": &"s35_cafe",
        "kind": Kind.SCENE,
        "chapter": 1,
        "trigger": Trigger.VILLAGER_TALK,
        "villager": VillagerRules.VillagerId.RESIDENT,
        "after": [&"s2_harvest"],
        "seasons": [CalendarRules.Season.SPRING],
        "cooldown": true,
        "lapsed_by": &"s5_withered",
        "lines": [
            {"kind": ContentRules.LineKind.NARRATION, "text": "By the wooden bench outside the station, the air smells of freshly poured dark roast."},
            {"kind": ContentRules.LineKind.DIALOGUE, "villager": VillagerRules.VillagerId.RESIDENT, "text": "Good work today! Did you come straight from the field? This cup's on me. I just test-roasted some new beans."},
            {"kind": ContentRules.LineKind.DIALOGUE, "text": "Thanks. Honestly, having a coffee whenever I feel like it, without dreading a red dot on Slack, still feels like a dream."},
            {"kind": ContentRules.LineKind.DIALOGUE, "villager": VillagerRules.VillagerId.RESIDENT, "text": "I know exactly what you mean! My first month here, whenever the microwave went ding, my hand shot out to mute it."},
            {"kind": ContentRules.LineKind.DIALOGUE, "text": "Haha, I've got that too. My phone buzzed last night, and I nearly thought another server was down."},
            {"kind": ContentRules.LineKind.DIALOGUE, "villager": VillagerRules.VillagerId.RESIDENT, "text": "You're settling in a lot faster than I did, though. Are you getting used to that old house?"},
            {"kind": ContentRules.LineKind.DIALOGUE, "text": "It's much comfier than I expected. It's just so quiet at night out here. I can hear every breath of wind."},
            {"kind": ContentRules.LineKind.DIALOGUE, "villager": VillagerRules.VillagerId.RESIDENT, "text": "Old wooden houses are all like that."},
            {"kind": ContentRules.LineKind.NARRATION, "text": "Hana chats on easily, winding her apron string around a finger."},
            {"kind": ContentRules.LineKind.DIALOGUE, "villager": VillagerRules.VillagerId.RESIDENT, "text": "Oh, right. That floorboard by the wall, on the right of the entryway. Does it still creak when you step on it?"},
            {"kind": ContentRules.LineKind.DIALOGUE, "text": "...Huh? Yeah, it does. Just yesterday I was thinking of finding some wood to fix it."},
            {"kind": ContentRules.LineKind.DIALOGUE, "text": "Hana, have you been to the Moriyama house before?"},
            {"kind": ContentRules.LineKind.NARRATION, "text": "Hana's hand stops for less than half a second. Then her eyes curve into a smile, as if it were nothing."},
            {"kind": ContentRules.LineKind.DIALOGUE, "villager": VillagerRules.VillagerId.RESIDENT, "text": "No, no. It's been empty for so long, I'd never dare just walk in."},
            {"kind": ContentRules.LineKind.DIALOGUE, "villager": VillagerRules.VillagerId.RESIDENT, "text": "Gen-san used to go and air the place out, and he'd come back grumbling about it. He said that board made him jump every time."},
            {"kind": ContentRules.LineKind.DIALOGUE, "text": "I see. Gen-san does go on about that house a lot."},
            {"kind": ContentRules.LineKind.DIALOGUE, "villager": VillagerRules.VillagerId.RESIDENT, "text": "Right? It's a bit old, but the last owner always loved that house."},
            {"kind": ContentRules.LineKind.DIALOGUE, "villager": VillagerRules.VillagerId.RESIDENT, "text": "...Kenji-san, if anything about living there bothers you, or something ever feels off, come and talk to me anytime, okay?"},
            {"kind": ContentRules.LineKind.DIALOGUE, "text": "Thanks. It's a relief to have a fellow ex-Tokyoite around."},
        ],
    },
    {
        "id": &"s4_ledger",
        "kind": Kind.SCENE,
        "chapter": 1,
        "trigger": Trigger.VILLAGER_TALK,
        "villager": VillagerRules.VillagerId.SHOPKEEPER,
        "after": [&"s3_stone"],
        "from_day": 76,
        "to_day": 92,
        "cooldown": true,
        "lapsed_by": &"s5_withered",
        "sound": SceneSound.MYSTERY,
        "lines": [
            {"kind": ContentRules.LineKind.NARRATION, "text": "Sato-san carries the smell of hay and paper bags from his shop. He is penciling numbers into a thick ledger, its corners worn fuzzy."},
            {"kind": ContentRules.LineKind.DIALOGUE, "villager": VillagerRules.VillagerId.SHOPKEEPER, "text": "Oh, Kenji-san! Good to see you. The field seems to be going well."},
            {"kind": ContentRules.LineKind.DIALOGUE, "text": "It's going all right. Looking at the books, I should make a small, steady profit this month."},
            {"kind": ContentRules.LineKind.DIALOGUE, "villager": VillagerRules.VillagerId.SHOPKEEPER, "text": "Haha, it's always fun to hear you talk. At my age, I only trust a ledger written by hand. One stroke at a time, that's what feels solid."},
            {"kind": ContentRules.LineKind.DIALOGUE, "villager": VillagerRules.VillagerId.SHOPKEEPER, "text": "Oh, that's right. Before long we'll be turning the page to June. Tomato and corn seeds go on the shelf on the first, and I'll keep some back for you."},
            {"kind": ContentRules.LineKind.DIALOGUE, "text": "That's a huge help. I'll come by for them then."},
            {"kind": ContentRules.LineKind.DIALOGUE, "villager": VillagerRules.VillagerId.SHOPKEEPER, "text": "Say, when do you plan to finish picking this season's vegetables?"},
            {"kind": ContentRules.LineKind.DIALOGUE, "text": "I set up the schedule on my phone just last night."},
            {"kind": ContentRules.LineKind.DIALOGUE, "text": "At this rate I can harvest everything before the season turns at the end of the month. Not one square wasted, and a clean start to summer."},
            {"kind": ContentRules.LineKind.NARRATION, "text": "Sato-san's friendly smile suddenly stiffens. He glances down at the open ledger, his finger rests on one date for half a second, and then he quickly shuts it."},
            {"kind": ContentRules.LineKind.DIALOGUE, "villager": VillagerRules.VillagerId.SHOPKEEPER, "text": "...Haha, spoken like a computer man. Worked out to the very day."},
            {"kind": ContentRules.LineKind.NARRATION, "text": "He lowers his voice, a little embarrassed."},
            {"kind": ContentRules.LineKind.DIALOGUE, "villager": VillagerRules.VillagerId.SHOPKEEPER, "text": "Um... Kenji-san, I know it's a bit nosy, coming from the man who sells you the seeds..."},
            {"kind": ContentRules.LineKind.DIALOGUE, "villager": VillagerRules.VillagerId.SHOPKEEPER, "text": "But this close to the change of season, it's better not to pick the field too clean."},
            {"kind": ContentRules.LineKind.DIALOGUE, "text": "Hm? What do you mean?"},
            {"kind": ContentRules.LineKind.DIALOGUE, "villager": VillagerRules.VillagerId.SHOPKEEPER, "text": "Leave a few spring crops in the ground. The cheapest greens will do. Don't pull them all up. Let them stay until the first of June."},
            {"kind": ContentRules.LineKind.DIALOGUE, "text": "But don't out-of-season crops die the day the season changes? Wouldn't leaving them on purpose just be a waste?"},
            {"kind": ContentRules.LineKind.NARRATION, "text": "Sato-san's eyes dart away. A moment later, he puts on a gentle smile."},
            {"kind": ContentRules.LineKind.DIALOGUE, "villager": VillagerRules.VillagerId.SHOPKEEPER, "text": "Well, you see... it's an old country custom."},
            {"kind": ContentRules.LineKind.DIALOGUE, "villager": VillagerRules.VillagerId.SHOPKEEPER, "text": "They say a few plants left in the soil when the season turns are a thank-you gift to the god of the field."},
            {"kind": ContentRules.LineKind.DIALOGUE, "villager": VillagerRules.VillagerId.SHOPKEEPER, "text": "With a gift in return, the land runs smoothly next season and doesn't get in a mood. Old Moriyama always kept to that rule, too."},
            {"kind": ContentRules.LineKind.DIALOGUE, "text": "Moriyama-san did...?"},
            {"kind": ContentRules.LineKind.DIALOGUE, "villager": VillagerRules.VillagerId.SHOPKEEPER, "text": "Ahaha, listen to me! Nothing but musty old superstition!"},
            {"kind": ContentRules.LineKind.DIALOGUE, "villager": VillagerRules.VillagerId.SHOPKEEPER, "text": "You young folks don't have to believe any of it! Come on, let's talk about your summer seeds instead!"},
        ],
    },
    {
        "id": &"s5_withered",
        "kind": Kind.SCENE,
        "chapter": 1,
        "trigger": Trigger.ON_FARM,
        "after": [],
        "from_day": 93,
        "sound": SceneSound.WIND,
        "shows_field": true,
        "ends_chapter": true,
        "lines": [
            {"kind": ContentRules.LineKind.INNER_VOICE, "text": "...Whoa.", "field": FieldOpening.WITHERED},
            {"kind": ContentRules.LineKind.NARRATION, "text": "Yesterday evening the field was still green. Now it looks as if someone had poured a layer of ash over it. The last of the spring crops still stand along the ridges in neat rows, gray from root to leaf.", "field": FieldOpening.WITHERED},
            {"kind": ContentRules.LineKind.INNER_VOICE, "text": "They really did all wither... And isn't this a really strange way to wither?", "field": FieldOpening.WITHERED},
            {"kind": ContentRules.LineKind.NARRATION, "text": "He crouches and touches a leaf. It isn't soft and damp, like a plant that yellows and rots. It snaps, and crumbles into fine powder.", "field": FieldOpening.WITHERED},
            {"kind": ContentRules.LineKind.INNER_VOICE, "text": "It didn't just turn yellow. All the water in the whole plant was drained in a single night. It's gray-white straw now...", "field": FieldOpening.WITHERED},
            {"kind": ContentRules.LineKind.INNER_VOICE, "text": "...Huh?", "field": FieldOpening.CLEAN},
            {"kind": ContentRules.LineKind.NARRATION, "text": "The field lies empty in the early light. At a glance, nothing looks wrong. But underfoot the tilled soil feels too cold for early summer.", "field": FieldOpening.CLEAN},
            {"kind": ContentRules.LineKind.INNER_VOICE, "text": "The few young leaves that fell by the field after yesterday's harvest, and the stems I didn't pull clean...", "field": FieldOpening.CLEAN},
            {"kind": ContentRules.LineKind.INNER_VOICE, "text": "How did they all turn to gray-white powder overnight?", "field": FieldOpening.CLEAN},
            {"kind": ContentRules.LineKind.NARRATION, "text": "He crouches and touches the soil. It is unnaturally dry, and cold. He dimly recalls lying half asleep last night, while a low, heavy wind seemed to blow past outside.", "field": FieldOpening.CLEAN},
            {"kind": ContentRules.LineKind.INNER_VOICE, "text": "Wait. Was there a freak cold snap last night? Or a sudden frost?"},
            {"kind": ContentRules.LineKind.INNER_VOICE, "text": "No, that's not right... It was boiling last night. I even left the window open a crack before bed."},
            {"kind": ContentRules.LineKind.NARRATION, "text": "Frowning, Kenji takes out his phone, opens the Calendar, and turns back to 31 May to check the weather and his farm log."},
            {"kind": ContentRules.LineKind.INNER_VOICE, "text": "...31 May, sunny. No unusual cold overnight. No storm, and no lack of water."},
            {"kind": ContentRules.LineKind.INNER_VOICE, "text": "...Hold on. The weeds and bushes right outside the ridge still have dew on them this morning. They're so green they shine."},
            {"kind": ContentRules.LineKind.INNER_VOICE, "text": "If it really was the weather, how could it follow the edge of the soil I turned so exactly?"},
            {"kind": ContentRules.LineKind.INNER_VOICE, "text": "Even the weeds a metre away are untouched..."},
            {"kind": ContentRules.LineKind.INNER_VOICE, "text": "But here, in the soil I turned, every last bit of life was drained in a single night."},
            {"kind": ContentRules.LineKind.NARRATION, "text": "Sato-san flashes through his mind, hurrying to shut the ledger. “A few plants left in the soil when the season turns are a thank-you gift to the god of the field.”", "after": &"s4_ledger"},
            {"kind": ContentRules.LineKind.NARRATION, "text": "He stands still for a few seconds, takes a deep breath, and forces himself back to reason."},
            {"kind": ContentRules.LineKind.INNER_VOICE, "text": "...Calm down, Kenji. Don't scare yourself."},
            {"kind": ContentRules.LineKind.INNER_VOICE, "text": "Jumping to conclusions from too small a sample is the worst thing an engineer can do."},
            {"kind": ContentRules.LineKind.INNER_VOICE, "text": "Maybe it's the microclimate in this valley. Or maybe these old varieties just don't behave the way I expect."},
            {"kind": ContentRules.LineKind.INNER_VOICE, "text": "I'll log the anomaly in my notes first. “6/1, before dawn: abnormal withering, no weather cause.”"},
            {"kind": ContentRules.LineKind.INNER_VOICE, "text": "Summer's only just started. I'll plant as usual and keep watching. If it was just a coincidence of the season changing... things should be normal from here on."},
            {"kind": ContentRules.LineKind.INNER_VOICE, "text": "...Probably."},
        ],
    },
]


static func ids() -> Array[StringName]:
    var result: Array[StringName] = []
    for row in BEATS:
        result.append(row["id"])
    return result


static func _index(id: StringName) -> int:
    for index in BEATS.size():
        if BEATS[index]["id"] == id:
            return index
    return -1


static func beat(id: StringName) -> Dictionary:
    var index := _index(id)
    assert(index >= 0, "unknown story beat: %s" % id)
    return BEATS[index]


## What plays under the waiting scene `id`; &"" is no scene, so the map's music.
static func scene_sound(id: StringName) -> SceneSound:
    if id == &"":
        return SceneSound.MAP_MUSIC
    return beat(id).get("sound", SceneSound.MAP_MUSIC)


## Whether `row` fires now: it has not played, the trigger matches (`value`
## is the clock minutes, the harvested crop kind or the villager talked to,
## and unused otherwise), and every prerequisite holds against `played`
## (beat id -> day) on running day `day`.
static func is_due(row: Dictionary, trigger: Trigger, value: int, played: Dictionary, day: int) -> bool:
    if played.has(row["id"]) or int(row["trigger"]) != trigger:
        return false
    match int(row["trigger"]):
        Trigger.EVENING:
            if value < int(row["minutes"]):
                return false
        Trigger.CROP_HARVESTED:
            if value != int(row["crop"]):
                return false
        Trigger.VILLAGER_TALK:
            if value != int(row["villager"]):
                return false
    for id in row.get("after", []):
        if not played.has(id):
            return false
    if row.has("from_day") and day < int(row["from_day"]):
        return false
    if row.has("to_day") and day > int(row["to_day"]):
        return false
    if row.has("seasons") and not (row["seasons"] as Array).has(CalendarRules.season_of_day(day)):
        return false
    if row.get("cooldown", false) and not played.is_empty():
        var latest := 0
        for played_day in played.values():
            latest = maxi(latest, int(played_day))
        if day - latest < COOLDOWN_DAYS:
            return false
    if row.has("lapsed_by") and played.has(row["lapsed_by"]):
        return false
    return true


## The first row in table order waiting for `trigger`, or &"" when none is.
## Changes nothing, so views may ask too.
static func due_beat(trigger: Trigger, value: int, played: Dictionary, day: int) -> StringName:
    for row in BEATS:
        if is_due(row, trigger, value, played, day):
            return row["id"]
    return &""


## The lines of scene `row` that apply to `snapshot`: a `field` line only for
## that opening (withered when the last season change cleared any crop), an
## `after` line only once that beat has played, a `lapsed_by` line never once
## that one has.
static func scene_lines(row: Dictionary, snapshot: Dictionary) -> Array:
    var opening := (
        FieldOpening.WITHERED
        if int(snapshot.get("last_season_withered", 0)) > 0
        else FieldOpening.CLEAN
    )
    var story: Dictionary = snapshot.get("story", {})
    var applies := func(line: Dictionary) -> bool:
        return (
            int(line.get("field", opening)) == opening
            and (not line.has("after") or story.has(line["after"]))
            and not story.has(line.get("lapsed_by", &""))
        )
    return (row["lines"] as Array).filter(applies)


## The arrived chats with their day, sorted by day, then hour, then table
## order. Each entry is the chat row plus `day`.
static func chats(played: Dictionary) -> Array[Dictionary]:
    var arrived: Array[Dictionary] = []
    for order in BEATS.size():
        var entry := BEATS[order]
        if entry["kind"] != Kind.CHAT or not played.has(entry["id"]):
            continue
        var chat: Dictionary = {}
        chat.merge(entry)
        chat["day"] = int(played[entry["id"]])
        chat["order"] = order
        arrived.append(chat)
    arrived.sort_custom(_chat_is_earlier)
    for chat in arrived:
        chat.erase("order")
    return arrived


static func _chat_is_earlier(a: Dictionary, b: Dictionary) -> bool:
    if int(a["day"]) != int(b["day"]):
        return int(a["day"]) < int(b["day"])
    if int(a["minutes"]) != int(b["minutes"]):
        return int(a["minutes"]) < int(b["minutes"])
    return int(a["order"]) < int(b["order"])


## Arrived chats minus the read marker. Both badges and the banner use it, so
## they cannot disagree.
static func unread_count(snapshot: Dictionary) -> int:
    var story: Dictionary = snapshot.get("story", {})
    var arrived := 0
    for entry in BEATS:
        if entry["kind"] == Kind.CHAT and story.has(entry["id"]):
            arrived += 1
    return maxi(0, arrived - int(snapshot.get("messages_read", 0)))


## Kenta's first text message in the chat: s2_chat opens with Kenji's photo
## and his own line, so the first message is not safe to show.
static func banner_preview(beat_id: StringName) -> String:
    for message in beat(beat_id)["messages"]:
        if message["from"] == Sender.KENTA and message.has("text"):
            return String(message["text"])
    return ""
