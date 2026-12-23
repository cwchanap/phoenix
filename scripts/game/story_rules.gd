class_name StoryRules
extends RefCounted
## The story beat table (HPA-957): chapter 1 opens when Kenta's first chat
## arrives in the evening (s1_chat), and the first Turnip harvest plays a
## short scene at the field (s2_harvest) with Kenta's reaction chat that
## same evening (s2_chat). The session records due beats into `story`
## (beat id -> day); the phone, HUD and scene read the helpers. Every text
## is English source copy, translated in assets/i18n/strings.csv.
## Stateless, like CraftRules.

enum Kind { SCENE, CHAT }
enum Sender { KENJI, KENTA }
enum Trigger { EVENING, CROP_HARVESTED }

## Rows with `cooldown` wait this many days after the last beat that played.
const COOLDOWN_DAYS := 10

## Each row: `id`, `kind`, `chapter`, `trigger` with its condition (`minutes`
## is the clock time, s1 at 18:00 and s2's chat at 21:00; `crop` the
## harvested kind) and its content (`lines` for a scene, `messages` for a
## chat, each message `{from, text}` or `{from, photo}`). The optional
## prerequisites `after`, `from_day`, `seasons`, `cooldown` and `lapsed_by`
## narrow a row further; tests cover the ones no chapter-1 row uses with
## rows written in the test.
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
        "lines": [
            {"kind": ContentRules.LineKind.NARRATION, "text": "Kenji grips the green stems in both hands and pulls gently. With a crisp, muffled pop, a round white turnip comes up, damp black soil and all."},
            {"kind": ContentRules.LineKind.INNER_VOICE, "text": "...Oh? That's got some weight to it."},
            {"kind": ContentRules.LineKind.NARRATION, "text": "He brushes the mud off the roots, turns it once in the morning sun, and can't help raising an eyebrow."},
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


## Whether `row` fires now: it has not played, the trigger matches (`value`
## is the clock minutes or the harvested crop kind), and every prerequisite
## holds against `played` (beat id -> day) on running day `day`.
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
    for id in row.get("after", []):
        if not played.has(id):
            return false
    if row.has("from_day") and day < int(row["from_day"]):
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
