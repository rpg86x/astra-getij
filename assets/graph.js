/* Astra Getij · actual station samples and the 16-hour tide forecast. */
(() => {
  'use strict';
  const ns = 'http://www.w3.org/2000/svg';
  const aqua = '#82efe3', white = '#f5faff', amber = '#ffcf94', ink = '#061722';
  const clock = new Intl.DateTimeFormat('nl-NL', {
    timeZone: 'Europe/Amsterdam', hour: '2-digit', minute: '2-digit', hourCycle: 'h23'
  });
  const time = stamp => clock.format(stamp * 1000);
  const height = cm => {
    const n = Math.round(cm);
    return (n > 0 ? '+' : n < 0 ? '−' : '') + Math.abs(n) + ' cm NAP';
  };
  const clamp = (v, a, b) => Math.max(a, Math.min(b, v));
  const valid = p => Number.isFinite(p?.[0]) && Number.isFinite(p[1]);
  const hour = 3600;
  let cleanup;

  function node(parent, tag, attrs, value) {
    const el = document.createElementNS(ns, tag);
    for (const [k, v] of Object.entries(attrs)) el.setAttribute(k, v);
    if (value !== undefined) el.textContent = value;
    parent.appendChild(el);
    return el;
  }

  window.astraPlot = function astraPlot(state, lang) {
    const graph = document.getElementById('graph');
    const plot = document.getElementById('plot');
    const tip = document.getElementById('tooltip');
    if (!graph || !plot || !tip) return;
    if (cleanup) cleanup();
    const nl = lang !== 'en';
    const now = state.now, start = now - 3 * hour, end = now + 13 * hour;
    const w = graph.clientWidth || 710, h = graph.clientHeight || 116;
    const scale = clamp(Math.min(w / 670, h / 106), .86, 1.24);
    const top = 7 * scale, bottom = h - 23 * scale;
    const aquaLabel = nl ? 'Meting' : 'Reading', forecastLabel = nl ? 'Verwachting' : 'Forecast';
    const currentLabel = nl ? 'NU' : 'NOW';
    const x = t => (t - start) / (end - start) * w;
    const nowX = x(now);
    plot.replaceChildren();
    plot.setAttribute('viewBox', '0 0 ' + w + ' ' + h);
    plot.setAttribute('aria-hidden', 'true');
    plot.style.fontVariantNumeric = 'tabular-nums';
    plot.style.fontFamily = 'inherit';
    tip.hidden = true;
    tip.style.pointerEvents = 'none';
    const inWindow = point => valid(point) && point[0] >= start && point[0] <= end;
    const measured = valid(state.measured) ? state.measured : null;
    const split = measured ? measured[0] : start;
    const observed = measured ? state.observed.filter(p => inWindow(p) && p[0] <= split) : [];
    const forecast = state.forecast.filter(p => inWindow(p) && p[0] >= split);
    const readings = [...observed, ...forecast.filter(p => !measured || p[0] > split)];
    if (!forecast.length) {
      const unavailable = nl ? 'Geen recente getijcurve' : 'Tide curve unavailable';
      graph.setAttribute('aria-label', unavailable);
      graph.removeAttribute('tabindex');
      node(plot, 'text', { x: 0, y: h * .48, fill: white, opacity: .76,
        'font-size': 14 * scale }, unavailable);
      return;
    }

    const values = readings.map(p => p[1]);
    const lo = Math.min(...values), hi = Math.max(...values);
    const mid = (hi + lo) / 2, span = Math.max(55, (hi - lo) * 1.13);
    const y = level => top + (bottom - top) * (.5 - (level - mid) / span);
    const axis = (t, label, active = false) => {
      const tx = x(t);
      node(plot, 'line', { x1: tx, x2: tx, y1: active ? 2 : top, y2: bottom,
        stroke: active ? aqua : white, 'stroke-opacity': active ? .56 : .14,
        'stroke-width': active ? 1.1 : .85 });
      node(plot, 'text', {
        x: tx, y: h - 4, 'text-anchor': 'middle', fill: active ? aqua : white,
        'font-size': (active ? 11 : 12) * scale, 'font-weight': active ? 650 : 450,
        'letter-spacing': active ? 1.15 : .15, opacity: active ? 1 : .74
      }, label);
    };
    for (let t = Math.ceil(start / 10800) * 10800; t < end; t += 10800) {
      const tx = x(t);
      if (tx < 19 * scale || tx > w - 19 * scale || Math.abs(tx - nowX) < 49 * scale) continue;
      axis(t, time(t));
    }
    if (y(0) > top && y(0) < bottom) {
      node(plot, 'line', { x1: 0, x2: w, y1: y(0), y2: y(0), stroke: white, opacity: .16 });
    }
    axis(now, currentLabel, true);

    // Gaps in the source stay visible. A sample is never synthesized for
    // the tooltip, including where the station series meets the forecast.
    function curve(points, solid) {
      if (!points.length) return;
      let d = '', last = -Infinity;
      for (const [t, cm] of points) {
        d += (t - last > 1500 ? 'M' : 'L') + x(t).toFixed(2) + ',' + y(cm).toFixed(2);
        last = t;
      }
      node(plot, 'path', {
        d, fill: 'none', stroke: solid ? aqua : white, opacity: solid ? .98 : .82,
        'stroke-width': scale * (solid ? 2.45 : 2),
        'stroke-dasharray': solid ? 'none' : (4 * scale) + ' ' + (5 * scale),
        'stroke-linecap': 'round', 'stroke-linejoin': 'round'
      });
    }
    curve(forecast, false);
    curve(observed, true);
    function marker(t, level, color, radius, halo = false) {
      if (!Number.isFinite(level) || t < start || t > end) return;
      const cx = x(t), cy = y(level);
      if (halo) node(plot, 'circle', { cx, cy, r: 10 * scale, fill: color, opacity: .15 });
      node(plot, 'circle', { cx, cy, r: radius * scale, fill: color, stroke: ink, 'stroke-width': 1.7 * scale });
    }
    for (const [t] of state.turns) {
      marker(t, window.astraTide.height(state.forecast, t), amber, 3.65);
    }
    marker(now, state.predicted, aqua, 4.65, true);

    const inspect = node(plot, 'g', { visibility: 'hidden', 'pointer-events': 'none' });
    node(inspect, 'line', { x1: 0, x2: 0, y1: top, y2: bottom,
      stroke: white, 'stroke-width': 1, 'stroke-opacity': .64 });
    const target = node(inspect, 'circle', { cx: 0, cy: 0, r: 4.5 * scale,
      stroke: ink, 'stroke-width': 1.8 });
    const description = (nl ? 'Getijcurve Scheveningen' : 'Scheveningen tide curve')
      + ', ' + time(start) + ' – ' + time(end)
      + (nl ? '. Gebruik de pijltjestoetsen om waterstanden te bekijken.'
            : '. Use the arrow keys to inspect water levels.');
    graph.setAttribute('aria-label', description);
    graph.tabIndex = 0;
    graph.style.touchAction = 'pan-y pinch-zoom';
    graph.style.cursor = 'crosshair';
    let index = -1, timer;
    function hide() {
      clearTimeout(timer);
      tip.hidden = true;
      inspect.setAttribute('visibility', 'hidden');
      graph.setAttribute('aria-label', description);
      index = -1;
    }
    function show(i) {
      clearTimeout(timer);
      if (i === index) return;
      index = i;
      const [t, level] = readings[i], tx = x(t), actual = i < observed.length;
      const detail = time(t) + ' · ' + (actual ? aquaLabel : forecastLabel) + ' · ' + height(level);
      inspect.setAttribute('transform', 'translate(' + tx + ' 0)');
      target.setAttribute('cy', y(level));
      target.setAttribute('fill', actual ? aqua : white);
      inspect.setAttribute('visibility', 'visible');
      tip.textContent = detail;
      tip.hidden = false;
      const edge = Math.min(w / 2, tip.offsetWidth / 2 + 2);
      tip.style.left = clamp(tx, edge, w - edge) + 'px';
      graph.setAttribute('aria-label', detail);
    }
    function pointer(event) {
      const rect = graph.getBoundingClientRect();
      if (!rect.width) return;
      const t = start + (event.clientX - rect.left) / rect.width * (end - start);
      let i = readings.findIndex(p => p[0] >= t);
      if (i < 0) i = readings.length - 1;
      if (i && t - readings[i - 1][0] <= readings[i][0] - t) --i;
      if (Math.abs(t - readings[i][0]) > 750) hide();
      else show(i);
    }
    function key(event) {
      if (event.key === 'Escape') return hide();
      if (!['ArrowLeft', 'ArrowRight', 'Home', 'End'].includes(event.key)) return;
      event.preventDefault();
      const near = readings.findIndex(p => p[0] >= now);
      const delta = event.key === 'ArrowLeft' ? -1 : 1;
      const next = index === -1 ? (near === -1 ? readings.length - 1 : near) : index + delta;
      show(event.key === 'Home' ? 0 : event.key === 'End' ? readings.length - 1
        : clamp(next, 0, readings.length - 1));
    }
    graph.onpointerdown = graph.onpointermove = pointer;
    graph.onpointerleave = e => { if (e.pointerType !== 'touch') hide(); };
    graph.onpointerup = e => { if (e.pointerType === 'touch') timer = setTimeout(hide, 3200); };
    graph.onpointercancel = graph.onblur = hide;
    graph.onkeydown = key;
    cleanup = () => {
      clearTimeout(timer);
      graph.onpointerdown = graph.onpointermove = graph.onpointerleave = graph.onpointerup = null;
      graph.onpointercancel = graph.onblur = graph.onkeydown = null;
      graph.style.touchAction = graph.style.cursor = '';
    };
  };
})();
