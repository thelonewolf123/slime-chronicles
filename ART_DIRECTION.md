# Marrowborn: Art Direction

> Status: v1, proposed. It applies to every asset generated through `ASSET_PIPELINE.md`. Names follow `NAMING_BIBLE.md`.

## 1. The style in one line

**"Luminous field-guide."** Soft, painterly-stylised low poly. It should read like a naturalist's illustrated journal of a living world: grounded earthy forms, readable silhouettes, and one signature light source in the world, **marrow glow**.

### Why this style
- **Achievable by a small team with procedural tools.** Flat and gradient vertex-coloured materials need no hand-painted textures. Shapes are built from scripted primitives, voxel-remeshed and smoothed in Blender, which the existing `lowpoly.py` kit already supports. Cel shading and outlines are already implemented (`CreatureModel.setup(..., toon = true)`).
- **Runs on the web build** (GL Compatibility): low triangle counts, few textures, and fog and atmosphere for depth instead of heavy post-processing.
- **Supports the fiction:** the world is a body. Landforms have organic, bone-like and sinew-like shapes, and marrow is the only "magic light".

---

## 2. Colour palette

### 2.1 World base (earth, wood, stone)
| Token | Hex | Use |
|---|---|---|
| `soil_dark` | `#3b2e24` | Wet earth, deep shadow zones |
| `soil` | `#6b5340` | Paths, tilled fields |
| `ochre` | `#c9a25a` | Dry grass, thatch, sun-baked clay |
| `moss` | `#5f8a3a` | Healthy vegetation |
| `fern` | `#89a856` | Highlight greens |
| `bark` | `#5a3a24` | Trunks, dark timber |
| `timber` | `#9a6a42` | Worked wood, planks |
| `slate` | `#6f7378` | Stone, cliffs |
| `bone` | `#d8d0bc` | Pale stone, Ossuant, bone formations |
| `water_deep` | `#2b5a6b` | Water |
| `water_shallow` | `#5f9aa3` | Shallows, irrigation water |

### 2.2 Marrow (the signature)
| Token | Hex | Use |
|---|---|---|
| `marrow_core` | `#7ff0d8` | Marrow light, Wells, pattern cores, the Germ's nucleus |
| `marrow_gold` | `#ffd58a` | Rich and old marrow, Sovereign essence, Reconciliation |
| `marrow_deep` | `#1f6f6a` | Marrow in shadow, emissive falloff |

**Rule:** emission is reserved for marrow, fire and Sered threats. Nothing else glows. Players learn that light means life-force.

### 2.3 The Sere (threat)
| Token | Hex | Use |
|---|---|---|
| `sere_ash` | `#9a9590` | Sere land (desaturated) |
| `sere_violet` | `#7a6a8a` | Sered creature accents |
| `sere_glow` | `#c8b8ff` | Sered emission (cold, pale) |

### 2.4 Cultures
| Culture | Primary | Accent | Notes |
|---|---|---|---|
| Frontier and settlement | `timber`, `ochre` | `moss`, a cloth red `#a8452f` | Hand-made, warm |
| Tollen | `slate`, `#8a6a4a` (worked clay) | Copper `#b87333` | Low, wide, rounded |
| Calder | Limestone `#e8e0cc` | Royal blue `#2f4f8a`, gold leaf `#d4af37` | Vertical, symmetrical, ornate |
| Skarn | Basalt `#2e2a2a` | Forge orange `#ff7a2f` | Angular, monolithic |
| Wed | Lichen `#a8b88a` | Soft teal `#6fa8a0` | Grown, not built |
| Rusk | Hide `#b08a5a` | Sky blue `#7fb8e0` | Portable: tents, banners |

---

## 3. Environment

