/**
 * SniperHAT Liquid Glass — Zero-library WebGL2 refractive glass renderer.
 * Supports up to MAX_GLASS_SHAPES (12) [data-glass] elements or explicit `shapes`.
 */
export const MAX_GLASS_SHAPES = 12;

const DEFAULTS = {
  rimWidth: 38,
  bend: 1.4,
  dispersion: 0.22,
  zoom: 1.06,
  highlight: 0.9,
  theme: 'dark',
  backgroundImage: null,
  paused: false,
  pointer: null, // { x, y } in host CSS px; defaults to top-right if null
  shapes: null   // optional [{ x, y, width, height, radius }] in host CSS px
};

const VERT_SRC = `#version 300 es
in vec2 aPos;
out vec2 vUv;
void main() {
  vUv = aPos * 0.5 + 0.5;
  gl_Position = vec4(aPos, 0.0, 1.0);
}
`;

const FRAG_SRC = `#version 300 es
precision highp float;

#define MAX_SHAPES 12

in vec2 vUv;
out vec4 fragColor;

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
uniform vec2 uPointer;

uniform int uShapeCount;
uniform vec4 uShapeRects[MAX_SHAPES];  // xy = center (px, top-left origin), zw = half-size (px)
uniform vec4 uShapeParams[MAX_SHAPES]; // x = corner radius (px)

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
    return texture(uBgTex, clamp(coverUv, 0.0, 1.0)).rgb;
  }

  // Animated soft-colour glow background (Dark & Light)
  float t = uTime * 0.28;
  vec2 p = uv * 2.0 - 1.0;
  p.x *= uResolution.x / max(uResolution.y, 1.0);

  float g1 = exp(-1.35 * length(p - vec2(0.50 * sin(t), 0.42 * cos(t * 0.8))));
  float g2 = exp(-1.55 * length(p - vec2(-0.55 * cos(t * 0.7), -0.35 * sin(t * 0.9))));
  float g3 = exp(-1.85 * length(p - vec2(0.65 * cos(t * 0.55), -0.45 * sin(t * 0.65))));
  float g4 = exp(-2.00 * length(p - vec2(-0.45 * sin(t * 0.9), 0.50 * cos(t * 0.6))));

  if (uIsDark > 0.5) {
    vec3 base = vec3(0.045, 0.052, 0.078);
    vec3 electricBlue = vec3(0.16, 0.46, 0.98);
    vec3 iceCyan = vec3(0.26, 0.68, 0.96);
    vec3 magenta = vec3(0.76, 0.18, 0.68);
    vec3 amber = vec3(0.86, 0.52, 0.16);
    return base
      + electricBlue * g1 * 0.68
      + iceCyan * g2 * 0.46
      + amber * g3 * 0.42
      + magenta * g4 * 0.45;
  } else {
    vec3 base = vec3(0.92, 0.94, 0.98);
    vec3 skyGlow = vec3(0.46, 0.76, 0.98);
    vec3 lavenderGlow = vec3(0.68, 0.64, 0.98);
    vec3 peachGlow = vec3(0.98, 0.76, 0.58);
    vec3 mintGlow = vec3(0.54, 0.88, 0.84);
    vec3 col = mix(base, skyGlow, g1 * 0.55);
    col = mix(col, lavenderGlow, g2 * 0.42);
    col = mix(col, peachGlow, g3 * 0.34);
    col = mix(col, mintGlow, g4 * 0.30);
    return col;
  }
}

float shapeSDF(int idx, vec2 px, float extraRadius) {
  vec4 rect = uShapeRects[idx];
  return sdRoundedBox(px - rect.xy, rect.zw, uShapeParams[idx].x + extraRadius);
}

void main() {
  // Top-left origin pixel coordinates
  vec2 px = vec2(vUv.x * uResolution.x, (1.0 - vUv.y) * uResolution.y);
  vec3 bg = sampleBackground(px);

  float minD = 1e6;
  int hitIdx = -1;
  for (int i = 0; i < MAX_SHAPES; i++) {
    if (i >= uShapeCount) break;
    float d = shapeSDF(i, px, 0.0);
    if (d < minD) {
      minD = d;
      hitIdx = i;
    }
  }

  // Soft shadow just below each shape
  float shadowAccum = 0.0;
  for (int i = 0; i < MAX_SHAPES; i++) {
    if (i >= uShapeCount) break;
    float sd = shapeSDF(i, px - vec2(0.0, 6.0 * uDpr), 2.0 * uDpr);
    float sh = 1.0 - smoothstep(-2.0 * uDpr, 15.0 * uDpr, sd);
    shadowAccum = max(shadowAccum, sh);
  }
  vec3 outCol = bg * (1.0 - shadowAccum * (uIsDark > 0.5 ? 0.30 : 0.10));

  if (hitIdx >= 0 && minD < 1.5) {
    vec4 rect = uShapeRects[hitIdx];
    vec2 centre = rect.xy;
    vec2 localPos = px - centre;

    float rimPx = max(uRimWidth * uDpr, 1.0);
    float distanceInsideEdge = max(-minD, 0.0);
    float t = clamp(distanceInsideEdge / rimPx, 0.0, 1.0);
    float m = 1.0 - sqrt(max(1.0 - (1.0 - t) * (1.0 - t), 0.0));

    // Edge direction n from finite differences on a slightly rounder copy of the shape
    float eps = 1.5 * uDpr;
    float roundExtra = 6.0 * uDpr;
    float dx = shapeSDF(hitIdx, px + vec2(eps, 0.0), roundExtra) -
               shapeSDF(hitIdx, px - vec2(eps, 0.0), roundExtra);
    float dy = shapeSDF(hitIdx, px + vec2(0.0, eps), roundExtra) -
               shapeSDF(hitIdx, px - vec2(0.0, eps), roundExtra);
    vec2 n = normalize(vec2(dx, dy) + vec2(1e-5));

    // THE BEND + Rainbow fringe (chromatic dispersion)
    vec2 baseSample = centre + localPos / max(uZoom, 1.0);
    vec2 offsetVec = -n * m * rimPx * uBend;

    float rCol = sampleBackground(baseSample + offsetVec * (1.0 - uDispersion)).r;
    float gCol = sampleBackground(baseSample + offsetVec).g;
    float bCol = sampleBackground(baseSample + offsetVec * (1.0 + uDispersion)).b;
    vec3 refracted = vec3(rCol, gCol, bCol);

    // Tame bright spots inside the glass so foreground text stays readable
    refracted -= max(refracted - 0.58, 0.0) * 0.7;

    // Highlight facing the pointer light + fainter opposite edge
    vec2 lightDir = normalize((uPointer * uDpr) - px + vec2(1e-4));
    float edgeMask = 1.0 - smoothstep(0.0, 4.5 * uDpr, distanceInsideEdge);
    float specMain = pow(max(dot(n, lightDir), 0.0), 5.0);
    float specOpp = pow(max(dot(n, -lightDir), 0.0), 5.0) * 0.32;
    refracted += vec3(1.0) * (specMain + specOpp) * edgeMask * uHighlight * (uIsDark > 0.5 ? 0.36 : 0.45);

    // Subtle readability veil
    refracted = mix(refracted, uIsDark > 0.5 ? vec3(0.09, 0.11, 0.15) : vec3(0.98, 0.99, 1.0), uIsDark > 0.5 ? 0.16 : 0.22);

    // Anti-alias shape edge over ~1px
    float alpha = 1.0 - smoothstep(-1.0, 1.0, minD);
    outCol = mix(outCol, refracted, alpha);
  }

  fragColor = vec4(outCol, 1.0);
}
`;

