class_name TownContract
extends RefCounted
## The town (HPA-1364, layout draft 2): the single source for its 64x52 size,
## ordered terrain, props, key cells and ground decals. The authored TownMap
## builds its props, decals and collisions from here at _ready() and the
## ground stamper reads `material_at()`, so moving a street or a prop is a
## one-row change. Parallel constants elsewhere are banned.

const MAP_SIZE := Vector2i(64, 52)
## Every art path in the tables is relative to this folder, without ".png".
const ART_DIR := "res://assets/sprites/world-v2/"

## The railway bed along the north edge: gravel ballast terrain under the
## track decals.
const RAIL_BED := Rect2i(0, 2, MAP_SIZE.x, 2)
## The river along the south edge; the far bank beyond it is out of reach.
const RIVER := Rect2i(0, 46, MAP_SIZE.x, 3)

## Ordered, last-writer-wins terrain, read by `material_at()`. Every road is
## wrapped in a continuous paving sidewalk, so a road only ever touches
## paving; grass, dirt, paddy and water sit inside blocks behind a grass
## margin. Cells past the map edge clamp to the edge, so the county road, the
## railway, the promenade and the river run on off the map.
const TERRAIN_RECTS := [
    # Grass base, then the railway bed along the north edge (gravel ballast; the track is a decal).
    {"material": "grass", "rect": Rect2i(0, 0, MAP_SIZE.x, MAP_SIZE.y)},
    {"material": "rail", "rect": RAIL_BED},
    # The station plaza, the shrine approach and the market square.
    {"material": "paving", "rect": Rect2i(21, 5, 24, 6)},
    {"material": "paving", "rect": Rect2i(54, 7, 2, 4)},
    {"material": "paving", "rect": Rect2i(22, 16, 9, 8)},
    # The children's park: its centre square and two entrances.
    {"material": "paving", "rect": Rect2i(11, 30, 6, 4)},
    {"material": "paving", "rect": Rect2i(13, 28, 2, 2)},
    {"material": "paving", "rect": Rect2i(9, 31, 2, 2)},
    # The schoolyard.
    {"material": "dirt", "rect": Rect2i(36, 32, 7, 4)},
    # The riverside promenade and the four spurs that reach it from the street ends.
    {"material": "paving", "rect": Rect2i(0, 42, MAP_SIZE.x, 2)},
    {"material": "paving", "rect": Rect2i(6, 41, 2, 1)},
    {"material": "paving", "rect": Rect2i(19, 41, 2, 1)},
    {"material": "paving", "rect": Rect2i(32, 41, 2, 1)},
    {"material": "paving", "rect": Rect2i(45, 41, 2, 1)},
    # The five east rice paddies, then the river.
    {"material": "paddy", "rect": Rect2i(49, 17, 6, 5)},
    {"material": "paddy", "rect": Rect2i(57, 17, 7, 5)},
    {"material": "paddy", "rect": Rect2i(49, 24, 6, 6)},
    {"material": "paddy", "rect": Rect2i(57, 24, 7, 6)},
    {"material": "paddy", "rect": Rect2i(49, 32, 6, 5)},
    {"material": "water", "rect": RIVER},
    # Sidewalks first (county road, middle street, river street, then west, shop, main
    # and east streets), so each road is wrapped in paving...
    {"material": "paving", "rect": Rect2i(0, 11, MAP_SIZE.x, 5)},
    {"material": "paving", "rect": Rect2i(5, 24, 43, 4)},
    {"material": "paving", "rect": Rect2i(5, 37, 43, 4)},
    {"material": "paving", "rect": Rect2i(5, 11, 4, 30)},
    {"material": "paving", "rect": Rect2i(18, 11, 4, 30)},
    {"material": "paving", "rect": Rect2i(31, 11, 4, 30)},
    {"material": "paving", "rect": Rect2i(44, 11, 4, 30)},
    # ...then the roads over them: the county road runs the full width and on off the
    # map; the other six stop at their sidewalks.
    {"material": "road", "rect": Rect2i(0, 12, MAP_SIZE.x, 3)},
    {"material": "road", "rect": Rect2i(6, 25, 41, 2)},
    {"material": "road", "rect": Rect2i(6, 38, 41, 2)},
    {"material": "road", "rect": Rect2i(6, 12, 2, 28)},
    {"material": "road", "rect": Rect2i(19, 12, 2, 28)},
    {"material": "road", "rect": Rect2i(32, 12, 2, 28)},
    {"material": "road", "rect": Rect2i(45, 12, 2, 28)},
]
const TERRAIN_BLOCKING_MATERIALS: Array[String] = ["paddy", "rail", "water"]

const TRUCK_CELL := Vector2i(23, 12)
const TRUCK_ARRIVAL := Vector2i(23, 11)
const TRUCK_FOOTPRINT := Rect2(Vector2(TRUCK_CELL), Vector2.ONE)

const SHOP_BUILDING := Rect2i(21, 6, 3, 3)
const SHOP_ART := "town/seed-shop"
const MARKET_BUILDING := Rect2i(22, 16, 3, 4)
const MARKET_ART := "town/market-hall"
## The two buildings' full PROPS rows, which the contact slices below reuse.
const SHOP_PROP := {"id": "SeedShop", "art": SHOP_ART, "rect": SHOP_BUILDING, "blocks": true, "flip": false}
const MARKET_PROP := {"id": "MarketHall", "art": MARKET_ART, "rect": MARKET_BUILDING, "blocks": true, "flip": false}
## The walkable door cells E resolves, like the farmhouse door: the Seed Shop's
## is below the middle of its +y face, the market hall's beside its open +x
## front. Their contact footprints are slices of the buildings' collision
## rects, below.
const SHOP_CELL := Vector2i(22, 9)
const MARKET_CELL := Vector2i(25, 18)

## Where each villager stands, in `VillagerRules.VillagerId` order (the
## shopkeeper Sato-san, the farmer Gen-san, the resident Hana), and the
## Entities node that draws them.
const VILLAGER_CELLS: Array[Vector2i] = [
    Vector2i(25, 10),
    Vector2i(28, 19),
    Vector2i(28, 9),
]
const VILLAGER_NODE_NAMES: Array[String] = [
    "VillagerShopkeeper",
    "VillagerFarmer",
    "VillagerResident",
]
## Each villager blocks a square this wide, centred on its cell.
const VILLAGER_BLOCK_SIZE := 0.6

## Props that stand too low to hide the farmer: they never fade. Every other
## prop joins `player_occluder`. Single-cell art only: a multi-cell prop's sort
## proxy follows the farmer only while it is a `player_occluder`.
const LOW_ART: Array[String] = [
    "cutouts/barrel",
    "cutouts/bench",
    "cutouts/bush",
    "cutouts/crates",
    "cutouts/flowers",
    "cutouts/jizo",
    "cutouts/mailbox",
    "cutouts/reeds",
    "cutouts/rocks",
    "cutouts/stone-lantern",
    "cutouts/woodpile",
    "town/bicycle-rack",
]

