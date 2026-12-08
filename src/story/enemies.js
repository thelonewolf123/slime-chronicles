// ---------------------------------------------------------------------------
// Enemy types. Add a monster by adding an entry; quests spawn it by key.
//
//   hp, damage, speed      combat stats (elemental `weakness` takes 2x damage)
//   radius                 body radius for hits and separation
//   attackRange/aggroRange melee reach and the distance it notices you from
//   hpBarY                 height of the floating HP bar
//   boss                   shows the big boss bar instead of a floating one
//   slam                   periodic ground slam with a telegraph ring
//   resist                 { element: multiplier } e.g. { water: 0.25 } (0 = immune)
//   loot                   { timber, stone, glimmer } added to the kingdom on death
//                          (Haru devours the essence and re-forms it as material)
//   clips                  optional { attack: [...], run: [...] } animation names
//   model                  { url, height, tint } for CreatureModel
//                          tint: { material: '#hex' multiply | '=#hex' replace }
// ---------------------------------------------------------------------------

const C = '/models/characters/'

export const ENEMIES = {
  mossback: {
    name: 'Mossback Boar', hp: 50, damage: 8, speed: 5, weakness: 'fire', color: '#6f8f3a',
    radius: 1.2, attackRange: 2, aggroRange: 18, hpBarY: 2.35, loot: { timber: 2, stone: 2 },
    model: { url: C + 'mossback.glb', height: 2.1, tint: { Dino_Main: '#6f9a4a', Dino_Secondary: '#d1bf86' } },
  },
  thornwolf: {
    name: 'Thornwolf', hp: 70, damage: 12, speed: 8, weakness: 'fire', color: '#4b3b5c',
    radius: 1.1, attackRange: 2, aggroRange: 18, hpBarY: 2.15, loot: { stone: 3, glimmer: 1 },
    clips: { run: ['Gallop', 'Run'] },
    model: { url: C + 'thornwolf.glb', height: 1.55, tint: { Main: '#4b5068', Main_Light: '#a7b0c4' } },
  },
  warden: {
    name: 'Hollow Stone Warden', hp: 1800, damage: 30, speed: 3.5, weakness: 'water', color: '#7a7f8c',
    radius: 3, attackRange: 4.5, aggroRange: 40, hpBarY: 8.6, boss: true, slam: true, loot: { stone: 60 },
    model: { url: C + 'warden.glb', height: 8.2, tint: { 'Atlas.001': '=#9fa4a6' } },
  },
  rootmaw: {
    name: 'Rootmaw, the Grove Devourer', hp: 1100, damage: 22, speed: 5.5, weakness: 'fire', color: '#5a3a26',
    radius: 2.4, attackRange: 3.6, aggroRange: 34, hpBarY: 5, boss: true, slam: true, loot: { timber: 60 },
    model: { url: C + 'mossback.glb', height: 4.6, tint: { Dino_Main: '#6b4a2e', Dino_Secondary: '#c9a25a' } },
  },

  // --- Chapter 3: the Greyfells ---------------------------------------------
  frostfang: {
    name: 'Frostfang', hp: 85, damage: 13, speed: 9, weakness: 'fire', resist: { water: 0.5 }, color: '#c9d4e0',
    radius: 1.1, attackRange: 2, aggroRange: 22, hpBarY: 2.2, loot: { stone: 3, glimmer: 1 },
    clips: { run: ['Gallop', 'Run'] },
    model: { url: C + 'thornwolf.glb', height: 1.6, tint: { Main: '#c9d2dc', Main_Light: '#f1f4f7' } },
  },
  gloamfang: {
    name: 'Gloamfang, Tally of the Fells', hp: 1500, damage: 24, speed: 9.5, weakness: 'earth', resist: { water: 0.5 }, color: '#3b3450',
    radius: 2.2, attackRange: 3.4, aggroRange: 40, hpBarY: 4.6, boss: true, slam: true, loot: { glimmer: 40 },
    clips: { run: ['Gallop', 'Run'] },
    model: { url: C + 'thornwolf.glb', height: 4.2, tint: { Main: '#2c2740', Main_Light: '#6f6890' } },
  },

  // --- Chapter 4: the Cinderfen ---------------------------------------------
  shellback: {
    name: 'Shellback', hp: 120, damage: 14, speed: 3.6, weakness: 'earth', resist: { water: 0.25, fire: 0.25 }, color: '#7d8088',
    radius: 1.4, attackRange: 2.2, aggroRange: 16, hpBarY: 2.6, loot: { stone: 6 },
    model: { url: C + 'mossback.glb', height: 2.3, tint: { Dino_Main: '#6d7078', Dino_Secondary: '#a7a39a' } },
  },
  ashSentinel: {
    name: 'Ash Sentinel', hp: 220, damage: 18, speed: 3.2, weakness: 'water', resist: { fire: 0 }, color: '#3a3532',
    radius: 1.5, attackRange: 2.8, aggroRange: 20, hpBarY: 3.8, loot: { stone: 8, glimmer: 2 },
    model: { url: C + 'warden.glb', height: 3.4, tint: { 'Atlas.001': '=#4a4440' } },
  },
  vesper: {
    name: 'Vesper, Last Mage of Velmoor', hp: 1300, damage: 20, speed: 5, weakness: 'water', resist: { fire: 0.2 }, color: '#6a5f70',
    radius: 1.3, attackRange: 2.6, aggroRange: 36, hpBarY: 3, boss: true, slam: true, loot: { glimmer: 60 },
    clips: { attack: ['Staff_Attack', 'Spell1'], run: ['Run'] },
    model: { url: C + 'bram.glb', height: 2.4, tint: { Wizard_Texture: '#e0c2d0' } },
  },

  // --- Chapter 5: the Hollow Crown ------------------------------------------
  hollowed: {
    name: 'Hollowed Courtier', hp: 90, damage: 15, speed: 5.5, weakness: 'water', color: '#8a8794',
    radius: 1, attackRange: 2, aggroRange: 24, hpBarY: 2.2, loot: { glimmer: 2 },
    clips: { attack: ['Sword_Slash', 'Punch_Right'], run: ['Run'] },
    model: {
      url: C + 'lyra.glb', height: 1.8,
      tint: { Hair_Brown: '=#5b5866', LightGreen: '=#3d3a46', Green: '=#2b2933', Brown_02: '=#1f1d24', Skin: '#9c97a8', Gold: '=#8a7a4a' },
    },
  },
  hollowKing: {
    name: 'Auden, the Hollow King', hp: 2600, damage: 34, speed: 4, weakness: 'water', color: '#2a2530',
    radius: 3.2, attackRange: 4.8, aggroRange: 44, hpBarY: 9.8, boss: true, slam: true,
    model: { url: C + 'warden.glb', height: 9.4, tint: { 'Atlas.001': '=#2a2530' } },
  },
}
