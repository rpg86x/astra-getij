/*
 * Astra Getij — a procedural view of the Scheveningen pier.
 * Canvas 2D only. Separate cached sky, cloud and pier plates keep the
 * skyline crisp while the moving sea uses a smaller, independent grid.
 */
(() => {
  'use strict';
  const { abs, sin, cos, exp, log, min, max, sqrt, floor, round, PI, imul } = Math;
  const sat = x => min(1, max(0, x));
  const ease = x => (x = sat(x), x * x * (3 - 2 * x));
  const sq = x => x * x;
  const mix = (a, b, t) => a.map((v, i) => v + (b[i] - v) * t);
  const css = rgb => 'rgb(' + rgb.map(round).join(',') + ')';

  function random(n) {
    n = imul(n ^ (n >>> 16), 0x7feb352d);
    n = imul(n ^ (n >>> 15), 0x846ca68b);
    return ((n ^ (n >>> 16)) & 65535) / 65535;
  }

  const field = new Float32Array(65536);
  for (let i = 0; i < field.length; ++i) field[i] = random(i + 2333) * 2 - 1;

  function swell(x, y) {
    const i = floor(x), j = floor(y);
    let u = x - i, v = y - j;
    u *= u * (3 - 2 * u);
    v *= v * (3 - 2 * v);
    const l = i & 255, r = (i + 1) & 255, a = (j & 255) << 8, b = ((j + 1) & 255) << 8;
    return (field[a + l] * (1 - u) + field[a + r] * u) * (1 - v)
      + (field[b + l] * (1 - u) + field[b + r] * u) * v;
  }

  function mist(x, y) {
    let c = 0, amp = .47;
    for (let k = 0; k < 7; ++k) {
      const i = floor(x), j = floor(y);
      const n = i * 27931 + j * 7043, u = ease(x - i), v = ease(y - j);
      c += amp * ((random(n) * (1 - u) + random(n + 27931) * u) * (1 - v)
        + (random(n + 7043) * (1 - u) + random(n + 34974) * u) * v);
      const nx = 1.84 * x - .94 * y + 81;
      y = .94 * x + 1.84 * y + 19;
      x = nx;
      amp *= .545;
    }
    return c;
  }

  function plate(w, h, read = false) {
    const el = document.createElement('canvas');
    el.width = max(1, round(w));
    el.height = max(1, round(h));
    return el.getContext('2d', { willReadFrequently: read });
  }

  function palette(data, aspect) {
    const value = (key, divisor, fallback) =>
      Number.isFinite(data[key]) ? sat(data[key] / divisor) : fallback;
    const sun = Number.isFinite(data.sun) ? data.sun : -18;
    const cloud = value('cloud', 100, .44);
    const rain = value('rain', 4, 0), wind = value('wind', 18, .31);
    const wave = value('wave', 3, .35), tide = value('tide', 1, .5);
    const day = ease((sun + 10) / 24), dusk = 1 - ease(abs(sun + 2) / 11);
    const moon = 1 - ease((sun + 14) / 10);
    const portrait = 1 - ease((aspect - .52) / .86);
    return {
      aspect, cloud, wind, rain, tide, day, dusk, moon,
      horizon: .493 - .008 * (tide - .5),
      orbX: .677 + .075 * portrait, orbY: .204 + (.185 - .13 * portrait) * dusk,
      wheel: .777 + .027 * portrait,
      // 1000 drawing units span the height of a landscape scene.
      pierScale: max(aspect, 1.42 - .74 * portrait),
      squall: sat(rain * .48 + cloud * .32 + .20 * wind),
      speed: .44 + .93 * wind + .46 * wave, chop: .15 + .50 * wave + .35 * wind,
      glow: 1 - .86 * ease((sun + 7) / 15),
      air: mix(mix([35, 78, 115], [156, 197, 212], day), [223, 135, 102], dusk * .81),
      light: mix([174, 217, 243], [255, 235, 197], 1 - moon),
      water: mix(mix([7, 28, 47], [25, 77, 99], day), [56, 53, 79], dusk * .8)
    };
  }

  function sky(w, h, height, p) {
    const g = plate(w, h), image = g.createImageData(w, h), d = image.data;
    const high = mix([3, 10, 26], [27, 79, 123], p.day);
    const mid = mix(mix([18, 43, 78], [79, 142, 177], p.day), [102, 79, 116], p.dusk * .68);
    const orb = mix([255, 243, 203], [221, 238, 251], p.moon);
    const radius = min(.035 * height, .053 * w);
    const sunX = p.orbX * w;
    const amber = [172, 88, 44];
    for (let j = 0, k = 0; j < h; ++j) {
      const v = (j + .5) / h, y = (j + .5) / height - p.orbY;
      const base = mix(mix(high, mid, sqrt(v)), p.air, v * v * v);
      const band = exp(-sq((1 - v) * 9)) * (.17 + .22 * p.dusk);
      for (let i = 0; i < w; ++i, k += 4) {
        const u = (i + .5) / w, x = (i + .5 - sunX) / height;
        const dist = x * x + y * y;
        const shade = .64 + .36 * ease((u - .04) * 1.8);
        const glow = (.23 / (1 + 25 * dist) + .39 / (1 + 256 * dist)
          + .28 / (1 + 1089 * dist)) * (1 - .63 * p.squall);
        const star = random(k ^ 53433) > .9992 ? 185 * p.moon * (1 - v) * (.2 + .85 * random(k)) : 0;
        const grain = 1.5 * (random(k + 7) - .5);
        for (let c = 0; c < 3; ++c) {
          d[k + c] = base[c] * shade + p.light[c] * glow + amber[c] * band * (.23 + .77 * u) + star + grain;
        }
        if (dist < sq((radius + 1) / height)) {
          const r = sqrt(dist) * height, a = sat(.5 + radius - r);
          const surface = p.moon * (.56 - mist(x * 132 + 4, y * 132 + 8)) * 98 + 8 * (1 - sq(r / radius));
          for (let c = 0; c < 3; ++c) d[k + c] += (orb[c] + surface - d[k + c]) * a;
        }
        d[k + 3] = 255;
      }
    }
    g.putImageData(image, 0, 0);
    return g.canvas;
  }

  // The field is independent of the forecast. Reuse it across weather updates.
  function cloudMap(width, height) {
    const w = min(950, max(360, round(width * .67)));
    const h = min(430, max(128, round(height * .52)));
    const density = new Float32Array(w * h);
    const span = max(.96, min(2.65, width / height * .493));
    for (let j = 0, k = 0; j < h; ++j) {
      const b = log(1.35 / (1.35 - (j + .5) / h));
      for (let i = 0; i < w; ++i, ++k) {
        const x = .936 + ((i + .5) / w - .5) * 1.17 * span;
        const a = mist(3.9 * x + 37, 8.4 * b + 71);
        density[k] = .61 * a + .39 * mist(9.8 * x + .33 * a, 24 * b + 5.1 * a + 23);
      }
    }
    return { w, h, density };
  }

  function clouds({ w, h, density }, p) {
    const g = plate(w, h), image = g.createImageData(w, h), d = image.data;
    const dark = mix([7, 17, 40], [60, 80, 103], p.day);
    const bright = mix(mix([96, 138, 169], [214, 221, 219], p.day), [229, 143, 126], p.dusk * .69);
    for (let j = 0, k = 0; j < h; ++j) {
      const v = (j + .5) / h, y = v * p.horizon;
      const fade = 1 - .56 * ease((v - .87) / .13);
      for (let i = 0; i < w; ++i, ++k) {
        const u = ((i + .5) / w - .5) * 1.17 + .5;
        const t = density[k];
        const shade = ease((t - .615 + p.cloud * .235 + .025 * p.squall) * 5.8);
        const edge = ease((t - .475 + p.cloud * .175) * 6) * (1 - shade);
        const lit = 1 / (1 + 56 * (sq((u - p.orbX) * p.aspect) + sq(y - p.orbY)));
        const high = (.10 + .24 * v + .48 * edge + lit * (.24 + .4 * edge)) * (1 - .30 * p.squall);
        for (let c = 0; c < 3; ++c) d[k * 4 + c] = dark[c] + (bright[c] - dark[c]) * high;
        d[k * 4 + 3] = 255 * (shade * .91 + edge * .35) * (.37 + .62 * p.cloud) * fade;
      }
    }
    g.putImageData(image, 0, 0);
    return g.canvas;
  }

  function pier(w, h, p) {
    const g = plate(w, h);
    const unit = w / (1000 * p.pierScale);
    const end = (1 - p.wheel) * w / unit + 8;
    const steel = css(mix([7, 15, 28], [29, 48, 58], p.day));
    const iron = css(mix([13, 24, 39], [58, 74, 79], p.day));
    const gold = '#ffae56', lamp = '#ffe3aa', ice = '#afdef7';
    const lights = p.glow, deck = -16 + 4 * (p.tide - .5);
    g.translate(w * p.wheel, h);
    g.scale(unit, unit);
    function ink(color, a = 1) {
      g.fillStyle = g.strokeStyle = color;
      g.globalAlpha = a;
    }
    function box(x, y, width, height) { g.fillRect(x, y, width, height); }
    function line(x, y, u, v, weight) {
      g.lineWidth = weight;
      g.beginPath(); g.moveTo(x, y); g.lineTo(u, v); g.stroke();
    }
    function ring(x, y, r, weight) {
      g.lineWidth = weight;
      g.beginPath(); g.arc(x, y, r, 0, PI * 2); g.stroke();
    }
    function bulb(color, x, y, r, a = lights) {
      for (let i = 4; i > 0; --i) {
        ink(color, a / (i * i));
        g.beginPath(); g.arc(x, y, r * i, 0, PI * 2); g.fill();
      }
    }

    // Distant dunes, the trestle, glazed walkway and the bungee tower.
    for (let x = -w * p.wheel / unit; x < end; x += 2) {
      const d = 2 + .75 * swell(.028 * x, 33) + 3 * ease((x - 20) * .012);
      ink(steel, .48); box(x, -d, 2.1, d + .3);
      if (random(x + 2407) > .937) bulb(random(x + 37) > .62 ? ice : gold, x, -d, .7, lights * .68);
    }
    for (let x = -270; x < end; x += 24) {
      ink(steel); box(x, deck, 3.8, 25); box(x + 6, deck, 1.35, 25);
      line(x + 2, deck + 1, x + 22, 0, .8);
      ink(iron, .9); box(x + 1, deck, 1, 25);
    }
    ink(steel); box(-276, deck - 6, end + 280, 8);
    ink(iron); box(-276, deck - 16, end + 280, 10);
    for (let x = -273; x < end; x += 5.5) {
      ink(random(x) > .11 ? gold : ice, (.17 + .78 * random(x + 540)) * lights);
      box(x, deck - 13.5, 4.1, 5.6);
    }
    ink(steel); box(-278, deck - 18, end + 282, 3);
    for (let x = -272; x < end; x += 10) box(x, deck - 24, .65, 7);
    line(-273, deck - 24, end, deck - 24, .65);

    const tower = -209, top = deck - 107;
    for (let i = 0; i < 6; ++i) {
      const y = top + 12 + i * 13;
      line(tower - 9, y, tower + 9, y + 13, 1.35);
      line(tower + 9, y, tower - 9, y + 13, 1.35);
      box(tower - 11, y, 22, 1.7);
    }
    box(tower - 10, top + 6, 2.9, 88); box(tower + 7, top + 6, 3, 88);
    box(tower - 3, top + 4, 6, 85); box(tower - 15, top, 29, 11);
    box(tower - 17, top - 2, 33, 3);
    line(tower, top, tower - 15, top - 26, 1.8);
    line(tower - 41, top + 4, tower - 15, top - 26, 1.1);
    line(tower - 15, top - 26, tower + 8, top, 1);
    line(tower - 45, top + 5, tower + 12, top + 5, 3);
    line(tower - 43, top + 5, tower - 43, top + 14, .55);
    ink(gold, lights * .82); box(tower - 12, top + 2, 24, 2.3);
    bulb('#ff4830', tower - 15, top - 26, 1.35);

    // Wheel with tensioned spokes and individually lit cabins.
    const r = 79, cy = deck - 110;
    ink(steel); ring(0, cy, r, 3.8); ring(0, cy, r - 7, 1.5);
    for (let i = 0; i < 36; ++i) {
      const angle = i * PI / 18, u = cos(angle), v = sin(angle);
      ink(steel, .8); line(0, cy, (r - 1) * u, cy + (r - 1) * v, 1.12);
      ink(ice, lights * .48); line(0, cy, (r - 2) * u, cy + (r - 2) * v, .58);
      ink(iron); line(r * u, cy + r * v, (r - 7) * cos(angle + .1745), cy + (r - 7) * sin(angle + .1745), 1);
    }
    ink(lamp, lights * .92); ring(0, cy, r + 1.4, 1.7);
    ink(ice, lights * .9); ring(0, cy, r - 6.5, 1);
    for (let i = 0; i < 36; ++i) {
      const u = cos(i * PI / 18), v = sin(i * PI / 18);
      const x = (r + 4) * u, y = cy + (r + 4) * v;
      ink(steel); box(x - 3.3, y - 1.6, 6.6, 6); box(x - 3.9, y - 2.7, 7.8, 1.4);
      ink(lamp, lights * .8); box(x - 2.4, y - .7, 4.8, 2.2);
      bulb(gold, x, y + 1, 1.35, lights * .78);
      bulb(lamp, r * u, cy + r * v, 1.18);
    }
    for (const x of [-35, 35]) {
      ink(steel); line(0, cy, x, deck - 13, 6);
      ink(lamp, lights * .79); line(0, cy, x, deck - 13, 1);
    }
    bulb(steel, 0, cy, 7, 1); bulb(lamp, 0, cy, 3.9);
    for (const [x, width, offset] of [[-164, 57, 5], [-50, 109, 0], [102, 76, 0]]) {
      const y = deck - 33 - offset;
      ink(steel); box(x, y, width, 17);
      ink(iron); box(x - 3, y - 3, width + 6, 3);
      for (let u = x + 2; u < x + width - 4; u += 6) {
        ink(lamp, lights * (.24 + .68 * random(u)));
        box(u, y + 2, 4.8, 8);
      }
      ink(gold, lights * .72); box(x - 2, y - 1, width + 4, .85);
    }
    for (let x = -273; x < end; x += 33) {
      ink(steel); box(x, deck - 30, 1, 13);
      bulb(lamp, x, deck - 31, 1.6);
      bulb(gold, x, deck - 6, 1.85, lights * .82);
    }
    bulb('#e83933', -276, deck - 17, 1.6);

    const miniature = plate(min(w, 1080), min(h, 360), true);
    const { width, height } = miniature.canvas;
    miniature.drawImage(g.canvas, 0, 0, width, height);
    let reflection;
    try {
      reflection = miniature.getImageData(0, 0, width, height);
    } catch {
      // Canvas readback can be blocked by privacy settings. The analytical
      // light trails still follow the positions of the pier's lamps.
      reflection = { width: 1, height: 1, data: new Uint8Array(4) };
    }
    return { image: g.canvas, reflection };
  }

  function rainVeil(p) {
    if (p.rain <= .001) return null;
    const tilt = .05 + .28 * p.wind, offset = tilt * 512;
    const g = plate(1280 + offset * 2.2 + 20, 1024);
    const count = 11500 * sqrt(p.rain) / max(p.aspect, .82);
    g.strokeStyle = '#acc6d9';
    for (let i = 1; i < count; ++i) {
      const x = random(i) * (g.canvas.width + 2 * offset) - offset, y = random(i + 30000) * 512;
      const z = random(i + 60000), len = 3 + z * z * 14;
      g.globalAlpha = (.025 + z * .098) * (.44 + .56 * p.rain);
      g.lineWidth = .36 + z * .74;
      g.beginPath();
      for (let j = -1; j <= 2; ++j) {
        const u = x + offset * j, v = y + j * 512;
        g.moveTo(u, v); g.lineTo(u + len * tilt, v + len);
      }
      g.stroke();
    }
    return g.canvas;
  }

  // Four wave trains have independent travel speeds. Reflections are sampled
  // from the actual pier and displaced by the local slope of the surface.
  function water(width, p, reflection) {
    const w = min(616, max(212, round(width * .46)));
    const h = min(p.aspect < .9 ? 266 : 345, max(90, round(w * .85 / p.aspect)));
    const g = plate(w, h);
    const image = g.createImageData(w, h), pixels = image.data;
    const { width: pw, height: ph, data: pierData } = reflection;
    const flutter = .54 + p.chop * .78, visual = .60 + .40 * p.tide;
    const beam = (.73 + .22 * p.dusk) * (1 - .68 * p.squall - .25 * p.cloud);
    const start = p.wheel - .27 / p.pierScale;
    const skyTone = mix(p.air, [72, 88, 103], p.squall * .39);
    const lampGreen = 133 + p.dusk * 40, lampBlue = 52 + p.dusk * 36;
    const light = p.light;
    const rows = Array.from({ length: h }, (_, j) => {
      const v = (j + .5) / h, dist = 1 / (1 + v * 7);
      return {
        v, dist, z: log(.062 + v) * 39, scale: max(.92, p.aspect) * .62 / sqrt(.085 + v),
        fade: 1 / (1 + sq(v * 3.1)), focus: 1 / (.016 + (.04 + .083 * p.chop) * sqrt(v)),
        tone: mix(p.water, skyTone, (.26 + .6 * dist) * .64)
      };
    });
    const shading = new Float32Array(w);
    for (let i = 0; i < w; ++i) shading[i] = .63 + .37 * ease(((i + .5) / w - .04) * 1.8);

    return function drawWater(t) {
      for (let j = 0, k = 0; j < h; ++j) {
        const { v, z, scale, dist, fade, focus, tone } = rows[j];
        for (let i = 0; i < w; ++i, k += 4) {
          const u = (i + .5) / w, x = (u - .5) * scale;
          const a = swell(x * 10 + t * .13, z * .54 - t * .58);
          const b = swell(x * 24 - t * .30, z * 1.75 - t * 1.09 + .73 * a);
          const d = swell(x * 56 + t * .61, z * 3.1 - t * 1.62 + .55 * b);
          const e = swell(x * 133 - t * 1.1, z * 6.7 - t * 2.25 + .45 * d);
          const slope = .46 * a + .57 * b + .37 * d + .22 * e;
          const facets = sat(.49 + .74 * slope * flutter), glint = sq(sq(facets)) * facets;
          const dx = (u - p.orbX) * focus;
          const path = 1 / (1 + sq(dx + .58 * (b - e)));
          const glare = 1 / (1 + sq(dx * 2.9 + 1.6 * (b - e)));
          const foam = ease((slope + .23 * e - 1.10 + .36 * p.chop) * 6);
          const specular = (.12 + .28 * glint) * path * beam + (.097 + .093 * dist) * glint
            + (.053 + .74 * glare + 1.04 * path) * beam * glint;
          const base = .54 + .76 * facets;
          let red = tone[0] * base + light[0] * specular;
          let green = tone[1] * base + light[1] * specular;
          let blue = tone[2] * base + light[2] * specular;
          if (u > start - .018) {
            const rx = sat(u + (.0006 + v * .028) * flutter * (a * .41 + d + .32 * e));
            const depth = abs(v * (.75 + .43 * slope) + (.018 + v * .12) * e);
            const row = ph - 1 - floor(sat(depth) * (ph - 1));
            const at = (row * pw + floor(rx * (pw - 1))) * 4;
            const amount = pierData[at + 3] * fade / 255, shade = 1 - .58 * amount;
            const spacing = (rx - p.wheel) * p.pierScale * 30.303 + 8.27273;
            const lamp = sq(sat(1 - 2.65 * abs(spacing - round(spacing))));
            const trail = (.10 + lamp * .91) * sq(sat(.49 + .96 * (d - b * .57 + e * .39)))
              * p.glow * fade * ease((rx - start) * 170);
            red = red * shade + pierData[at] * .54 * amount + 247 * trail;
            green = green * shade + pierData[at + 1] * .54 * amount + lampGreen * trail;
            blue = blue * shade + pierData[at + 2] * .54 * amount + lampBlue * trail;
          }
          const crest = foam * (.08 + .16 * p.chop) * visual;
          pixels[k] = (red + light[0] * crest) * shading[i];
          pixels[k + 1] = (green + light[1] * crest) * shading[i];
          pixels[k + 2] = (blue + light[2] * crest) * shading[i];
          pixels[k + 3] = 255;
        }
      }
      g.putImageData(image, 0, 0);
      return g.canvas;
    };
  }

  window.astraSea = function astraSea(canvas) {
    const ctx = canvas.getContext('2d', { alpha: false });
    if (!ctx) return { update() {}, pause() {} };
    const motion = window.matchMedia('(prefers-reduced-motion: reduce)');
    let data = {}, layers, fieldMap;
    let paused = motion.matches, dirty = true, onscreen = true, last = 0, seconds = 0;
    let timer = 0, frame = 0, interval = 83;
    const visible = () => !document.hidden && onscreen;
    const running = () => visible() && !paused;

    function build(width, height) {
      const p = palette(data, width / height);
      const ratio = min(2, window.devicePixelRatio || 1, 2560 / width, 2048 / height);
      const w = max(1, round(width * ratio)), h = max(2, round(height * ratio));
      const top = max(1, round(h * p.horizon));
      if (canvas.width !== w || canvas.height !== h) {
        canvas.width = w;
        canvas.height = h;
      }
      if (!layers || layers.w !== w || layers.h !== h) fieldMap = cloudMap(w, top);
      const pierLayer = pier(w, top, p);
      layers = {
        w, h, top, p, sky: sky(w, top, h, p), clouds: clouds(fieldMap, p),
        pier: pierLayer.image, water: water(width, p, pierLayer.reflection), rain: rainVeil(p)
      };
      interval = width < 720 || p.aspect < .9 ? 112 : 83;
      dirty = false;
    }

    function paint(now) {
      frame = 0;
      if (!visible()) return;
      if (dirty) {
        const width = canvas.clientWidth, height = canvas.clientHeight;
        if (!width || !height) return;
        build(width, height);
      }
      const { w, h, top, p, sky, clouds, pier, water, rain } = layers;
      if (last && running()) seconds += min(.20, max(0, (now - last) / 1000)) * p.speed;
      last = now;
      ctx.drawImage(sky, 0, 0);
      ctx.drawImage(clouds, w * (-.085 + .081 * sin(seconds * .016)), 0, w * 1.17, top);
      ctx.drawImage(pier, 0, 0);
      ctx.drawImage(water(seconds), 0, top, w, h - top);
      if (rain) {
        const phase = (seconds * .69) % 1;
        const x = .4 * (.05 + .28 * p.wind) * (phase - .5);
        const rw = w * rain.width / 1280;
        ctx.drawImage(rain, w * (.5 + x) - rw / 2, h * (phase - 1), rw, 2 * h);
      }
      if (running()) {
        // Sleep between frames rather than waking up on every display refresh.
        timer = setTimeout(schedule, max(12, interval - (performance.now() - now) - 6));
      }
    }

    function schedule() {
      clearTimeout(timer);
      if (frame) cancelAnimationFrame(frame);
      frame = 0;
      if (!running()) last = 0;
      if (visible() && (dirty || running())) frame = requestAnimationFrame(paint);
    }

    function invalidate() {
      dirty = true;
      schedule();
    }

    document.addEventListener('visibilitychange', schedule);
    if (window.ResizeObserver) new ResizeObserver(invalidate).observe(canvas);
    else window.addEventListener('resize', invalidate);
    if (window.IntersectionObserver) {
      new IntersectionObserver(entries => {
        onscreen = entries[0].isIntersecting;
        schedule();
      }).observe(canvas);
    }
    schedule();
    return {
      update(values = {}) {
        if (Object.keys(values).every(key => Object.is(data[key], values[key]))) return;
        data = { ...data, ...values };
        invalidate();
      },
      pause(value) {
        paused = !!value;
        schedule();
      }
    };
  };
})();