## Art that casts no ground shadow: the thin banners and the reeds standing in
## the river. Every other prop does, whether or not it blocks movement.
const NO_SHADOW_ART: Array[String] = [
    "cutouts/reeds",
    "town/nobori",
]

## How far each multi-cell `town/` art's lowest opaque pixels reach past its
## footprint's +x and +y faces, in cells, for the unflipped art (a flipped prop
## swaps the two). Measured per column from the 2x art as `_prop()` anchors it,
## and kept only where it exceeds 0.1. The crates, sacks and awnings drawn
## there must stay out of the farmer's reach, so `prop_collision()` grows the
## blocking footprint by it; sorting, fading and the sprite anchor keep the art
## footprint. Only multi-cell `town/` art is covered: the shared `cutouts/`
## buildings (shrine, kura, greenhouse, tool shed, camphor) keep their overhang
## on both maps on purpose, a cross-map follow-up.
const ART_APRONS := {
    "town/seed-shop": Vector2(0.65, 0.40),
    "town/cafe": Vector2(0.18, 0.0),
    "town/station": Vector2(0.0, 0.30),
    "town/post-office": Vector2(0.15, 0.23),
    "town/koban": Vector2(0.0, 0.11),
    "town/house-a": Vector2(0.25, 0.25),
    "town/house-b": Vector2(0.0, 0.46),
    "town/market-hall": Vector2(0.35, 0.14),
    "town/shop-house-a": Vector2(0.11, 0.37),
    "town/shop-house-b": Vector2(0.11, 0.0),
    "town/school": Vector2(0.0, 0.32),
    "town/bus-stop": Vector2(0.13, 0.0),
    "town/slide": Vector2(0.0, 0.11),
}

