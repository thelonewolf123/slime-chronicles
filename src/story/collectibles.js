import { placePos } from '../world/places.js'

// ---------------------------------------------------------------------------
// Devourable pickups. A `devour` quest targets one of these keys.
//
//   name     shown in "[F] Devour ..."
//   look     'moss' (glowing mushroom clump) or 'crystal' (floating gem)
//   color    glow colour
//   spots    [x, z][] world positions
//   hint     place the quest marker points at when there's no nearest spot
//   cluster  true = spots sit close together around `hint`, so the marker
//            points at that area until you are within 40 units of one.
//            Leave it off for pickups spread along a route (the marker
//            always points at the nearest uneaten one).
//
// Trees and rocks are kept clear of every spot (Nature.jsx), so a pickup is
// never hidden inside a trunk.
//
// Pickups only glow via emissive + bloom: no point lights, so eating one
// never changes the scene's light count (which would recompile every shader).
// ---------------------------------------------------------------------------

const TAU = Math.PI * 2

/** n spots scattered in a ring around a place. */
function ring(place, n, r0, r1, phase = 0) {
  const [cx, cz] = placePos(place)
  return Array.from({ length: n }, (_, i) => {
    const a = (i / n) * TAU + phase
    const r = r0 + ((i * 0.6180339887) % 1) * (r1 - r0)
    return [cx + Math.cos(a) * r, cz + Math.sin(a) * r]
  })
}

export const COLLECTIBLES = {
  glowmoss: {
    name: 'Glowmoss',
    look: 'moss',
    color: '#7dffb0',
    spots: ring('pond', 7, 15, 20, 0.55),
    hint: 'pond',
    cluster: true,
  },
  windcrystal: {
    name: 'Wind Crystal',
    look: 'crystal',
    color: '#9fffe0',
    spots: [[10, -270], [-90, -300], [-170, -345]],
    hint: 'trailhead',
  },
  amberroot: {
    name: 'Amberroot',
    look: 'crystal',
    color: '#ffb35c',
    spots: [[-210, 165], [-282, 169], [-218, 123]],
    hint: 'timberhold',
  },
}