- **Terrain:** vertex-coloured by biome (the existing `world.gd` approach). Large, gentle forms with occasional "bone ridges", pale stone outcrops shaped like vertebrae that remind the player the land is a body.
- **Vegetation:** stylised low poly with chunky leaf clusters and two-tone gradients. Trees have clear silhouettes from 100 m and above. The existing CC0 nature kit stays as placeholder art until replacements are generated (Brakewood species first).
- **Water:** the existing animated-normals water stays. Irrigation channels use `water_shallow` with a gentle flow scroll. Moisture should *show* on soil (darker `soil_dark` on wet tiles).
- **Composition:** each point of interest has a **landmark silhouette** visible from the settlement (the Weir's stone wall, the Gnaw Warrens' broken cliffs, the Sallow Terraces' steps).
- **Atmosphere:** height fog tinted by time of day. Marrow motes (particles) near Wells and Sovereign lairs.

## 4. Creature design language

1. **Every creature is built from a different primitive vocabulary.** No shared generic template:
   - **Thistlehound:** lean, wedge-headed, spine ridge of thorn clusters. A forward-leaning silhouette, *triangles*.
   - **Mireback:** low, wide, plated back like a turtle-ox, a short heavy head. *Horizontal slabs*.
   - **Gnawling:** small, big-eared, hunched, oversized hands. *Circles*, expressive, almost cute but unsettling.
   - **Ossuant:** a colossal, bone-white skeletal frame packed with river-stones and silt, with a jaw like a sluice gate and weed hanging from its ribs. *Columns and arches*, an architectural monster.
2. **Readable at gameplay distance:** a unique silhouette at 30 m, and telegraph poses exaggerated by 20–30%.
3. **Marrow shows where the essence is:** each creature has a glowing *marrow node* (the Thistlehound's chest, the Mireback's plate seams, the Gnawling's throat, Ossuant's spine). It doubles as the weak point and the Unravel target.
4. **The Germ:** a translucent teal body (`marrow_core` with alpha) and a visible nucleus "eye". Grafted traits appear as **modular attached parts in the source creature's colours**, so the player's build is visible. Mantles are full model swaps with a liquid-morph transition.

## 5. Architecture

**The settlement's language: "built by hand, improved by knowledge."**
- **Stage 1 (survival):** lean-tos of branches and hide, stone-ring hearths, rope lashings.
- **Stage 2 (village):** timber frames on stone footings, thatched roofs with steep pitch, wattle infill.
- **Stage 3 (town, after technology):** sawn-plank cladding, shingle roofs, stone ground floors, glazed windows, chimneys. *Each technology visibly changes the building kit*: sawpit planks replace split logs, mortar replaces dry stone, and so on.
- **Construction stages are a modular kit:** stakes and string, then footing, then frame, then walls, then roof, then fit-out. Every building design uses the same stage pieces, so stages read consistently.
- Scaffolding, material piles at sites and workers' tools are part of the kit.

## 6. Material standards

- **No image textures by default.** One material per colour or part, named for what it is (`Bark`, `Timber`, `Thatch`, `Stone`, `Skin`, `Cloth`). Material names are also tint keys in defs.
- Roughness 0.6–0.9 for natural surfaces, metallic 0 except tools and armour. Emission only for the cases listed in §2.2.
- Allowed exceptions: water normal maps, and small gradient textures for terrain blending.
- Palette tokens in §2 are the starting colours. Every asset's palette is 6–12 colours.

## 7. Lighting

- Directional sun plus sky, ACES tonemapping (existing `daynight.gd`).
- **Golden hour warmth** on the settlement. **Cool teal ambient** in forests and at night, so marrow glows read strongly.
- Interiors and night scenes are lit by fire (`#ffb060`) and marrow, never by flat ambient.
- Boss arenas get authored lighting cues per phase (Ossuant: overcast, then storm-dark as the dam cracks, then a sun break when the river bursts).

## 8. UI direction

- **The field-journal look:** parchment `#efe4cc`, ink `#2b1c10`, marrow-teal accents. A hand-inked border style.
- **Diegetic first:** settlement information lives in the world (overlays, signs, the Steward's ledger book). Minimal HUD (health, marrow, contextual prompts, compass).
- **Typography:** a readable humanist serif for journal text, and a clean sans for prompts and numbers. Large sizes for TV and gamepad use.
- Button prompts adapt to the device (the existing `Inputs.label`).

## 9. Asset scale guidelines (1 unit = 1 metre)

| Asset | Size |
|---|---|
| Human citizen | 1.65–1.85 m |
| Tollen | 1.2–1.4 m (broad) |
| Wed | 1.7–1.9 m (slender) |
| Gnawling | 0.9–1.1 m |
| Thistlehound | 1.1 m shoulder, 2.0 m long |
| Mireback | 1.4 m shoulder, 3.0 m long |
| Ossuant | 9–11 m tall (boss), Mantle 4 m |
| The Germ (start) | 0.5 m, growing to about 1.2 m with grafts |
| Door | 2.1 × 1.0 m |
| Storey height | 2.6–3.0 m |
| Log item | 2.0 m × 0.3 m |
| Plank bundle | 1.8 × 0.4 × 0.3 m |
| Stone block | 0.5 m cube |
| Stockpile cell | 1.5 × 1.5 m |

## 10. Budgets (web target)

| Category | Triangles |
|---|---|
| Hero characters (Germ, key citizens) | 8k–15k |
| Background citizens | 3k–6k |
| Monsters | 4k–10k |
| Boss | ≤ 20k |
| Buildings (full stage) | 1.5k–6k |
| Scattered props (instanced) | < 500 |
| Item piles | < 300 |