## Every prop but the truck: `id` is its Entities node name, `art` its sprite,
## `rect` its footprint in cells, `blocks` whether it blocks movement (the
## walk-through decor does not) and `flip` whether its art is mirrored.
const PROPS: Array[Dictionary] = [
    # Station front
    SHOP_PROP,
    {"id": "Cafe", "art": "town/cafe", "rect": Rect2i(25, 5, 3, 3), "blocks": true, "flip": false},
    {"id": "Station", "art": "town/station", "rect": Rect2i(29, 5, 7, 3), "blocks": true, "flip": false},
    {"id": "PostOffice", "art": "town/post-office", "rect": Rect2i(37, 5, 3, 3), "blocks": true, "flip": false},
    {"id": "Koban", "art": "town/koban", "rect": Rect2i(41, 6, 2, 2), "blocks": true, "flip": false},
    {"id": "Shopcrates", "art": "cutouts/crates", "rect": Rect2i(24, 6, 1, 1), "blocks": true, "flip": false},
    {"id": "Shoptray", "art": "cutouts/flowers", "rect": Rect2i(21, 9, 1, 1), "blocks": true, "flip": false},
    {"id": "Terrace", "art": "cutouts/bench", "rect": Rect2i(25, 9, 1, 1), "blocks": true, "flip": false},
    {"id": "Cafeplant", "art": "cutouts/bush", "rect": Rect2i(28, 7, 1, 1), "blocks": true, "flip": false},
    {"id": "IslandW", "art": "cutouts/broadleaf-tree", "rect": Rect2i(30, 9, 1, 1), "blocks": true, "flip": false},
    {"id": "IslandWf", "art": "cutouts/flowers", "rect": Rect2i(30, 10, 1, 1), "blocks": true, "flip": false},
    {"id": "IslandE", "art": "cutouts/broadleaf-tree", "rect": Rect2i(36, 9, 1, 1), "blocks": true, "flip": false},
    {"id": "IslandEf", "art": "cutouts/flowers", "rect": Rect2i(35, 10, 1, 1), "blocks": true, "flip": false},
    {"id": "LampS1", "art": "town/street-lamp", "rect": Rect2i(31, 9, 1, 1), "blocks": true, "flip": false},
    {"id": "LampS2", "art": "town/street-lamp", "rect": Rect2i(34, 9, 1, 1), "blocks": true, "flip": false},
    {"id": "Bikes1", "art": "town/bicycle-rack", "rect": Rect2i(36, 6, 1, 1), "blocks": true, "flip": false},
    {"id": "Bikes2", "art": "town/bicycle-rack", "rect": Rect2i(36, 7, 1, 1), "blocks": true, "flip": false},
    {"id": "BusStop", "art": "town/bus-stop", "rect": Rect2i(38, 10, 2, 1), "blocks": true, "flip": false},
    {"id": "Postbox", "art": "cutouts/mailbox", "rect": Rect2i(40, 8, 1, 1), "blocks": true, "flip": false},
    {"id": "VendP1", "art": "cutouts/vending-machine", "rect": Rect2i(43, 7, 1, 1), "blocks": true, "flip": false},
    {"id": "VendP2", "art": "cutouts/vending-machine", "rect": Rect2i(44, 7, 1, 1), "blocks": true, "flip": false},
    {"id": "LampP3", "art": "town/street-lamp", "rect": Rect2i(27, 10, 1, 1), "blocks": true, "flip": false},
    {"id": "LampP4", "art": "town/street-lamp", "rect": Rect2i(42, 10, 1, 1), "blocks": true, "flip": false},
    # Old houses
    {"id": "HouseW1", "art": "town/house-a", "rect": Rect2i(9, 6, 3, 3), "blocks": true, "flip": false},
    {"id": "HouseW2", "art": "town/house-b", "rect": Rect2i(14, 6, 3, 3), "blocks": true, "flip": true},
    {"id": "PersW1", "art": "cutouts/persimmon", "rect": Rect2i(12, 9, 1, 1), "blocks": true, "flip": false},
    {"id": "WellW", "art": "cutouts/well", "rect": Rect2i(13, 6, 1, 1), "blocks": true, "flip": false},
    {"id": "LaundW", "art": "cutouts/laundry", "rect": Rect2i(17, 8, 1, 1), "blocks": true, "flip": false},
    {"id": "WoodW", "art": "cutouts/woodpile", "rect": Rect2i(8, 9, 1, 1), "blocks": true, "flip": false},
    {"id": "TreeW1", "art": "cutouts/broadleaf-tree", "rect": Rect2i(18, 5, 1, 1), "blocks": true, "flip": false},
    {"id": "TreeW2", "art": "cutouts/conifer-tree", "rect": Rect2i(7, 5, 1, 1), "blocks": true, "flip": false},
    {"id": "VendW", "art": "cutouts/vending-machine", "rect": Rect2i(20, 10, 1, 1), "blocks": true, "flip": false},
    {"id": "BambooN0", "art": "cutouts/bamboo", "rect": Rect2i(1, 5, 1, 1), "blocks": true, "flip": false},
    {"id": "BambooN1", "art": "cutouts/bamboo", "rect": Rect2i(3, 6, 1, 1), "blocks": true, "flip": false},
    {"id": "BambooN2", "art": "cutouts/bamboo", "rect": Rect2i(5, 5, 1, 1), "blocks": true, "flip": false},
    {"id": "BambooN3", "art": "cutouts/bamboo", "rect": Rect2i(2, 8, 1, 1), "blocks": true, "flip": false},
    {"id": "BambooN4", "art": "cutouts/bamboo", "rect": Rect2i(4, 9, 1, 1), "blocks": true, "flip": false},
    {"id": "BambooN5", "art": "cutouts/bamboo", "rect": Rect2i(0, 10, 1, 1), "blocks": true, "flip": false},
    {"id": "BambooN6", "art": "cutouts/bamboo", "rect": Rect2i(6, 8, 1, 1), "blocks": true, "flip": false},
    # Shrine grove
    {"id": "Shrine", "art": "cutouts/shrine", "rect": Rect2i(54, 5, 2, 2), "blocks": true, "flip": false},
    {"id": "Torii", "art": "cutouts/torii", "rect": Rect2i(54, 10, 1, 1), "blocks": false, "flip": false},
    {"id": "LanternS1", "art": "cutouts/stone-lantern", "rect": Rect2i(53, 8, 1, 1), "blocks": true, "flip": false},
    {"id": "LanternS2", "art": "cutouts/stone-lantern", "rect": Rect2i(56, 8, 1, 1), "blocks": true, "flip": false},
    {"id": "Camphor", "art": "cutouts/camphor-tree", "rect": Rect2i(51, 5, 2, 2), "blocks": true, "flip": false},
    {"id": "Jizo", "art": "cutouts/jizo", "rect": Rect2i(57, 10, 1, 1), "blocks": true, "flip": false},
    {"id": "CedarS0", "art": "cutouts/conifer-tree", "rect": Rect2i(47, 5, 1, 1), "blocks": true, "flip": false},
    {"id": "CedarS1", "art": "cutouts/conifer-tree", "rect": Rect2i(49, 8, 1, 1), "blocks": true, "flip": false},
    {"id": "CedarS2", "art": "cutouts/conifer-tree", "rect": Rect2i(58, 5, 1, 1), "blocks": true, "flip": false},
    {"id": "CedarS3", "art": "cutouts/conifer-tree", "rect": Rect2i(60, 7, 1, 1), "blocks": true, "flip": false},
    {"id": "CedarS4", "art": "cutouts/conifer-tree", "rect": Rect2i(62, 5, 1, 1), "blocks": true, "flip": false},
    {"id": "CedarS5", "art": "cutouts/conifer-tree", "rect": Rect2i(59, 9, 1, 1), "blocks": true, "flip": false},
    {"id": "CedarS6", "art": "cutouts/conifer-tree", "rect": Rect2i(62, 9, 1, 1), "blocks": true, "flip": false},
    {"id": "CedarS7", "art": "cutouts/conifer-tree", "rect": Rect2i(50, 10, 1, 1), "blocks": true, "flip": false},
    {"id": "CedarS8", "art": "cutouts/conifer-tree", "rect": Rect2i(46, 8, 1, 1), "blocks": true, "flip": false},
    {"id": "CedarS9", "art": "cutouts/conifer-tree", "rect": Rect2i(57, 6, 1, 1), "blocks": true, "flip": false},
    # Houses
    {"id": "HouseA1", "art": "town/house-a", "rect": Rect2i(9, 16, 3, 3), "blocks": true, "flip": false},
    {"id": "HouseA2", "art": "town/house-b", "rect": Rect2i(14, 16, 3, 3), "blocks": true, "flip": true},
    {"id": "HouseA3", "art": "town/house-b", "rect": Rect2i(9, 20, 3, 3), "blocks": true, "flip": false},
    {"id": "HouseA4", "art": "town/house-a", "rect": Rect2i(14, 20, 3, 3), "blocks": true, "flip": true},
    {"id": "PersA", "art": "cutouts/persimmon", "rect": Rect2i(12, 16, 1, 1), "blocks": true, "flip": false},
    {"id": "LaundA", "art": "cutouts/laundry", "rect": Rect2i(12, 22, 1, 1), "blocks": true, "flip": false},
    {"id": "FlowA1", "art": "cutouts/flowers", "rect": Rect2i(17, 17, 1, 1), "blocks": true, "flip": false},
    {"id": "FlowA2", "art": "cutouts/flowers", "rect": Rect2i(11, 19, 1, 1), "blocks": true, "flip": false},
    {"id": "WoodA", "art": "cutouts/woodpile", "rect": Rect2i(17, 22, 1, 1), "blocks": true, "flip": false},
    {"id": "BikeA", "art": "town/bicycle-rack", "rect": Rect2i(13, 23, 1, 1), "blocks": true, "flip": false},
    {"id": "BushA1", "art": "cutouts/bush", "rect": Rect2i(9, 23, 1, 1), "blocks": true, "flip": false},
    {"id": "BushA2", "art": "cutouts/bush", "rect": Rect2i(16, 19, 1, 1), "blocks": true, "flip": false},
    # Market square
    MARKET_PROP,
    {"id": "Stall0", "art": "cutouts/market", "rect": Rect2i(27, 16, 1, 1), "blocks": true, "flip": false},
    {"id": "Stall1", "art": "cutouts/market", "rect": Rect2i(29, 16, 1, 1), "blocks": true, "flip": false},
    {"id": "Stall2", "art": "cutouts/market", "rect": Rect2i(27, 22, 1, 1), "blocks": true, "flip": false},
    {"id": "Stall3", "art": "cutouts/market", "rect": Rect2i(29, 22, 1, 1), "blocks": true, "flip": false},
    {"id": "Flag0", "art": "town/nobori", "rect": Rect2i(26, 15, 1, 1), "blocks": false, "flip": false},
    {"id": "Flag1", "art": "town/nobori", "rect": Rect2i(30, 15, 1, 1), "blocks": false, "flip": false},
    {"id": "Flag2", "art": "town/nobori", "rect": Rect2i(26, 23, 1, 1), "blocks": false, "flip": false},
    {"id": "Flag3", "art": "town/nobori", "rect": Rect2i(31, 19, 1, 1), "blocks": false, "flip": false},
    {"id": "Mcrates", "art": "cutouts/crates", "rect": Rect2i(22, 21, 1, 1), "blocks": true, "flip": false},
    {"id": "Mbarrel", "art": "cutouts/barrel", "rect": Rect2i(23, 22, 1, 1), "blocks": true, "flip": false},
    {"id": "Mbench", "art": "cutouts/bench", "rect": Rect2i(25, 21, 1, 1), "blocks": true, "flip": false},
    {"id": "Mtree", "art": "cutouts/broadleaf-tree", "rect": Rect2i(22, 23, 1, 1), "blocks": true, "flip": false},
    {"id": "Mvend", "art": "cutouts/vending-machine", "rect": Rect2i(30, 19, 1, 1), "blocks": true, "flip": false},
    # Shotengai
    {"id": "ShopA1", "art": "town/shop-house-a", "rect": Rect2i(35, 21, 3, 3), "blocks": true, "flip": false},
    {"id": "ShopA2", "art": "town/shop-house-b", "rect": Rect2i(38, 21, 3, 3), "blocks": true, "flip": false},
    {"id": "ShopA3", "art": "town/shop-house-a", "rect": Rect2i(41, 21, 3, 3), "blocks": true, "flip": false},
    {"id": "HouseA5", "art": "town/house-b", "rect": Rect2i(35, 16, 3, 3), "blocks": true, "flip": false},
    {"id": "HouseA6", "art": "town/house-a", "rect": Rect2i(40, 16, 3, 3), "blocks": true, "flip": false},
    {"id": "PersA3", "art": "cutouts/persimmon", "rect": Rect2i(43, 17, 1, 1), "blocks": true, "flip": false},
    {"id": "FlowA3", "art": "cutouts/flowers", "rect": Rect2i(38, 17, 1, 1), "blocks": true, "flip": false},
    {"id": "RbarrelA3", "art": "cutouts/rain-barrel", "rect": Rect2i(39, 19, 1, 1), "blocks": true, "flip": false},
    {"id": "CratesA3", "art": "cutouts/crates", "rect": Rect2i(37, 19, 1, 1), "blocks": true, "flip": false},
    {"id": "Shopflag0", "art": "town/nobori", "rect": Rect2i(35, 24, 1, 1), "blocks": false, "flip": false},
    {"id": "Shopflag1", "art": "town/nobori", "rect": Rect2i(39, 24, 1, 1), "blocks": false, "flip": false},
    {"id": "Shopflag2", "art": "town/nobori", "rect": Rect2i(43, 24, 1, 1), "blocks": false, "flip": false},
    # Children's park
    {"id": "Swing", "art": "town/swing", "rect": Rect2i(9, 35, 2, 1), "blocks": true, "flip": false},
    {"id": "Slide", "art": "town/slide", "rect": Rect2i(16, 34, 1, 2), "blocks": true, "flip": false},
    {"id": "Sandbox", "art": "town/sandbox", "rect": Rect2i(15, 28, 2, 2), "blocks": true, "flip": false},
    {"id": "Pbench1", "art": "cutouts/bench", "rect": Rect2i(11, 34, 1, 1), "blocks": true, "flip": false},
    {"id": "Pbench2", "art": "cutouts/bench", "rect": Rect2i(14, 34, 1, 1), "blocks": true, "flip": false},
    {"id": "Pbench3", "art": "cutouts/bench", "rect": Rect2i(17, 31, 1, 1), "blocks": true, "flip": false},
    {"id": "Plamp", "art": "town/street-lamp", "rect": Rect2i(12, 29, 1, 1), "blocks": true, "flip": false},
    {"id": "Psak0", "art": "town/cherry-tree", "rect": Rect2i(9, 28, 1, 1), "blocks": true, "flip": false},
    {"id": "Psak1", "art": "town/cherry-tree", "rect": Rect2i(11, 28, 1, 1), "blocks": true, "flip": false},
    {"id": "Psak2", "art": "town/cherry-tree", "rect": Rect2i(17, 29, 1, 1), "blocks": true, "flip": false},
    {"id": "Psak3", "art": "town/cherry-tree", "rect": Rect2i(9, 33, 1, 1), "blocks": true, "flip": false},
    {"id": "Psak4", "art": "town/cherry-tree", "rect": Rect2i(13, 36, 1, 1), "blocks": true, "flip": false},
    {"id": "Psak5", "art": "town/cherry-tree", "rect": Rect2i(17, 36, 1, 1), "blocks": true, "flip": false},
    {"id": "Pbush", "art": "cutouts/bush", "rect": Rect2i(12, 36, 1, 1), "blocks": true, "flip": false},
    # Shotengai
    {"id": "ShopB1", "art": "town/shop-house-b", "rect": Rect2i(28, 28, 3, 3), "blocks": true, "flip": true},
    {"id": "ShopB2", "art": "town/shop-house-a", "rect": Rect2i(28, 31, 3, 3), "blocks": true, "flip": true},
    {"id": "ShopB3", "art": "town/shop-house-b", "rect": Rect2i(28, 34, 3, 3), "blocks": true, "flip": true},
    {"id": "HouseB1", "art": "town/house-a", "rect": Rect2i(22, 28, 3, 3), "blocks": true, "flip": false},
    {"id": "HouseB2", "art": "town/house-b", "rect": Rect2i(22, 32, 3, 3), "blocks": true, "flip": false},
    {"id": "PersB", "art": "cutouts/persimmon", "rect": Rect2i(26, 29, 1, 1), "blocks": true, "flip": false},
    {"id": "LaundB", "art": "cutouts/laundry", "rect": Rect2i(26, 33, 1, 1), "blocks": true, "flip": false},
    {"id": "FlowB", "art": "cutouts/flowers", "rect": Rect2i(25, 35, 1, 1), "blocks": true, "flip": false},
    {"id": "WoodB", "art": "cutouts/woodpile", "rect": Rect2i(22, 36, 1, 1), "blocks": true, "flip": false},
    {"id": "Mainflag0", "art": "town/nobori", "rect": Rect2i(31, 28, 1, 1), "blocks": false, "flip": false},
    {"id": "Mainflag1", "art": "town/nobori", "rect": Rect2i(31, 33, 1, 1), "blocks": false, "flip": false},
    # School
    {"id": "School", "art": "town/school", "rect": Rect2i(36, 28, 7, 3), "blocks": true, "flip": false},
    {"id": "Stree1", "art": "town/cherry-tree", "rect": Rect2i(35, 36, 1, 1), "blocks": true, "flip": false},
    {"id": "Stree2", "art": "town/cherry-tree", "rect": Rect2i(43, 36, 1, 1), "blocks": true, "flip": false},
    {"id": "Stree3", "art": "town/cherry-tree", "rect": Rect2i(35, 28, 1, 1), "blocks": true, "flip": false},
    {"id": "Stree4", "art": "cutouts/broadleaf-tree", "rect": Rect2i(43, 28, 1, 1), "blocks": true, "flip": false},
    {"id": "Sbikes", "art": "town/bicycle-rack", "rect": Rect2i(43, 31, 1, 1), "blocks": true, "flip": false},
    {"id": "Sflow", "art": "cutouts/flowers", "rect": Rect2i(39, 31, 1, 1), "blocks": true, "flip": false},
    # Riverside park
    {"id": "Rsak0", "art": "town/cherry-tree", "rect": Rect2i(2, 41, 1, 1), "blocks": true, "flip": false},
    {"id": "Rsak1", "art": "town/cherry-tree", "rect": Rect2i(6, 44, 1, 1), "blocks": true, "flip": false},
    {"id": "Rsak2", "art": "town/cherry-tree", "rect": Rect2i(10, 41, 1, 1), "blocks": true, "flip": false},
    {"id": "Rsak3", "art": "town/cherry-tree", "rect": Rect2i(14, 44, 1, 1), "blocks": true, "flip": false},
    {"id": "Rsak4", "art": "town/cherry-tree", "rect": Rect2i(18, 41, 1, 1), "blocks": true, "flip": false},
    {"id": "Rsak5", "art": "town/cherry-tree", "rect": Rect2i(22, 44, 1, 1), "blocks": true, "flip": false},
    {"id": "Rsak6", "art": "town/cherry-tree", "rect": Rect2i(26, 41, 1, 1), "blocks": true, "flip": false},
    {"id": "Rsak7", "art": "town/cherry-tree", "rect": Rect2i(30, 44, 1, 1), "blocks": true, "flip": false},
    {"id": "Rsak8", "art": "town/cherry-tree", "rect": Rect2i(34, 41, 1, 1), "blocks": true, "flip": false},
    {"id": "Rsak9", "art": "town/cherry-tree", "rect": Rect2i(38, 44, 1, 1), "blocks": true, "flip": false},
    {"id": "Rsak10", "art": "town/cherry-tree", "rect": Rect2i(42, 41, 1, 1), "blocks": true, "flip": false},
    {"id": "Rsak11", "art": "town/cherry-tree", "rect": Rect2i(46, 44, 1, 1), "blocks": true, "flip": false},
    {"id": "Rsak12", "art": "town/cherry-tree", "rect": Rect2i(50, 41, 1, 1), "blocks": true, "flip": false},
    {"id": "Rsak13", "art": "town/cherry-tree", "rect": Rect2i(54, 44, 1, 1), "blocks": true, "flip": false},
    {"id": "Rsak14", "art": "town/cherry-tree", "rect": Rect2i(58, 41, 1, 1), "blocks": true, "flip": false},
    {"id": "Rsak15", "art": "town/cherry-tree", "rect": Rect2i(62, 44, 1, 1), "blocks": true, "flip": false},
    {"id": "Rbench0", "art": "cutouts/bench", "rect": Rect2i(8, 44, 1, 1), "blocks": true, "flip": false},
    {"id": "Rbench1", "art": "cutouts/bench", "rect": Rect2i(20, 44, 1, 1), "blocks": true, "flip": false},
    {"id": "Rbench2", "art": "cutouts/bench", "rect": Rect2i(25, 44, 1, 1), "blocks": true, "flip": false},
    {"id": "Rbench3", "art": "cutouts/bench", "rect": Rect2i(36, 44, 1, 1), "blocks": true, "flip": false},
    {"id": "Rbench4", "art": "cutouts/bench", "rect": Rect2i(49, 44, 1, 1), "blocks": true, "flip": false},
    {"id": "Rbench5", "art": "cutouts/bench", "rect": Rect2i(53, 44, 1, 1), "blocks": true, "flip": false},
    {"id": "Rflow0", "art": "cutouts/flowers", "rect": Rect2i(4, 41, 1, 1), "blocks": true, "flip": false},
    {"id": "Rflow1", "art": "cutouts/flowers", "rect": Rect2i(13, 41, 1, 1), "blocks": true, "flip": false},
    {"id": "Rflow2", "art": "cutouts/flowers", "rect": Rect2i(28, 41, 1, 1), "blocks": true, "flip": false},
    {"id": "Rflow3", "art": "cutouts/flowers", "rect": Rect2i(40, 41, 1, 1), "blocks": true, "flip": false},
    {"id": "Rflow4", "art": "cutouts/flowers", "rect": Rect2i(44, 41, 1, 1), "blocks": true, "flip": false},
    {"id": "Rflow5", "art": "cutouts/flowers", "rect": Rect2i(60, 41, 1, 1), "blocks": true, "flip": false},
    {"id": "Rlamp0", "art": "town/street-lamp", "rect": Rect2i(15, 41, 1, 1), "blocks": true, "flip": false},
    {"id": "Rlamp1", "art": "town/street-lamp", "rect": Rect2i(29, 41, 1, 1), "blocks": true, "flip": false},
    {"id": "Rlamp2", "art": "town/street-lamp", "rect": Rect2i(43, 41, 1, 1), "blocks": true, "flip": false},
    {"id": "Rlamp3", "art": "town/street-lamp", "rect": Rect2i(56, 41, 1, 1), "blocks": true, "flip": false},
    {"id": "Reeds0", "art": "cutouts/reeds", "rect": Rect2i(4, 45, 1, 1), "blocks": false, "flip": false},
    {"id": "Reeds1", "art": "cutouts/reeds", "rect": Rect2i(18, 45, 1, 1), "blocks": false, "flip": false},
    {"id": "Reeds2", "art": "cutouts/reeds", "rect": Rect2i(31, 45, 1, 1), "blocks": false, "flip": false},
    {"id": "Reeds3", "art": "cutouts/reeds", "rect": Rect2i(47, 45, 1, 1), "blocks": false, "flip": false},
    {"id": "Reeds4", "art": "cutouts/reeds", "rect": Rect2i(61, 45, 1, 1), "blocks": false, "flip": false},
    {"id": "Rrocks1", "art": "cutouts/rocks", "rect": Rect2i(12, 45, 1, 1), "blocks": true, "flip": false},
    {"id": "Rrocks2", "art": "cutouts/rocks", "rect": Rect2i(55, 45, 1, 1), "blocks": true, "flip": false},
    # Paddies
    {"id": "Kura", "art": "cutouts/storehouse", "rect": Rect2i(57, 32, 5, 4), "blocks": true, "flip": false},
    {"id": "Scare1", "art": "cutouts/scarecrow", "rect": Rect2i(55, 19, 1, 1), "blocks": true, "flip": false},
    {"id": "Scare2", "art": "cutouts/scarecrow", "rect": Rect2i(56, 27, 1, 1), "blocks": true, "flip": false},
    {"id": "ShedE", "art": "cutouts/tool-shed", "rect": Rect2i(50, 38, 2, 2), "blocks": true, "flip": false},
    {"id": "TreeE1", "art": "cutouts/persimmon", "rect": Rect2i(62, 37, 1, 1), "blocks": true, "flip": false},
    {"id": "TreeE2", "art": "cutouts/broadleaf-tree", "rect": Rect2i(53, 38, 1, 1), "blocks": true, "flip": false},
    {"id": "Greenhouse", "art": "cutouts/greenhouse", "rect": Rect2i(57, 37, 5, 4), "blocks": true, "flip": false},
    {"id": "WoodE", "art": "cutouts/woodpile", "rect": Rect2i(62, 33, 1, 1), "blocks": true, "flip": false},
    {"id": "WellE", "art": "cutouts/well", "rect": Rect2i(56, 33, 1, 1), "blocks": true, "flip": false},
    {"id": "PoleE0", "art": "cutouts/utility-pole", "rect": Rect2i(55, 16, 1, 1), "blocks": true, "flip": false},
    {"id": "PoleE1", "art": "cutouts/utility-pole", "rect": Rect2i(55, 23, 1, 1), "blocks": true, "flip": false},
    {"id": "PoleE2", "art": "cutouts/utility-pole", "rect": Rect2i(55, 30, 1, 1), "blocks": true, "flip": false},
    {"id": "PoleE3", "art": "cutouts/utility-pole", "rect": Rect2i(48, 30, 1, 1), "blocks": true, "flip": false},
    # West woods
    {"id": "VillageSign", "art": "cutouts/village-sign", "rect": Rect2i(2, 16, 1, 1), "blocks": true, "flip": false},
    {"id": "WoodsW0", "art": "cutouts/broadleaf-tree", "rect": Rect2i(0, 18, 1, 1), "blocks": true, "flip": false},
    {"id": "WoodsW1", "art": "cutouts/conifer-tree", "rect": Rect2i(3, 19, 1, 1), "blocks": true, "flip": false},
    {"id": "WoodsW2", "art": "cutouts/conifer-tree", "rect": Rect2i(1, 21, 1, 1), "blocks": true, "flip": false},
    {"id": "WoodsW3", "art": "cutouts/broadleaf-tree", "rect": Rect2i(4, 23, 1, 1), "blocks": true, "flip": false},
    {"id": "WoodsW4", "art": "cutouts/conifer-tree", "rect": Rect2i(0, 25, 1, 1), "blocks": true, "flip": false},
    {"id": "WoodsW5", "art": "cutouts/conifer-tree", "rect": Rect2i(2, 27, 1, 1), "blocks": true, "flip": false},
    {"id": "WoodsW6", "art": "cutouts/broadleaf-tree", "rect": Rect2i(4, 29, 1, 1), "blocks": true, "flip": false},
    {"id": "WoodsW7", "art": "cutouts/conifer-tree", "rect": Rect2i(1, 31, 1, 1), "blocks": true, "flip": false},
    {"id": "WoodsW8", "art": "cutouts/conifer-tree", "rect": Rect2i(3, 33, 1, 1), "blocks": true, "flip": false},
    {"id": "WoodsW9", "art": "cutouts/broadleaf-tree", "rect": Rect2i(0, 35, 1, 1), "blocks": true, "flip": false},
    {"id": "WoodsW10", "art": "cutouts/conifer-tree", "rect": Rect2i(2, 37, 1, 1), "blocks": true, "flip": false},
    {"id": "WoodsW11", "art": "cutouts/conifer-tree", "rect": Rect2i(4, 39, 1, 1), "blocks": true, "flip": false},
    {"id": "WoodsW12", "art": "cutouts/broadleaf-tree", "rect": Rect2i(1, 40, 1, 1), "blocks": true, "flip": false},
    # Streets
    {"id": "Pole0", "art": "cutouts/utility-pole", "rect": Rect2i(3, 15, 1, 1), "blocks": true, "flip": false},
    {"id": "Pole1", "art": "cutouts/utility-pole", "rect": Rect2i(12, 15, 1, 1), "blocks": true, "flip": false},
    {"id": "Pole2", "art": "cutouts/utility-pole", "rect": Rect2i(38, 15, 1, 1), "blocks": true, "flip": false},
    {"id": "Pole3", "art": "cutouts/utility-pole", "rect": Rect2i(50, 15, 1, 1), "blocks": true, "flip": false},
    {"id": "Pole4", "art": "cutouts/utility-pole", "rect": Rect2i(60, 15, 1, 1), "blocks": true, "flip": false},
    {"id": "Pole5", "art": "cutouts/utility-pole", "rect": Rect2i(2, 11, 1, 1), "blocks": true, "flip": false},
    {"id": "Pole6", "art": "cutouts/utility-pole", "rect": Rect2i(16, 11, 1, 1), "blocks": true, "flip": false},
    {"id": "Pole7", "art": "cutouts/utility-pole", "rect": Rect2i(47, 11, 1, 1), "blocks": true, "flip": false},
    {"id": "Pole8", "art": "cutouts/utility-pole", "rect": Rect2i(61, 11, 1, 1), "blocks": true, "flip": false},
    {"id": "Pole9", "art": "cutouts/utility-pole", "rect": Rect2i(5, 21, 1, 1), "blocks": true, "flip": false},
    {"id": "Pole10", "art": "cutouts/utility-pole", "rect": Rect2i(5, 34, 1, 1), "blocks": true, "flip": false},
    {"id": "Pole11", "art": "cutouts/utility-pole", "rect": Rect2i(18, 19, 1, 1), "blocks": true, "flip": false},
    {"id": "Pole12", "art": "cutouts/utility-pole", "rect": Rect2i(18, 33, 1, 1), "blocks": true, "flip": false},
    {"id": "Pole13", "art": "cutouts/utility-pole", "rect": Rect2i(21, 30, 1, 1), "blocks": true, "flip": false},
    {"id": "Pole14", "art": "cutouts/utility-pole", "rect": Rect2i(44, 20, 1, 1), "blocks": true, "flip": false},
    {"id": "Pole15", "art": "cutouts/utility-pole", "rect": Rect2i(44, 33, 1, 1), "blocks": true, "flip": false},
    {"id": "Pole16", "art": "cutouts/utility-pole", "rect": Rect2i(47, 22, 1, 1), "blocks": true, "flip": false},
    {"id": "Pole17", "art": "cutouts/utility-pole", "rect": Rect2i(47, 34, 1, 1), "blocks": true, "flip": false},
    {"id": "Pole18", "art": "cutouts/utility-pole", "rect": Rect2i(11, 24, 1, 1), "blocks": true, "flip": false},
    {"id": "Pole19", "art": "cutouts/utility-pole", "rect": Rect2i(16, 27, 1, 1), "blocks": true, "flip": false},
    {"id": "Pole20", "art": "cutouts/utility-pole", "rect": Rect2i(40, 27, 1, 1), "blocks": true, "flip": false},
    {"id": "Pole21", "art": "cutouts/utility-pole", "rect": Rect2i(11, 37, 1, 1), "blocks": true, "flip": false},
    {"id": "Pole22", "art": "cutouts/utility-pole", "rect": Rect2i(26, 37, 1, 1), "blocks": true, "flip": false},
    {"id": "Pole23", "art": "cutouts/utility-pole", "rect": Rect2i(40, 37, 1, 1), "blocks": true, "flip": false},
    {"id": "Pole24", "art": "cutouts/utility-pole", "rect": Rect2i(15, 40, 1, 1), "blocks": true, "flip": false},
    {"id": "Pole25", "art": "cutouts/utility-pole", "rect": Rect2i(27, 40, 1, 1), "blocks": true, "flip": false},
    {"id": "Pole26", "art": "cutouts/utility-pole", "rect": Rect2i(39, 40, 1, 1), "blocks": true, "flip": false},
    {"id": "Mlamp0", "art": "town/street-lamp", "rect": Rect2i(34, 18, 1, 1), "blocks": true, "flip": false},
    {"id": "Mlamp1", "art": "town/street-lamp", "rect": Rect2i(34, 22, 1, 1), "blocks": true, "flip": false},
    {"id": "Mlamp2", "art": "town/street-lamp", "rect": Rect2i(34, 30, 1, 1), "blocks": true, "flip": false},
    {"id": "Mlamp3", "art": "town/street-lamp", "rect": Rect2i(34, 34, 1, 1), "blocks": true, "flip": false},
    {"id": "Mlamp4", "art": "town/street-lamp", "rect": Rect2i(31, 22, 1, 1), "blocks": true, "flip": false},
    {"id": "Mirror0", "art": "town/curve-mirror", "rect": Rect2i(8, 24, 1, 1), "blocks": true, "flip": false},
    {"id": "Mirror1", "art": "town/curve-mirror", "rect": Rect2i(21, 27, 1, 1), "blocks": true, "flip": false},
    {"id": "Mirror2", "art": "town/curve-mirror", "rect": Rect2i(44, 24, 1, 1), "blocks": true, "flip": false},
    {"id": "Mirror3", "art": "town/curve-mirror", "rect": Rect2i(8, 37, 1, 1), "blocks": true, "flip": false},
    {"id": "Mirror4", "art": "town/curve-mirror", "rect": Rect2i(34, 37, 1, 1), "blocks": true, "flip": false},
    {"id": "Mirror5", "art": "town/curve-mirror", "rect": Rect2i(47, 27, 1, 1), "blocks": true, "flip": false},
    {"id": "VendS0", "art": "cutouts/vending-machine", "rect": Rect2i(17, 24, 1, 1), "blocks": true, "flip": false},
    {"id": "VendS1", "art": "cutouts/vending-machine", "rect": Rect2i(21, 37, 1, 1), "blocks": true, "flip": false},
    {"id": "VendS2", "art": "cutouts/vending-machine", "rect": Rect2i(44, 40, 1, 1), "blocks": true, "flip": false},
    # Railway
    {"id": "Treeline0", "art": "cutouts/conifer-tree", "rect": Rect2i(0, 1, 1, 1), "blocks": false, "flip": false},
    {"id": "Treeline1", "art": "cutouts/broadleaf-tree", "rect": Rect2i(3, 0, 1, 1), "blocks": false, "flip": false},
    {"id": "Treeline2", "art": "cutouts/conifer-tree", "rect": Rect2i(6, 1, 1, 1), "blocks": false, "flip": false},
    {"id": "Treeline3", "art": "cutouts/broadleaf-tree", "rect": Rect2i(9, 0, 1, 1), "blocks": false, "flip": false},
    {"id": "Treeline4", "art": "cutouts/conifer-tree", "rect": Rect2i(12, 1, 1, 1), "blocks": false, "flip": false},
    {"id": "Treeline5", "art": "cutouts/broadleaf-tree", "rect": Rect2i(15, 0, 1, 1), "blocks": false, "flip": false},
    {"id": "Treeline6", "art": "cutouts/conifer-tree", "rect": Rect2i(18, 1, 1, 1), "blocks": false, "flip": false},
    {"id": "Treeline7", "art": "cutouts/broadleaf-tree", "rect": Rect2i(21, 0, 1, 1), "blocks": false, "flip": false},
    {"id": "Treeline8", "art": "cutouts/conifer-tree", "rect": Rect2i(24, 1, 1, 1), "blocks": false, "flip": false},
    {"id": "Treeline9", "art": "cutouts/broadleaf-tree", "rect": Rect2i(27, 0, 1, 1), "blocks": false, "flip": false},
    {"id": "Treeline10", "art": "cutouts/conifer-tree", "rect": Rect2i(30, 1, 1, 1), "blocks": false, "flip": false},
    {"id": "Treeline11", "art": "cutouts/broadleaf-tree", "rect": Rect2i(33, 0, 1, 1), "blocks": false, "flip": false},
    {"id": "Treeline12", "art": "cutouts/conifer-tree", "rect": Rect2i(36, 1, 1, 1), "blocks": false, "flip": false},
    {"id": "Treeline13", "art": "cutouts/broadleaf-tree", "rect": Rect2i(39, 0, 1, 1), "blocks": false, "flip": false},
    {"id": "Treeline14", "art": "cutouts/conifer-tree", "rect": Rect2i(42, 1, 1, 1), "blocks": false, "flip": false},
    {"id": "Treeline15", "art": "cutouts/broadleaf-tree", "rect": Rect2i(45, 0, 1, 1), "blocks": false, "flip": false},
    {"id": "Treeline16", "art": "cutouts/conifer-tree", "rect": Rect2i(48, 1, 1, 1), "blocks": false, "flip": false},
    {"id": "Treeline17", "art": "cutouts/broadleaf-tree", "rect": Rect2i(51, 0, 1, 1), "blocks": false, "flip": false},
    {"id": "Treeline18", "art": "cutouts/conifer-tree", "rect": Rect2i(54, 1, 1, 1), "blocks": false, "flip": false},
    {"id": "Treeline19", "art": "cutouts/broadleaf-tree", "rect": Rect2i(57, 0, 1, 1), "blocks": false, "flip": false},
    {"id": "Treeline20", "art": "cutouts/conifer-tree", "rect": Rect2i(60, 1, 1, 1), "blocks": false, "flip": false},
    {"id": "Treeline21", "art": "cutouts/broadleaf-tree", "rect": Rect2i(63, 0, 1, 1), "blocks": false, "flip": false},
    # Far bank
    {"id": "Farbank0", "art": "cutouts/conifer-tree", "rect": Rect2i(1, 49, 1, 1), "blocks": false, "flip": false},
    {"id": "Farbank1", "art": "cutouts/broadleaf-tree", "rect": Rect2i(5, 50, 1, 1), "blocks": false, "flip": false},
    {"id": "Farbank2", "art": "cutouts/conifer-tree", "rect": Rect2i(9, 51, 1, 1), "blocks": false, "flip": false},
    {"id": "Farbank3", "art": "cutouts/broadleaf-tree", "rect": Rect2i(13, 49, 1, 1), "blocks": false, "flip": false},
    {"id": "Farbank4", "art": "cutouts/conifer-tree", "rect": Rect2i(17, 50, 1, 1), "blocks": false, "flip": false},
    {"id": "Farbank5", "art": "cutouts/broadleaf-tree", "rect": Rect2i(21, 51, 1, 1), "blocks": false, "flip": false},
    {"id": "Farbank6", "art": "cutouts/conifer-tree", "rect": Rect2i(25, 49, 1, 1), "blocks": false, "flip": false},
    {"id": "Farbank7", "art": "cutouts/broadleaf-tree", "rect": Rect2i(29, 50, 1, 1), "blocks": false, "flip": false},
    {"id": "Farbank8", "art": "cutouts/conifer-tree", "rect": Rect2i(33, 51, 1, 1), "blocks": false, "flip": false},
    {"id": "Farbank9", "art": "cutouts/broadleaf-tree", "rect": Rect2i(37, 49, 1, 1), "blocks": false, "flip": false},
    {"id": "Farbank10", "art": "cutouts/conifer-tree", "rect": Rect2i(41, 50, 1, 1), "blocks": false, "flip": false},
    {"id": "Farbank11", "art": "cutouts/broadleaf-tree", "rect": Rect2i(45, 51, 1, 1), "blocks": false, "flip": false},
    {"id": "Farbank12", "art": "cutouts/conifer-tree", "rect": Rect2i(49, 49, 1, 1), "blocks": false, "flip": false},
    {"id": "Farbank13", "art": "cutouts/broadleaf-tree", "rect": Rect2i(53, 50, 1, 1), "blocks": false, "flip": false},
    {"id": "Farbank14", "art": "cutouts/conifer-tree", "rect": Rect2i(57, 51, 1, 1), "blocks": false, "flip": false},
    {"id": "Farbank15", "art": "cutouts/broadleaf-tree", "rect": Rect2i(61, 49, 1, 1), "blocks": false, "flip": false},
]

