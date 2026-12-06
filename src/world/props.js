// ---------------------------------------------------------------------------
// Static prop / building models (Quaternius, CC0 — see CREDITS.md).
//
//   url       GLB under /public
//   height    world height the model is scaled to (base sits on the ground)
//   collider  'box' = solid oriented box from the model bounds (shrunk by
//             `inset`), false = walk-through decoration
//   occlude   true = the camera pulls in instead of clipping through it
//
// To add a prop: drop the GLB in public/models/village and add a line here.
// ---------------------------------------------------------------------------

const V = '/models/village/'

export const PROPS = {
  // Buildings
  inn: { url: V + 'inn.glb', height: 11, collider: 'box', inset: 0.82, occlude: true },
  blacksmith: { url: V + 'blacksmith.glb', height: 9.5, collider: 'box', inset: 0.8, occlude: true },
  house_a: { url: V + 'house_a.glb', height: 10, collider: 'box', inset: 0.82, occlude: true },
  house_b: { url: V + 'house_b.glb', height: 10.5, collider: 'box', inset: 0.82, occlude: true },
  house_stone: { url: V + 'house_stone.glb', height: 6.5, collider: 'box', inset: 0.85, occlude: true },
  stable: { url: V + 'stable.glb', height: 8, collider: 'box', inset: 0.8, occlude: true },
  belltower: { url: V + 'belltower.glb', height: 19, collider: 'box', inset: 0.8, occlude: true },
  sawmill: { url: V + 'sawmill.glb', height: 9, collider: 'box', inset: 0.8, occlude: true },
  // Market and yard
  market_stalls: { url: V + 'market_stalls.glb', height: 4.2, collider: false },
  market_stand: { url: V + 'market_stand.glb', height: 3.6, collider: 'box', inset: 0.7 },
  cart: { url: V + 'cart.glb', height: 2.6, collider: 'box', inset: 0.8 },
  fence: { url: V + 'fence.glb', height: 1.4, collider: 'box', inset: 1 },
  bonfire: { url: V + 'bonfire.glb', height: 1.3, collider: false },
  barrel: { url: V + 'barrel.glb', height: 1.3, collider: 'box', inset: 0.9 },
  crate: { url: V + 'crate.glb', height: 1.1, collider: 'box', inset: 0.95 },
  torch: { url: V + 'torch.glb', height: 2.4, collider: false },
}

export const PROP_URLS = [...new Set(Object.values(PROPS).map((p) => p.url))]
