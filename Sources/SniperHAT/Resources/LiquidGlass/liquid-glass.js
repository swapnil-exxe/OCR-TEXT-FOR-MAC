import * as THREE from './vendor/three.module.js';

/**
 * SniperHAT Refractive Liquid Glass Renderer (WebGL2 + Three.js)
 *
 * Supports up to MAX_GLASS_SHAPES (12) `[data-glass]` elements (or explicit
 * `shapes` descriptors passed via `set({ shapes })`). Additional elements beyond
 * 12 are ignored predictably so uniform arrays stay fixed-size.
 */
export const MAX_GLASS_SHAPES = 12;

const DEFAULTS = {
  rimWidth: 38,
  bend: 1.4,
  dispersion: 0.22,
  zoom: 1.06,
  highlight: 0.9,
  theme: 'dark', // 'dark' | 'light'
  backgroundImage: null, // optional image URL (cover-scaled)
  lightAngle: 0.78, // radians
  shapes: null // optional explicit [{ x, y, width, height, radius }] in host CSS px
};

const VERTEX_SHADER = /* glsl */ `
  varying vec2 vUv;
  void main() {
    vUv = uv;
    gl_Position = vec4(position.xy, 0.0, 1.0);
  }
`;

const FRAGMENT_SHADER = /* glsl */ `
  precision highp float;

  #define MAX_SHAPES 12

  uniform vec2 uResolution;
  uniform float uDpr;
  uniform float uTime;
  uniform float uIsDark;
  uniform float uHasBgTex;
  uniform sampler2D uBgTex;
  uniform vec2 uBgTexSize;

  uniform float uRimWidth;
  uniform float uBend;
  uniform float uDispersion;
  uniform float uZoom;
  uniform float uHighlight;
  uniform vec2 uLightDir;

  uniform int uShapeCount;
  // xy = center in physical px (top-left origin), zw = half-size in physical px
  uniform vec4 uShapeRects[MAX_SHAPES];
  // x = corner radius in physical px
  uniform vec4 uShapeParams[MAX_SHAPES];

  varying vec2 vUv;

  float sdRoundedBox(vec2 p, vec2 b, float r) {
    float cr = min(r, min(b.x, b.y));
    vec2 q = abs(p) - b + vec2(cr);
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - cr;
  }

  vec3 sampleBackground(vec2 px) {
    vec2 uv = clamp(px / uResolution, 0.0, 1.0);

    if (uHasBgTex > 0.5) {
      float canvasAspect = uResolution.x / max(uResolution.y, 1.0);
      float imgAspect = uBgTexSize.x / max(uBgTexSize.y, 1.0);
      vec2 coverUv = uv;
      if (canvasAspect > imgAspect) {
        float scale = imgAspect / canvasAspect;
        coverUv.y = (uv.y - 0.5) * scale + 0.5;
      } else {
        float scale = canvasAspect / imgAspect;
        coverUv.x = (uv.x - 0.5) * scale + 0.5;
      }
      coverUv.y = 1.0 - coverUv.y;
      return texture2D(uBgTex, clamp(coverUv, 0.0, 1.0)).rgb;
    }

    // Restrained, tasteful SniperHAT soft-color field (dark & light modes)
    float t = uTime * 0.18;
    vec2 p = uv * 2.0 - 1.0;
    p.x *= uResolution.x / max(uResolution.y, 1.0);

    float w1 = sin(p.x * 1.4 + t) * cos(p.y * 1.2 - t * 0.7);
    float w2 = cos((p.x + p.y) * 1.1 - t * 0.6);
    float radial = smoothstep(1.6, 0.0, length(p - vec2(0.35 * sin(t), -0.25 * cos(t * 0.8))));

    if (uIsDark > 0.5) {
      vec3 base = vec3(0.085, 0.095, 0.125);
      vec3 slate = vec3(0.11, 0.145, 0.21);
      vec3 cyan = vec3(0.08, 0.34, 0.48);
      vec3 indigo = vec3(0.16, 0.20, 0.42);
      vec3 col = mix(base, slate, 0.5 + 0.5 * w1);
      col = mix(col, indigo, 0.35 * (0.5 + 0.5 * w2));
      col += cyan * 0.28 * radial;
      return col;
    } else {
      vec3 base = vec3(0.92, 0.94, 0.97);
      vec3 mist = vec3(0.85, 0.90, 0.97);
      vec3 sky = vec3(0.72, 0.86, 0.98);
      vec3 periwinkle = vec3(0.80, 0.83, 0.96);
      vec3 col = mix(base, mist, 0.5 + 0.5 * w1);
      col = mix(col, periwinkle, 0.35 * (0.5 + 0.5 * w2));
      col = mix(col, sky, 0.32 * radial);
      return col;
    }
  }

  float sceneShapeSDF(int idx, vec2 px, float extraRadius) {
    vec4 rect = uShapeRects[idx];
    float r = uShapeParams[idx].x + extraRadius;
    return sdRoundedBox(px - rect.xy, rect.zw, r);
  }

  void main() {
    // Top-left pixel coordinates
    vec2 px = vec2(vUv.x * uResolution.x, (1.0 - vUv.y) * uResolution.y);
    vec3 bg = sampleBackground(px);

    // Find nearest glass shape
    float minD = 1e6;
    int hitIdx = -1;
    for (int i = 0; i < MAX_SHAPES; i++) {
      if (i >= uShapeCount) break;
      float d = sceneShapeSDF(i, px, 0.0);
      if (d < minD) {
        minD = d;
        hitIdx = i;
      }
    }

    // Soft drop shadow just below each glass shape
    float shadowAccum = 0.0;
    for (int i = 0; i < MAX_SHAPES; i++) {
      if (i >= uShapeCount) break;
      vec2 shadowPx = px - vec2(0.0, 5.0 * uDpr);
      float sd = sceneShapeSDF(i, shadowPx, 2.0 * uDpr);
      float sh = 1.0 - smoothstep(-2.0 * uDpr, 14.0 * uDpr, sd);
      shadowAccum = max(shadowAccum, sh);
    }

    vec3 outCol = bg * (1.0 - shadowAccum * (uIsDark > 0.5 ? 0.28 : 0.09));

    if (hitIdx >= 0 && minD < 1.5) {
      vec4 rect = uShapeRects[hitIdx];
      vec2 centre = rect.xy;
      vec2 localPos = px - centre;

      float rimPx = max(uRimWidth * uDpr, 1.0);
      float distanceInsideEdge = max(-minD, 0.0);
      float t = clamp(distanceInsideEdge / rimPx, 0.0, 1.0);
      float m = 1.0 - sqrt(max(1.0 - (1.0 - t) * (1.0 - t), 0.0));

      // Finite-difference normal using a slightly rounder shape for smooth corner flow
      float eps = 1.5 * uDpr;
      float roundExtra = 6.0 * uDpr;
      float dx = sceneShapeSDF(hitIdx, px + vec2(eps, 0.0), roundExtra) -
                 sceneShapeSDF(hitIdx, px - vec2(eps, 0.0), roundExtra);
      float dy = sceneShapeSDF(hitIdx, px + vec2(0.0, eps), roundExtra) -
                 sceneShapeSDF(hitIdx, px - vec2(0.0, eps), roundExtra);
      vec2 n = normalize(vec2(dx, dy) + vec2(1e-5));

      float bendPx = rimPx * uBend;
      vec2 baseSample = (centre + localPos / max(uZoom, 1.0));
      vec2 offsetVec = -n * m * bendPx;

      float rCol = sampleBackground(baseSample + offsetVec * (1.0 - uDispersion)).r;
      float gCol = sampleBackground(baseSample + offsetVec * 1.0).g;
      float bCol = sampleBackground(baseSample + offsetVec * (1.0 + uDispersion)).b;
      vec3 refracted = vec3(rCol, gCol, bCol);

      // Tame overly bright areas inside the glass so foreground text stays readable
      refracted -= max(refracted - 0.58, 0.0) * 0.7;

      // Edge highlight facing light direction + subtler opposite edge highlight
      float edgeMask = 1.0 - smoothstep(0.0, 4.5 * uDpr, distanceInsideEdge);
      float primarySpec = pow(max(dot(n, uLightDir), 0.0), 5.0);
      float oppositeSpec = pow(max(dot(n, -uLightDir), 0.0), 5.0) * 0.35;
      float spec = (primarySpec + oppositeSpec) * edgeMask * uHighlight;

      vec3 glassTint = uIsDark > 0.5 ? vec3(0.95, 0.98, 1.0) : vec3(1.0, 1.0, 1.0);
      refracted += glassTint * spec * (uIsDark > 0.5 ? 0.32 : 0.42);

      // Subtle interior surface veil for crisp readability
      if (uIsDark > 0.5) {
        refracted = mix(refracted, vec3(0.10, 0.12, 0.16), 0.18);
      } else {
        refracted = mix(refracted, vec3(0.98, 0.99, 1.0), 0.22);
      }

      // ~1px anti-aliased edge blend
      float alpha = 1.0 - smoothstep(-1.0, 1.0, minD);
      outCol = mix(outCol, refracted, alpha);
    }

    gl_FragColor = vec4(outCol, 1.0);
  }
`;