## The ground decals besides the railway track (drawn 1x below the actors): a
## zebra crossing on the county road, one on main street.
const CROSSWALKS: Array[Dictionary] = [
    {"art": "town/crosswalk-road-x-3", "rect": Rect2i(29, 12, 2, 3)},
    {"art": "town/crosswalk-road-y-2", "rect": Rect2i(32, 16, 2, 2)},
]
const RAIL_TRACK_ART := "town/railway-track"

static func camera_bounds() -> Rect2:
    return WorldMath.map_camera_bounds(MAP_SIZE)

static func material_at(cell: Vector2i) -> String:
    return TerrainTable.material_at(TERRAIN_RECTS, MAP_SIZE, cell)

static func blocks_movement(cell: Vector2i) -> bool:
    return TERRAIN_BLOCKING_MATERIALS.has(material_at(cell))

static func art_path(art: String) -> String:
    return "%s%s.png" % [ART_DIR, art]

static func prop_footprint(entry: Dictionary) -> Rect2:
    return Rect2(entry["rect"])

static func prop_fades(entry: Dictionary) -> bool:
    return not LOW_ART.has(entry["art"])

static func prop_casts_shadow(entry: Dictionary) -> bool:
    return not NO_SHADOW_ART.has(entry["art"])

## What the farmer collides with: the art footprint grown on its +x and +y
## sides by the art's apron (swapped when the sprite is mirrored, which swaps
## the grid axes). The swap is exact only for a square footprint (every
## mirrored building today is 3x3); the apron measuring test would catch a
## non-square one.
static func prop_collision(entry: Dictionary) -> Rect2:
    var apron: Vector2 = ART_APRONS.get(entry["art"], Vector2.ZERO)
    if entry["flip"]:
        apron = Vector2(apron.y, apron.x)
    var footprint := prop_footprint(entry)
    return Rect2(footprint.position, footprint.size + apron)

