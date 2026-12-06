import { useEffect, useMemo } from 'react'
import { useFrame, useThree } from '@react-three/fiber'
import * as THREE from 'three'
import { WORLD_HALF, WATER_LEVEL, getHeight, getBiome, seededRandom } from './worldgen'
import { shared } from './store'

// ---------------------------------------------------------------------------
// Dense anime grass. A single InstancedBufferGeometry of ~120k shader-drawn
// blades lives in a square patch that follows the player: each blade keeps its
// world position, and blades that fall outside the patch wrap to the far edge
// (see the `mod()` in the vertex shader). Terrain height and grass density are
// looked up from a baked R/G float texture, so the colour of the ground and the
// blades always agree.
// ---------------------------------------------------------------------------

const PATCH = 110          // patch edge length in world units
const PATCH_HALF = PATCH / 2
const BLADE_COUNT = 120000
const HMAP_RES = 512       // height/density texture resolution
const SEGMENTS = 5         // vertical segments per blade
const BASE_WIDTH = 0.12    // blade width at the ground
const EDGE_FADE_START = 40 // distance from player where blades start shrinking
const EDGE_FADE_END = 55   // ... and where they are fully gone
const PLAYER_PUSH_RADIUS = 1.6

// Soft, saturated Genshin-ish greens. THREE.Color converts the sRGB hex values
// into the linear values the shaders work with.
const U_COLORS = {
  uBaseColor: new THREE.Color('#2f6d22'),
  uTipColor: new THREE.Color('#b6e86a'),
  uPalALow: new THREE.Color('#5aa63a'),
  uPalAHigh: new THREE.Color('#c9ee7a'),
  uPalBLow: new THREE.Color('#3f8f2e'),
  uPalBHigh: new THREE.Color('#9fdc5a'),
}

const U_SUN_DIR = new THREE.Vector3(0.5, 0.8, -0.3).normalize()

// ---------------------------------------------------------------------------
// Blade geometry: five quad segments plus a zero-width apex, gently curved in
// +z. `uv.y` runs 0 (root) to 1 (tip); the shader uses it for wind and colour.
// ---------------------------------------------------------------------------
function makeBladeGeometry() {
  const positions = []
  const uvs = []
  const indices = []

  const curveAt = (t) => 0.2 * t * t
  const widthAt = (t) => 0.5 * BASE_WIDTH * Math.pow(1 - t, 0.7)

  for (let i = 0; i < SEGMENTS; i++) {
    const t = i / SEGMENTS
    const halfW = widthAt(t)
    const z = curveAt(t)
    positions.push(-halfW, t, z)
    positions.push(halfW, t, z)
    uvs.push(0, t)
    uvs.push(1, t)
  }
  // Apex
  positions.push(0, 1, curveAt(1))
  uvs.push(0.5, 1)

  for (let i = 0; i < SEGMENTS - 1; i++) {
    const a = i * 2
    const b = a + 1
    const c = a + 2
    const d = a + 3
    indices.push(a, b, c)
    indices.push(b, d, c)
  }
  const apex = SEGMENTS * 2
  indices.push(apex - 2, apex - 1, apex)

  const geo = new THREE.BufferGeometry()
  geo.setAttribute('position', new THREE.Float32BufferAttribute(positions, 3))
  geo.setAttribute('uv', new THREE.Float32BufferAttribute(uvs, 2))
  geo.setIndex(indices)
  return geo
}

// ---------------------------------------------------------------------------
// Bake the world heightmap + grass density into one RGBA float texture.
// R = terrain height, G = density (1 grass, 0.7 forest, 0 elsewhere).
// ---------------------------------------------------------------------------
function buildHeightMap(renderer) {
  const span = WORLD_HALF * 2
  const data = new Float32Array(HMAP_RES * HMAP_RES * 4)

  for (let j = 0; j < HMAP_RES; j++) {
    const z = -WORLD_HALF + ((j + 0.5) / HMAP_RES) * span
    for (let i = 0; i < HMAP_RES; i++) {
      const x = -WORLD_HALF + ((i + 0.5) / HMAP_RES) * span
      const h = getHeight(x, z)

      // Mirrors getBiome's early exits so we skip the expensive slope lookup.
      let density = 0
      if (h > WATER_LEVEL + 1.2 && h <= 115) {
        const biome = getBiome(x, z, h)
        density = biome === 'grass' ? 1 : biome === 'forest' ? 0.7 : 0
      }

      const k = (j * HMAP_RES + i) * 4
      data[k] = h
      data[k + 1] = density
      data[k + 2] = 0
      data[k + 3] = 1
    }
  }

  const tex = new THREE.DataTexture(
    data,
    HMAP_RES,
    HMAP_RES,
    THREE.RGBAFormat,
    THREE.FloatType,
  )
  // Linear filtering of float textures needs an extension on some GPUs.
  const linear = renderer.extensions.has('OES_texture_float_linear')
  const filter = linear ? THREE.LinearFilter : THREE.NearestFilter
  tex.magFilter = filter
  tex.minFilter = filter
  tex.wrapS = THREE.ClampToEdgeWrapping
  tex.wrapT = THREE.ClampToEdgeWrapping
  tex.generateMipmaps = false
  tex.needsUpdate = true
  return tex
}