function resolveRadiusPx(radiusStr, width, height) {
  if (!radiusStr) return 12;
  const trimmed = String(radiusStr).trim().split(' ')[0];
  if (trimmed.endsWith('%')) {
    const pct = parseFloat(trimmed) || 0;
    return (pct / 100) * Math.min(width, height);
  }
  return parseFloat(trimmed) || 0;
}

export function createLiquidGlass(host, initialOptions = {}) {
  if (!host) {
    throw new Error('createLiquidGlass requires a valid host element.');
  }

  let options = { ...DEFAULTS, ...initialOptions };
  let destroyed = false;
  let isVisible = true;
  let isPageVisible = !document.hidden;
  let rafId = null;
  let needsStaticRender = true;
  let reducedMotion = window.matchMedia?.('(prefers-reduced-motion: reduce)')?.matches ?? false;

  const hostStyle = getComputedStyle(host);
  if (hostStyle.position === 'static') {
    host.style.position = 'relative';
  }

  const canvas = document.createElement('canvas');
  canvas.setAttribute('aria-hidden', 'true');
  Object.assign(canvas.style, {
    position: 'absolute',
    inset: '0',
    width: '100%',
    height: '100%',
    pointerEvents: 'none',
    zIndex: '0',
    display: 'block'
  });
  host.prepend(canvas);

  let gl = null;
  try {
    gl = canvas.getContext('webgl2', {
      alpha: true,
      antialias: false,
      depth: false,
      stencil: false,
      powerPreference: 'low-power'
    });
  } catch {
    gl = null;
  }

  const fallbackElements = new Set();

  function applyFallbackStyles(enable) {
    const targets = Array.from(host.querySelectorAll('[data-glass]')).slice(0, MAX_GLASS_SHAPES);
    const supportsBackdrop = typeof CSS !== 'undefined' &&
      (CSS.supports('backdrop-filter', 'blur(18px)') || CSS.supports('-webkit-backdrop-filter', 'blur(18px)'));

    for (const el of targets) {
      if (enable) {
        fallbackElements.add(el);
        if (supportsBackdrop) {
          el.style.background = 'rgba(255, 255, 255, 0.08)';
          el.style.backdropFilter = 'blur(18px) saturate(1.6)';
          el.style.webkitBackdropFilter = 'blur(18px) saturate(1.6)';
        } else {
          el.style.background = options.theme === 'light'
            ? 'rgba(255, 255, 255, 0.82)'
            : 'rgba(28, 32, 42, 0.84)';
        }
        el.style.boxShadow = 'inset 0 0 0 1px rgba(255, 255, 255, 0.16)';
      } else {
        el.style.background = 'transparent';
        el.style.backdropFilter = '';
        el.style.webkitBackdropFilter = '';
        el.style.boxShadow = '';
      }
    }
  }

  if (!gl) {
    canvas.remove();
    applyFallbackStyles(true);
    return {
      set(next = {}) {
        options = { ...options, ...next };
        applyFallbackStyles(true);
      },
      refresh() {
        applyFallbackStyles(true);
      },
      destroy() {
        for (const el of fallbackElements) {
          el.style.background = '';
          el.style.backdropFilter = '';
          el.style.webkitBackdropFilter = '';
          el.style.boxShadow = '';
        }
        fallbackElements.clear();
      }
    };
  }

  const renderer = new THREE.WebGLRenderer({
    canvas,
    context: gl,
    alpha: true,
    antialias: false,
    powerPreference: 'low-power'
  });
  renderer.setClearColor(0x000000, 0);

  const scene = new THREE.Scene();
  const camera = new THREE.OrthographicCamera(-1, 1, 1, -1, 0, 1);

  const rectUniforms = Array.from({ length: MAX_GLASS_SHAPES }, () => new THREE.Vector4());
  const paramUniforms = Array.from({ length: MAX_GLASS_SHAPES }, () => new THREE.Vector4());

  const uniforms = {
    uResolution: { value: new THREE.Vector2(1, 1) },
    uDpr: { value: 1 },
    uTime: { value: 0 },
    uIsDark: { value: options.theme === 'light' ? 0 : 1 },
    uHasBgTex: { value: 0 },
    uBgTex: { value: null },
    uBgTexSize: { value: new THREE.Vector2(1, 1) },
    uRimWidth: { value: options.rimWidth },
    uBend: { value: options.bend },
    uDispersion: { value: options.dispersion },
    uZoom: { value: options.zoom },
    uHighlight: { value: options.highlight },
    uLightDir: { value: new THREE.Vector2(Math.cos(options.lightAngle), Math.sin(options.lightAngle)) },
    uShapeCount: { value: 0 },
    uShapeRects: { value: rectUniforms },
    uShapeParams: { value: paramUniforms }
  };

  const geometry = new THREE.PlaneGeometry(2, 2);
  const material = new THREE.ShaderMaterial({
    vertexShader: VERTEX_SHADER,
    fragmentShader: FRAGMENT_SHADER,
    uniforms,
    depthTest: false,
    depthWrite: false
  });

  const quad = new THREE.Mesh(geometry, material);
  scene.add(quad);

  let loadedBgTexture = null;
  let currentBgUrl = null;

  function loadBackgroundImage(url) {
    if (url === currentBgUrl) return;
    currentBgUrl = url;
    if (loadedBgTexture) {
      loadedBgTexture.dispose();
      loadedBgTexture = null;
    }
    if (!url) {
      uniforms.uHasBgTex.value = 0;
      uniforms.uBgTex.value = null;
      needsStaticRender = true;
      return;
    }
    const loader = new THREE.TextureLoader();
    loader.load(url, (tex) => {
      if (destroyed || currentBgUrl !== url) {
        tex.dispose();
        return;
      }
      tex.minFilter = THREE.LinearFilter;
      tex.magFilter = THREE.LinearFilter;
      loadedBgTexture = tex;
      uniforms.uBgTex.value = tex;
      uniforms.uBgTexSize.value.set(tex.image?.width || 1, tex.image?.height || 1);
      uniforms.uHasBgTex.value = 1;
      needsStaticRender = true;
      scheduleRender();
    });
  }

  function updateSizeAndGeometry() {
    if (destroyed) return;
    const hostRect = host.getBoundingClientRect();
    const dpr = Math.min(window.devicePixelRatio || 1, 1.5);
    const width = Math.max(1, Math.round(hostRect.width));
    const height = Math.max(1, Math.round(hostRect.height));

    renderer.setPixelRatio(dpr);
    renderer.setSize(width, height, false);
    uniforms.uDpr.value = dpr;
    uniforms.uResolution.value.set(width * dpr, height * dpr);

    let count = 0;
    if (Array.isArray(options.shapes)) {
      count = Math.min(options.shapes.length, MAX_GLASS_SHAPES);
      for (let i = 0; i < count; i++) {
        const s = options.shapes[i];
        const cx = (s.x + s.width * 0.5) * dpr;
        const cy = (s.y + s.height * 0.5) * dpr;
        rectUniforms[i].set(cx, cy, s.width * 0.5 * dpr, s.height * 0.5 * dpr);
        paramUniforms[i].set((s.radius ?? 12) * dpr, 0, 0, 0);
      }
    } else {
      const domEls = Array.from(host.querySelectorAll('[data-glass]')).slice(0, MAX_GLASS_SHAPES);
      count = domEls.length;
      for (let i = 0; i < count; i++) {
        const el = domEls[i];
        el.style.background = 'transparent';
        const r = el.getBoundingClientRect();
        const cs = getComputedStyle(el);
        const radiusPx = resolveRadiusPx(cs.borderTopLeftRadius, r.width, r.height);
        const cx = (r.left - hostRect.left + r.width * 0.5) * dpr;
        const cy = (r.top - hostRect.top + r.height * 0.5) * dpr;
        rectUniforms[i].set(cx, cy, r.width * 0.5 * dpr, r.height * 0.5 * dpr);
        paramUniforms[i].set(radiusPx * dpr, 0, 0, 0);
      }
    }

    uniforms.uShapeCount.value = count;
    needsStaticRender = true;
  }

  function applyOptions() {
    uniforms.uRimWidth.value = options.rimWidth;
    uniforms.uBend.value = options.bend;
    uniforms.uDispersion.value = options.dispersion;
    uniforms.uZoom.value = options.zoom;
    uniforms.uHighlight.value = options.highlight;
    uniforms.uIsDark.value = options.theme === 'light' ? 0 : 1;
    uniforms.uLightDir.value.set(Math.cos(options.lightAngle), Math.sin(options.lightAngle));
    loadBackgroundImage(options.backgroundImage);
    needsStaticRender = true;
  }

  const startTime = performance.now();

  function renderFrame(now) {
    rafId = null;
    if (destroyed || !isVisible || !isPageVisible) return;

    const isStatic = reducedMotion || Boolean(options.backgroundImage);
    if (!isStatic) {
      uniforms.uTime.value = (now - startTime) * 0.001;
    }

    renderer.render(scene, camera);

    if (!isStatic) {
      rafId = requestAnimationFrame(renderFrame);
    } else {
      needsStaticRender = false;
    }
  }

  function scheduleRender() {
    if (destroyed || !isVisible || !isPageVisible) return;
    const isStatic = reducedMotion || Boolean(options.backgroundImage);
    if (isStatic && !needsStaticRender) return;
    if (rafId == null) {
      rafId = requestAnimationFrame(renderFrame);
    }
  }

  function stopLoop() {
    if (rafId != null) {
      cancelAnimationFrame(rafId);
      rafId = null;
    }
  }

  // Observers & listeners
  const resizeObserver = new ResizeObserver(() => {
    updateSizeAndGeometry();
    scheduleRender();
  });
  resizeObserver.observe(host);

  const mutationObserver = new MutationObserver(() => {
    updateSizeAndGeometry();
    scheduleRender();
  });
  mutationObserver.observe(host, { childList: true, subtree: true, attributes: true, attributeFilter: ['data-glass', 'style', 'class'] });

  const intersectionObserver = new IntersectionObserver((entries) => {
    isVisible = entries.some((e) => e.isIntersecting);
    if (isVisible) {
      needsStaticRender = true;
      scheduleRender();
    } else {
      stopLoop();
    }
  }, { threshold: 0.01 });
  intersectionObserver.observe(host);

  const onVisibilityChange = () => {
    isPageVisible = !document.hidden;
    if (isPageVisible) {
      needsStaticRender = true;
      scheduleRender();
    } else {
      stopLoop();
    }
  };
  document.addEventListener('visibilitychange', onVisibilityChange);

  const onScroll = () => {
    updateSizeAndGeometry();
    scheduleRender();
  };
  window.addEventListener('scroll', onScroll, { passive: true, capture: true });

  const motionQuery = window.matchMedia?.('(prefers-reduced-motion: reduce)');
  const onMotionChange = (e) => {
    reducedMotion = e.matches;
    needsStaticRender = true;
    stopLoop();
    scheduleRender();
  };
  motionQuery?.addEventListener?.('change', onMotionChange);

  const onContextLost = (e) => {
    e.preventDefault();
    stopLoop();
    canvas.style.display = 'none';
    applyFallbackStyles(true);
  };
  canvas.addEventListener('webglcontextlost', onContextLost);

  applyOptions();
  updateSizeAndGeometry();
  scheduleRender();

  return {
    set(next = {}) {
      if (destroyed) return;
      options = { ...options, ...next };
      applyOptions();
      if (Array.isArray(next.shapes)) {
        updateSizeAndGeometry();
      }
      scheduleRender();
    },
    refresh() {
      if (destroyed) return;
      updateSizeAndGeometry();
      scheduleRender();
    },
    destroy() {
      if (destroyed) return;
      destroyed = true;
      stopLoop();
      resizeObserver.disconnect();
      mutationObserver.disconnect();
      intersectionObserver.disconnect();
      document.removeEventListener('visibilitychange', onVisibilityChange);
      window.removeEventListener('scroll', onScroll, { capture: true });
      motionQuery?.removeEventListener?.('change', onMotionChange);
      canvas.removeEventListener('webglcontextlost', onContextLost);
      if (loadedBgTexture) loadedBgTexture.dispose();
      geometry.dispose();
      material.dispose();
      renderer.dispose();
      canvas.remove();
    }
  };
}