## The truck and every blocking prop, as `{"node", "footprint"}` like the
## farm's, the footprint being the prop's collision rect.
static func blocking_props() -> Array:
    var result: Array = [{"node": "Truck", "footprint": TRUCK_FOOTPRINT}]
    for entry in PROPS:
        if entry["blocks"]:
            result.append({"node": entry["id"], "footprint": prop_collision(entry)})
    return result

## Props wider or deeper than one cell, whose ground-plane sort must yield to
## the player across both southern front edges, keyed by Entities child name.
static func multi_cell_occluders() -> Dictionary:
    var result := {}
    for entry in PROPS:
        var footprint := prop_footprint(entry)
        if footprint.size.x > 1.0 or footprint.size.y > 1.0:
            result[entry["id"]] = WorldMath.front_sort(footprint)
    return result

## The Seed Shop's and the market hall's contact slices: the strip of the
## building's collision face its door cell stands against, so E reaches from
## wherever the farmer can stand (the shop's by its door cell, the hall's along
## its whole front).
static func shop_contact_footprint() -> Rect2:
    return WorldContract.door_contact_footprint(prop_collision(SHOP_PROP), SHOP_CELL)

## The hall has no door to find, so E answers along its whole produce front
## (HPA-992): the door slice stretched over the full +x face of the hall's
## collision, still keyed to the one canonical door cell.
static func market_contact_footprint() -> Rect2:
    var hall := prop_collision(MARKET_PROP)
    var slice := WorldContract.door_contact_footprint(hall, MARKET_CELL)
    return Rect2(slice.position.x, hall.position.y, slice.size.x, hall.size.y)

