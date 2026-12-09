# M5 spec: agriculture, seasons and food

Same JSON rules as M3/M4. Everything lives in the sim; views read it.

## 1. Climate (`scripts/sim/systems/weather_system.gd`, `class_name WeatherSystem`, cadence 450 = hourly)
- Season from `SimClock.season()` (`dry` / `wet`, 6 days each).
- Each game day at 00:00 the system rolls (`SimRng.roll(world_seed, hash("rain"), 0, day)`) for `flags.weather = {"rain": bool, "since": tick}`: wet season 70% rain, dry season 8%.
- Hourly effect on every field tile: rain → moisture +6; no rain → moisture −(dry 1.0 / wet 0.4). Clamped 0–100.
- `flags.water_pos`: the nearest point whose terrain height < `meta.water` (water level) within 90 m of the settlement, found at founding by scanning `height.bin` (headless). Absent → hand-watering is impossible (log it).

## 2. Fields (`scripts/sim/systems/farm_system.gd`, `class_name FarmSystem`, cadence 90)
Store `fields`: id → `{pos, rot, w, d, crop: "grain", tiles: [ {fert, moist, state: "wild"|"tilled"|"sown"|"growing"|"ripe"|"dead", growth, health, pest: bool} ... ] }`. Tiles are 2 × 2 m, row-major, `cols = w/2`.
- `designate_field {pos, w, d, crop}` (actor −1/0): 4–16 m per side; walkable; no overlap with sites, stockpiles or fields. `remove_field {field}`.
- Initial tile fertility 55 ± 15 (rng "soil"); moisture 40.
- Jobs posted per field, at most one open job per kind per field (each job works up to 4 tiles):
  - `till` (tool hoe, skill farming, 0.25 work-h per tile): wild → tilled.
  - `sow` (needs 1 `seed_grain` per tile delivered by the worker from a stockpile, 0.1 h per tile): tilled → sown (growth 0). Only during the **wet season or the first 2 days of dry**.
  - `water` (no tool): walk to `flags.water_pos`, then to the field, raising up to 4 tiles' moisture by +45. Posted when any sown, growing or ripe tile has moisture < 35; up to 2 water jobs per field at once.
  - `harvest` (skill farming, 0.15 h per tile): ripe → tilled. Each tile spawns `grain` ×4 and `seed_grain` ×1 (+1 when health > 80) and `thatch` ×1 on the ground (they are hauled by existing haul jobs). Thatch now has a real source.
  - `pull_pests` (0.2 h per tile): pest → false.
- Growth per field run (90 ticks): sown/growing tiles gain `growth += rate`, where a full crop takes **5 days** at moisture 40–80 and fertility 55. The rate scales by fertility/55 and by the moisture factor: 1.0 in 40–80, 0.5 in 20–40, 0.2 below 20, 0.7 above 90. growth ≥ 0.15 → growing; ≥ 1.0 → ripe.
- Stress: moisture < 20 → health −(25/day; 12 was too gentle to matter within one crop); pest → health −(20/day), and the pest spreads to a neighbour tile with 15%/day. health ≤ 0 → dead (cleared back to tilled by the next till job). Ripe tiles left 3 days rot to dead.
- **Rootworm** (one pest event): once per wet season, on day 2, a seeded roll picks one sown/growing tile of one field → pest. Emits `pest_outbreak`.
- Harvesting drains fertility (−6 per tile); fallow tilled tiles regain +2/day.

## 3. Food
- Spoilage: every food item record gets `age` (ticks). Items in a stockpile age at 1×, inside a complete `storage_shed` stockpile at 0.5×, and on the ground at 1.5×. When `age ≥ spoil_days × ticks_per_day` (spoil_days > 0), the stack is removed and `item_spoiled {def, count}` is emitted. (Implemented in `ItemsSystem`, cadence 450.)
- Cooking (`defs recipes`): `cook_meal` at workshop `hearth` (provided by the hearth design: the hearth becomes a workshop record of kind `hearth`): inputs `grain 2, root 1` → `cooked_meal 3`, 1 work-h, skill cooking, no tool. A second recipe, `cook_stew`: `grain 2, raw_meat 1` → `cooked_meal 4`. Orders: keep 15 meals stockpiled.
- Drying: the `drying_rack` building becomes a workshop of kind `drying_rack`. `dry_meat`: `raw_meat 2` → `dried_meat 2`, 0.2 work-h to hang, then the input sits for 1 day (passive: `ready_at`) before the output appears. Orders: dry while raw_meat is stockpiled.
- Citizens eat the best food available: cooked_meal > dried_meat > others by nutrition. Eating a cooked meal also gives +5 mood for 6 h (record `meal_bonus_until`).
- Starting supplies gain `seed_grain` ×40 and `hoe_iron` ×2.

## 4. Views and tools
- `FieldWorldView`: tile meshes per state (assets `field_tilled`, `field_sprout`, `field_grain_young`, `field_grain_ripe`, `field_dead`), batched with MultiMesh by state. Wilted look: a `field_grain_wilted` model when health < 50 and moisture < 20. Pest tiles get a small marker.
- **Lens (L):** cycles off / moisture / fertility. It draws coloured translucent quads over each tile (dry ochre → wet teal; poor grey → rich green) and a small legend in the HUD.
- **Designate (B picker → "Field")**: the ghost is a resizable rectangle (scroll or `[` `]` change the size in 2 m steps).
- Rain: a simple particle rain near the camera while `flags.weather.rain` is set, and slightly darker sky energy.

## 5. Tests (`test_agriculture`)
- **Full season:** a field of 8×8 m designated at founding; 14 game days stepped (dry: tilled; wet: sown, grown, harvested). Tiles get tilled, sown, grown and harvested; harvested grain > 0 enters stockpiles; seed is returned.
- **Drought:** a dry-season field with water jobs disabled (`flags.no_watering`) wilts (health < 50) and some tiles die; the same field with watering keeps health > 70.
- **Rain:** during the wet season moisture rises without water jobs.
- **Pest:** a rootworm outbreak appears in the wet season, and a `pull_pests` job clears it.
- **Cooking:** grain plus roots become cooked meals at the hearth; citizens eat meals.
- **Spoilage:** berries left 4 days rot (`item_spoiled`); dried meat after 4 days does not; berries in a storage shed last longer than in a stockpile.
- Determinism and save continuity.
