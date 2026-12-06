import { create } from 'zustand'
import { Vector3 } from 'three'

// World constants shared by every module
export const BLOCK = 42        // size of one city block (3 road tiles long)
export const ROAD = 14         // road width between blocks
export const GRID = 16         // blocks per side  -> world ~ 864 units wide
export const CELL = BLOCK + ROAD
export const HALF_WORLD = (GRID * CELL) / 2

// Reactive game state (drives UI + which entity the player controls)
export const useGame = create((set) => ({
  mode: 'foot',          // 'foot' | 'car'
  carId: null,           // id of the car being driven
  speed: 0,              // km/h for HUD
  wanted: 0,             // 0..5 stars
  message: '',           // transient HUD message
  enterCar: (id) => set((s) => ({ mode: 'car', carId: id, wanted: Math.min(5, s.wanted + 1), message: 'Car stolen!' })),
  exitCar: () => set({ mode: 'foot', carId: null, speed: 0 }),
  setSpeed: (speed) => set({ speed }),
  setMessage: (message) => set({ message }),
}))

// Mutable, non-reactive shared data (read/written every frame)
export const shared = {
  playerPos: new Vector3(0, 2, 0),   // on-foot player position
  followPos: new Vector3(0, 2, 0),   // what the camera follows
  followYaw: 0,                       // heading of followed entity (radians)
  cars: new Map(),                    // id -> RapierRigidBody (registered by Cars)
}

// Dev-only handle for debugging in the browser console
if (import.meta.env.DEV) window.__game = { shared, useGame }