static func villager_footprint(index: int) -> Rect2:
    var inset := (1.0 - VILLAGER_BLOCK_SIZE) / 2.0
    return Rect2(
        Vector2(VILLAGER_CELLS[index]) + Vector2(inset, inset),
        Vector2(VILLAGER_BLOCK_SIZE, VILLAGER_BLOCK_SIZE),
    )

static func villager_footprints() -> Array[Rect2]:
    var result: Array[Rect2] = []
    for index in VILLAGER_CELLS.size():
        result.append(villager_footprint(index))
    return result

## HPA-743 canonical E-interact regions in contract order (this order breaks
## distance ties): truck, shop, market, then the three villagers — each maps
## an interactable cell to its contact footprint.
static func interact_regions() -> Array:
    var regions: Array = [
        {"cell": TRUCK_CELL, "footprint": TRUCK_FOOTPRINT},
        {"cell": SHOP_CELL, "footprint": shop_contact_footprint()},
        {"cell": MARKET_CELL, "footprint": market_contact_footprint()},
    ]
    for index in VILLAGER_CELLS.size():
        regions.append({"cell": VILLAGER_CELLS[index], "footprint": villager_footprint(index)})
    return regions

static func villager_cell(id: VillagerRules.VillagerId) -> Vector2i:
    return VILLAGER_CELLS[id]

static func villager_at(cell: Variant) -> int:
    if not (cell is Vector2i):
        return -1
    return VILLAGER_CELLS.find(cell)

## The ground decals in draw order, as `{"art", "rect"}` rows: one railway
## track piece per cell along the bed, as far along it as the camera sees
## (the bed runs on past both map edges), then the crosswalks.
static func decals() -> Array[Dictionary]:
    var first := 0
    var last := MAP_SIZE.x - 1
    for cell in WorldMath.backdrop_cells(camera_bounds(), MAP_SIZE):
        if cell.y >= RAIL_BED.position.y and cell.y < RAIL_BED.end.y:
            first = mini(first, cell.x)
            last = maxi(last, cell.x)
    var rows: Array[Dictionary] = []
    for x in range(first, last + 1):
        rows.append({
            "art": RAIL_TRACK_ART,
            "rect": Rect2i(x, RAIL_BED.position.y, 1, RAIL_BED.size.y),
        })
    rows.append_array(CROSSWALKS)
    return rows