const vertexShader = /* glsl */ `
  uniform vec2 uCenter;          // player xz, snapped to whole units
  uniform float uTime;
  uniform float uWorldHalf;
  uniform float uPatch;
  uniform sampler2D uHeightMap;
  uniform vec3 uPlayer;

  attribute vec2 aOffset;        // blade position inside the patch
  attribute float aRand;         // 0..1 per blade
  attribute float aHeight;       // 0.5..1.2 per blade
  attribute float aRot;          // yaw

  varying vec2 vUv;
  varying vec3 vWorldPos;
  varying vec3 vNormal;
  varying float vVariation;
  varying float vRand;

  #include <fog_pars_vertex>

  float hash11(float p) {
    p = fract(p * 0.1031);
    p *= p + 33.33;
    p *= p + p;
    return fract(p);
  }

  void main() {
    // Keep the blade at a fixed world position while the patch recentres around
    // the player. When a blade leaves the patch it wraps to the opposite edge.
    vec2 world = uCenter + mod(aOffset - uCenter + uPatch * 0.5, uPatch) - uPatch * 0.5;

    vec2 hmUv = clamp(world / (uWorldHalf * 2.0) + 0.5, vec2(0.0), vec2(1.0));
    vec4 hm = texture2D(uHeightMap, hmUv);
    float groundY = hm.r;
    float density = hm.g;

    float edgeFade = 1.0 - smoothstep(${EDGE_FADE_START.toFixed(1)}, ${EDGE_FADE_END.toFixed(1)}, distance(world, uCenter));
    float alive = step(aRand, density) * step(-0.9, groundY) * step(0.0001, edgeFade);

    // Interactive push: blades bend away from the player.
    vec2 toBlade = world - uPlayer.xz;
    float playerDist = length(toBlade);
    vec2 pushDir = playerDist > 0.0001 ? toBlade / playerDist : vec2(0.0, 1.0);
    float push = 1.0 - smoothstep(0.0, ${PLAYER_PUSH_RADIUS.toFixed(1)}, playerDist);
    push *= push;

    float c = cos(aRot);
    float s = sin(aRot);
    vec2 localXZ = vec2(c * position.x + s * position.z, -s * position.x + c * position.z);
    vec3 normal = normalize(vec3(-s * 0.9, 0.45, c * 0.9));

    float t = uv.y;
    float bladeH = aHeight * density * edgeFade;

    // Wind: a low rolling wave plus a faster flutter, mostly blowing +x.
    float phase = uTime * 1.7 + world.x * 0.15 + world.y * 0.1;
    float gust = sin(phase) * 0.25 + sin(phase * 2.3 + aRand * 6.2831) * 0.08;
    gust *= 0.75 + aRand * 0.6;
    vec2 windDir = normalize(vec2(1.0, 0.35));
    vec2 sway = windDir * gust * (t * t) * bladeH;

    // Player push + squash, also weighted to the tip so the root stays planted.
    sway += pushDir * push * (t * t) * bladeH * 1.1;
    float squash = 1.0 - push * 0.55 * t;

    vec3 wp;
    wp.x = world.x + localXZ.x + sway.x;
    wp.z = world.y + localXZ.y + sway.y;
    wp.y = groundY + 0.02 + t * bladeH * squash;

    // Collapsed blades become zero-area triangles at the ground.
    vec3 hidden = vec3(world.x, groundY, world.y);
    wp = mix(hidden, wp, alive);

    vUv = uv;
    vWorldPos = wp;
    vNormal = normal;
    vRand = aRand;
    // Large-scale palette drift so the field has soft colour patches.
    vVariation = clamp(
      0.5 + 0.32 * sin(world.x * 0.021 + world.y * 0.017)
          + 0.18 * hash11(aRand * 91.7 + world.x * 0.37),
      0.0, 1.0
    );

    vec4 mvPosition = viewMatrix * vec4(wp, 1.0);
    #include <fog_vertex>
    gl_Position = projectionMatrix * mvPosition;
  }
`