function compileShader(gl, type, source) {
  const shader = gl.createShader(type);
  gl.shaderSource(shader, source);
  gl.compileShader(shader);
  if (!gl.getShaderParameter(shader, gl.COMPILE_STATUS)) {
    const info = gl.getShaderInfoLog(shader);
    gl.deleteShader(shader);
    throw new Error(`LiquidGlass shader compile error: ${info}`);
  }
  return shader;
}

function resolveRadiusPx(radiusStr, width, height) {
  if (!radiusStr) return 12;
  const token = String(radiusStr).trim().split(' ')[0];
  if (token.endsWith('%')) {
    return ((parseFloat(token) || 0) / 100) * Math.min(width, height);
  }
  return parseFloat(token) || 0;
}

export function createLiquidGlass(host, initialOptions = {}) {
  if (!host) throw new Error('createLiquidGlass requires a valid host element.');

  let options = { ...DEFAULTS, ...initialOptions };
  let destroyed = false;
  let isVisible = true;
  let isPageVisible = !document.hidden;
  let rafId = null;
  let needsStaticRender = true;
  let reducedMotion = window.matchMedia?.('(prefers-reduced-motion: reduce)')?.matches ?? false;

  const hostStyle = getComputedStyle(host);
  if (hostStyle.position === 'static') host.style.position = 'relative';
  host.style.isolation = 'isolate';

  const canvas = document.createElement('canvas');
  canvas.setAttribute('aria-hidden', 'true');
  Object.assign(canvas.style, {
    position: 'absolute',
    inset: '0',
    width: '100%',
    height: '100%',
    zIndex: '-1',
    pointerEvents: 'none',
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

  function applyFallback(enable) {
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
          el.style.background = options.theme === 'light' ? 'rgba(255,255,255,0.82)' : 'rgba(28,32,42,0.84)';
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
    applyFallback(true);
    return {
      set(next = {}) {
        options = { ...options, ...next };
        applyFallback(true);
      },
      refresh() {
        applyFallback(true);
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

  // Compile WebGL2 program & full-screen quad
  const vs = compileShader(gl, gl.VERTEX_SHADER, VERT_SRC);
  const fs = compileShader(gl, gl.FRAGMENT_SHADER, FRAG_SRC);
  const program = gl.createProgram();
  gl.attachShader(program, vs);
  gl.attachShader(program, fs);
  gl.linkProgram(program);
  gl.deleteShader(vs);
  gl.deleteShader(fs);

  const vao = gl.createVertexArray();
  const vbo = gl.createBuffer();
  gl.bindVertexArray(vao);
  gl.bindBuffer(gl.ARRAY_BUFFER, vbo);
  gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 1, -1, -1, 1, 1, 1]), gl.STATIC_DRAW);
  const posLoc = gl.getAttribLocation(program, 'aPos');
  gl.enableVertexAttribArray(posLoc);
  gl.vertexAttribPointer(posLoc, 2, gl.FLOAT, false, 0, 0);
  gl.bindVertexArray(null);

  const loc = {
    uResolution: gl.getUniformLocation(program, 'uResolution'),
    uDpr: gl.getUniformLocation(program, 'uDpr'),
    uTime: gl.getUniformLocation(program, 'uTime'),
    uIsDark: gl.getUniformLocation(program, 'uIsDark'),
    uHasBgTex: gl.getUniformLocation(program, 'uHasBgTex'),
    uBgTex: gl.getUniformLocation(program, 'uBgTex'),
    uBgTexSize: gl.getUniformLocation(program, 'uBgTexSize'),
    uRimWidth: gl.getUniformLocation(program, 'uRimWidth'),
    uBend: gl.getUniformLocation(program, 'uBend'),
    uDispersion: gl.getUniformLocation(program, 'uDispersion'),
    uZoom: gl.getUniformLocation(program, 'uZoom'),
    uHighlight: gl.getUniformLocation(program, 'uHighlight'),
    uPointer: gl.getUniformLocation(program, 'uPointer'),
    uShapeCount: gl.getUniformLocation(program, 'uShapeCount'),
    uShapeRects: gl.getUniformLocation(program, 'uShapeRects'),
    uShapeParams: gl.getUniformLocation(program, 'uShapeParams')
  };

  const shapeRects = new Float32Array(MAX_GLASS_SHAPES * 4);
  const shapeParams = new Float32Array(MAX_GLASS_SHAPES * 4);
  let shapeCount = 0;
  let hostWidth = 1;
  let hostHeight = 1;
  let currentDpr = 1;
  let pointerPos = { x: 420, y: 80 };

  let bgTexture = null;
  let bgTexWidth = 1;
  let bgTexHeight = 1;
  let currentBgUrl = null;

  function loadBackgroundImage(url) {
    if (url === currentBgUrl) return;
    currentBgUrl = url;
    if (bgTexture) {
      gl.deleteTexture(bgTexture);
      bgTexture = null;
    }
    if (!url) {
      needsStaticRender = true;
      return;
    }
    const img = new Image();
    img.crossOrigin = 'anonymous';
    img.onload = () => {
      if (destroyed || currentBgUrl !== url) return;
      bgTexture = gl.createTexture();
      gl.bindTexture(gl.TEXTURE_2D, bgTexture);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
      gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, img);
      bgTexWidth = img.naturalWidth || 1;
      bgTexHeight = img.naturalHeight || 1;
      needsStaticRender = true;
      scheduleRender();
    };
    img.src = url;
  }

  function updateGeometry() {
    if (destroyed) return;
    const hostRect = host.getBoundingClientRect();
    currentDpr = Math.min(window.devicePixelRatio || 1, 1.5);
    hostWidth = Math.max(1, Math.round(hostRect.width));
    hostHeight = Math.max(1, Math.round(hostRect.height));

    const physW = Math.round(hostWidth * currentDpr);
    const physH = Math.round(hostHeight * currentDpr);
    if (canvas.width !== physW || canvas.height !== physH) {
      canvas.width = physW;
      canvas.height = physH;
    }
    gl.viewport(0, 0, physW, physH);

    if (options.pointer) {
      pointerPos = { x: options.pointer.x, y: options.pointer.y };
    }

    shapeRects.fill(0);
    shapeParams.fill(0);

    if (Array.isArray(options.shapes)) {
      shapeCount = Math.min(options.shapes.length, MAX_GLASS_SHAPES);
      for (let i = 0; i < shapeCount; i++) {
        const s = options.shapes[i];
        shapeRects[i * 4 + 0] = (s.x + s.width * 0.5) * currentDpr;
        shapeRects[i * 4 + 1] = (s.y + s.height * 0.5) * currentDpr;
        shapeRects[i * 4 + 2] = s.width * 0.5 * currentDpr;
        shapeRects[i * 4 + 3] = s.height * 0.5 * currentDpr;
        shapeParams[i * 4 + 0] = (s.radius ?? 12) * currentDpr;
      }
    } else {
      const els = Array.from(host.querySelectorAll('[data-glass]')).slice(0, MAX_GLASS_SHAPES);
      shapeCount = els.length;
      for (let i = 0; i < shapeCount; i++) {
        const el = els[i];
        el.style.background = 'transparent';
        const r = el.getBoundingClientRect();
        const cs = getComputedStyle(el);
        const rad = resolveRadiusPx(cs.borderTopLeftRadius, r.width, r.height);
        shapeRects[i * 4 + 0] = (r.left - hostRect.left + r.width * 0.5) * currentDpr;
        shapeRects[i * 4 + 1] = (r.top - hostRect.top + r.height * 0.5) * currentDpr;
        shapeRects[i * 4 + 2] = r.width * 0.5 * currentDpr;
        shapeRects[i * 4 + 3] = r.height * 0.5 * currentDpr;
        shapeParams[i * 4 + 0] = rad * currentDpr;
      }
    }

    needsStaticRender = true;
  }

  const startTime = performance.now();

  function draw(now) {
    rafId = null;
    if (destroyed || options.paused || !isVisible || !isPageVisible) return;

    const isStatic = reducedMotion || Boolean(options.backgroundImage);
    const timeSec = isStatic ? 0.0 : (now - startTime) * 0.001;

    gl.useProgram(program);
    gl.bindVertexArray(vao);

    gl.uniform2f(loc.uResolution, canvas.width, canvas.height);
    gl.uniform1f(loc.uDpr, currentDpr);
    gl.uniform1f(loc.uTime, timeSec);
    gl.uniform1f(loc.uIsDark, options.theme === 'light' ? 0.0 : 1.0);
    gl.uniform1f(loc.uHasBgTex, bgTexture ? 1.0 : 0.0);
    gl.uniform2f(loc.uBgTexSize, bgTexWidth, bgTexHeight);

    if (bgTexture) {
      gl.activeTexture(gl.TEXTURE0);
      gl.bindTexture(gl.TEXTURE_2D, bgTexture);
      gl.uniform1i(loc.uBgTex, 0);
    }

    gl.uniform1f(loc.uRimWidth, options.rimWidth);
    gl.uniform1f(loc.uBend, options.bend);
    gl.uniform1f(loc.uDispersion, options.dispersion);
    gl.uniform1f(loc.uZoom, options.zoom);
    gl.uniform1f(loc.uHighlight, options.highlight);
    gl.uniform2f(loc.uPointer, pointerPos.x, pointerPos.y);

    gl.uniform1i(loc.uShapeCount, shapeCount);
    gl.uniform4fv(loc.uShapeRects, shapeRects);
    gl.uniform4fv(loc.uShapeParams, shapeParams);

    gl.drawArrays(gl.TRIANGLE_STRIP, 0, 4);
    gl.bindVertexArray(null);

    if (!isStatic) {
      rafId = requestAnimationFrame(draw);
    } else {
      needsStaticRender = false;
    }
  }

  function scheduleRender() {
    if (destroyed || options.paused || !isVisible || !isPageVisible) return;
    const isStatic = reducedMotion || Boolean(options.backgroundImage);
    if (isStatic && !needsStaticRender) return;
    if (rafId == null) rafId = requestAnimationFrame(draw);
  }

  function stopLoop() {
    if (rafId != null) {
      cancelAnimationFrame(rafId);
      rafId = null;
    }
  }

  const onPointerMove = (e) => {
    if (options.paused) return;
    const r = host.getBoundingClientRect();
    const nx = e.clientX - r.left;
    const ny = e.clientY - r.top;
    if (Math.abs(nx - pointerPos.x) < 2 && Math.abs(ny - pointerPos.y) < 2) return;
    pointerPos = { x: nx, y: ny };
    needsStaticRender = true;
    scheduleRender();
  };
  window.addEventListener('pointermove', onPointerMove, { passive: true });

  const resizeObserver = new ResizeObserver(() => {
    updateGeometry();
    scheduleRender();
  });
  resizeObserver.observe(host);

  const mutationObserver = new MutationObserver(() => {
    updateGeometry();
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

  const onVisibility = () => {
    isPageVisible = !document.hidden;
    if (isPageVisible) {
      needsStaticRender = true;
      scheduleRender();
    } else {
      stopLoop();
    }
  };
  document.addEventListener('visibilitychange', onVisibility);

  const onScroll = () => {
    updateGeometry();
    scheduleRender();
  };
  window.addEventListener('scroll', onScroll, { passive: true, capture: true });

  const motionQuery = window.matchMedia?.('(prefers-reduced-motion: reduce)');
  const onMotion = (e) => {
    reducedMotion = e.matches;
    needsStaticRender = true;
    stopLoop();
    scheduleRender();
  };
  motionQuery?.addEventListener?.('change', onMotion);

  const onContextLost = (e) => {
    e.preventDefault();
    stopLoop();
    canvas.style.display = 'none';
    applyFallback(true);
  };
  canvas.addEventListener('webglcontextlost', onContextLost);

  loadBackgroundImage(options.backgroundImage);
  updateGeometry();
  scheduleRender();

  return {
    set(next = {}) {
      if (destroyed) return;
      options = { ...options, ...next };
      if (options.paused) {
        stopLoop();
        return;
      }
      if (next.pointer) {
        pointerPos = { x: next.pointer.x, y: next.pointer.y };
      }
      if ('backgroundImage' in next) {
        loadBackgroundImage(options.backgroundImage);
      }
      if (Array.isArray(next.shapes)) {
        updateGeometry();
      }
      needsStaticRender = true;
      scheduleRender();
    },
    refresh() {
      if (destroyed) return;
      updateGeometry();
      scheduleRender();
    },
    destroy() {
      if (destroyed) return;
      destroyed = true;
      stopLoop();
      window.removeEventListener('pointermove', onPointerMove);
      resizeObserver.disconnect();
      mutationObserver.disconnect();
      intersectionObserver.disconnect();
      document.removeEventListener('visibilitychange', onVisibility);
      window.removeEventListener('scroll', onScroll, { capture: true });
      motionQuery?.removeEventListener?.('change', onMotion);
      canvas.removeEventListener('webglcontextlost', onContextLost);
      if (bgTexture) gl.deleteTexture(bgTexture);
      gl.deleteBuffer(vbo);
      gl.deleteVertexArray(vao);
      gl.deleteProgram(program);
      canvas.remove();
    }
  };
}
