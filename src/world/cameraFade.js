// ---------------------------------------------------------------------------
// Near-camera dither fade. Foliage within a few metres of the camera is
// dissolved with screen-space dithering, so sweeping the camera through a
// tree canopy or bush never fills the screen with dark leaves (this read as
// a brief "black screen" flash before). Cheap: one distance and a discard.
// ---------------------------------------------------------------------------

/**
 * start: fully dissolved inside this distance (metres)
 * end:   fully solid beyond it
 */
export function addCameraFade(material, { start = 1.0, end = 3.4 } = {}) {
  const FADE_START = start
  const FADE_END = end
  if (material.userData.cameraFade) return material
  material.userData.cameraFade = true
  const prev = material.onBeforeCompile
  material.onBeforeCompile = (shader, renderer) => {
    prev?.call(material, shader, renderer)
    shader.vertexShader = shader.vertexShader
      .replace('#include <common>', '#include <common>\nvarying vec3 vFadeWorld;')
      .replace(
        '#include <project_vertex>',
        `#include <project_vertex>
#ifdef USE_INSTANCING
  vFadeWorld = (modelMatrix * instanceMatrix * vec4(transformed, 1.0)).xyz;
#else
  vFadeWorld = (modelMatrix * vec4(transformed, 1.0)).xyz;
#endif`,
      )
    shader.fragmentShader = shader.fragmentShader
      .replace('#include <common>', '#include <common>\nvarying vec3 vFadeWorld;')
      .replace(
        '#include <clipping_planes_fragment>',
        `#include <clipping_planes_fragment>
  {
    float camD = distance(vFadeWorld, cameraPosition);
    if (camD < ${FADE_END.toFixed(2)}) {
      float k = clamp((camD - ${FADE_START.toFixed(2)}) / ${(FADE_END - FADE_START).toFixed(2)}, 0.0, 1.0);
      float n = fract(52.9829189 * fract(dot(gl_FragCoord.xy, vec2(0.06711056, 0.00583715))));
      if (n > k) discard;
    }
  }`,
      )
  }
  const prevKey = material.customProgramCacheKey?.bind(material)
  material.customProgramCacheKey = () => `${prevKey ? prevKey() : ''}|camfade${start}-${end}`
  material.needsUpdate = true
  return material
}