const fragmentShader = /* glsl */ `
  uniform vec3 uSunDir;
  uniform vec3 uBaseColor;
  uniform vec3 uTipColor;
  uniform vec3 uPalALow;
  uniform vec3 uPalAHigh;
  uniform vec3 uPalBLow;
  uniform vec3 uPalBHigh;

  varying vec2 vUv;
  varying vec3 vWorldPos;
  varying vec3 vNormal;
  varying float vVariation;
  varying float vRand;

  #include <fog_pars_fragment>

  void main() {
    float t = clamp(vUv.y, 0.0, 1.0);
    float sel = smoothstep(0.2, 0.85, vVariation);

    // Two palettes blended by the large-scale variation, each with its own
    // dark base and bright tip.
    vec3 low = mix(uPalALow, uPalBLow, sel);
    vec3 high = mix(uPalAHigh, uPalBHigh, sel);
    vec3 col = mix(low, high, smoothstep(0.05, 0.95, pow(t, 0.8)));

    // Rooted shadow at the base, sun-kissed tip.
    col = mix(uBaseColor, col, smoothstep(0.0, 0.3, t));
    col = mix(col, uTipColor, smoothstep(0.55, 1.0, t) * (0.3 + 0.25 * vRand));

    vec3 n = normalize(vNormal);
    if (!gl_FrontFacing) n = -n;

    // Wrap lighting: no harsh terminator, the whole field stays airy.
    float wrap = clamp((dot(n, uSunDir) + 0.65) / 1.65, 0.0, 1.0);
    col *= mix(0.72, 1.12, wrap);

    // Fake translucency — sunlight bleeding through the thin tip.
    float back = max(dot(-n, uSunDir), 0.0);
    col += uTipColor * back * pow(t, 2.0) * 0.3;

    // Soft sheen settling toward the tip.
    vec3 viewDir = normalize(cameraPosition - vWorldPos);
    vec3 halfDir = normalize(uSunDir + viewDir);
    float spec = pow(max(dot(n, halfDir), 0.0), 20.0) * (0.25 + 0.75 * t);
    col += vec3(0.85, 1.0, 0.7) * spec * 0.45;

    gl_FragColor = vec4(col, 1.0);

    #include <tonemapping_fragment>
    #include <colorspace_fragment>
    #include <fog_fragment>
  }
`

export default function Grass() {
  const gl = useThree((state) => state.gl)

  const heightMap = useMemo(() => buildHeightMap(gl), [gl])

  const geometry = useMemo(() => {
    const geo = new THREE.InstancedBufferGeometry()
    const blade = makeBladeGeometry()
    geo.index = blade.index
    geo.setAttribute('position', blade.getAttribute('position'))
    geo.setAttribute('uv', blade.getAttribute('uv'))
    blade.dispose()

    const rnd = seededRandom(0x6a55)
    const offsets = new Float32Array(BLADE_COUNT * 2)
    const randoms = new Float32Array(BLADE_COUNT)
    const heights = new Float32Array(BLADE_COUNT)
    const rotations = new Float32Array(BLADE_COUNT)

    for (let i = 0; i < BLADE_COUNT; i++) {
      // Square patch, slightly jittered so the grid does not read as rows.
      offsets[i * 2] = (rnd() * 2 - 1) * PATCH_HALF
      offsets[i * 2 + 1] = (rnd() * 2 - 1) * PATCH_HALF
      randoms[i] = rnd()
      heights[i] = 0.28 + rnd() * 0.42
      rotations[i] = rnd() * Math.PI * 2
    }

    geo.setAttribute('aOffset', new THREE.InstancedBufferAttribute(offsets, 2))
    geo.setAttribute('aRand', new THREE.InstancedBufferAttribute(randoms, 1))
    geo.setAttribute('aHeight', new THREE.InstancedBufferAttribute(heights, 1))
    geo.setAttribute('aRot', new THREE.InstancedBufferAttribute(rotations, 1))
    geo.instanceCount = BLADE_COUNT
    return geo
  }, [])

  const material = useMemo(() => {
    const uniforms = THREE.UniformsUtils.merge([THREE.UniformsLib.fog])
    uniforms.uCenter = { value: new THREE.Vector2() }
    uniforms.uTime = { value: 0 }
    uniforms.uHeightMap = { value: heightMap }
    uniforms.uWorldHalf = { value: WORLD_HALF }
    uniforms.uPatch = { value: PATCH }
    uniforms.uPlayer = { value: shared.playerPos.clone() }
    uniforms.uSunDir = { value: U_SUN_DIR.clone() }
    for (const [name, color] of Object.entries(U_COLORS)) {
      uniforms[name] = { value: color.clone() }
    }

    const mat = new THREE.ShaderMaterial({
      uniforms,
      vertexShader,
      fragmentShader,
      side: THREE.DoubleSide,
      fog: true,
    })
    return mat
  }, [heightMap])

  // The field follows the player but never casts or receives shadows.
  useFrame((state) => {
    const u = material.uniforms
    u.uTime.value = state.clock.elapsedTime
    u.uCenter.value.set(
      Math.round(shared.playerPos.x),
      Math.round(shared.playerPos.z),
    )
    u.uPlayer.value.copy(shared.playerPos)
  })

  useEffect(
    () => () => {
      geometry.dispose()
      material.dispose()
      heightMap.dispose()
    },
    [geometry, material, heightMap],
  )

  return (
    <mesh
      geometry={geometry}
      material={material}
      frustumCulled={false}
      castShadow={false}
      receiveShadow={false}
    />
  )
}
