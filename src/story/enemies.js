// ---------------------------------------------------------------------------
// Enemy types. Add a monster by adding an entry; quests spawn it by key.
//
//   hp, damage, speed      combat stats (elemental `weakness` takes 2x damage)
//   radius                 body radius for hits and separation
//   attackRange/aggroRange melee reach and the distance it notices you from
//   hpBarY                 height of the floating HP bar
//   boss                   shows the big boss bar instead of a floating one
//   slam                   periodic ground slam with a telegraph ring
//   model                  { url, height, tint } for CreatureModel
//                          tint: { material: '#hex' multiply | '=#hex' replace }
// ---------------------------------------------------------------------------

const C = '/models/characters/'

export const ENEMIES = {
  mossback: {
    name: 'Mossback Boar', hp: 50, damage: 8, speed: 5, weakness: 'fire', color: '#6f8f3a',
    radius: 1.2, attackRange: 2, aggroRange: 18, hpBarY: 2.35,
    model: { url: C + 'mossback.glb', height: 2.1, tint: { Dino_Main: '#6f9a4a', Dino_Secondary: '#d1bf86' } },
  },
  thornwolf: {
    name: 'Thornwolf', hp: 70, damage: 12, speed: 8, weakness: 'fire', color: '#4b3b5c',
    radius: 1.1, attackRange: 2, aggroRange: 18, hpBarY: 2.15,
    model: { url: C + 'thornwolf.glb', height: 1.55, tint: { Main: '#4b5068', Main_Light: '#a7b0c4' } },
  },
  warden: {
    name: 'Hollow Stone Warden', hp: 1800, damage: 30, speed: 3.5, weakness: 'water', color: '#7a7f8c',
    radius: 3, attackRange: 4.5, aggroRange: 40, hpBarY: 8.6, boss: true, slam: true,
    model: { url: C + 'warden.glb', height: 8.2, tint: { 'Atlas.001': '=#9fa4a6' } },
  },
  rootmaw: {
    name: 'Rootmaw, the Grove Devourer', hp: 1100, damage: 22, speed: 5.5, weakness: 'fire', color: '#5a3a26',
    radius: 2.4, attackRange: 3.6, aggroRange: 34, hpBarY: 5, boss: true, slam: true,
    model: { url: C + 'mossback.glb', height: 4.6, tint: { Dino_Main: '#6b4a2e', Dino_Secondary: '#c9a25a' } },
  },
}
