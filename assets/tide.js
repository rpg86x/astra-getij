/* Time in Unix seconds, water level in cm NAP. Same conventions as macOS/Coast.m. */
(() => {
  'use strict';
  function sun(t) {
    const { PI, sin, cos, asin, atan2 } = Math;
    const r = PI/180, lat = 52.07*r, day = t/86400 - 10957.5;
    const m = (357.529 + .98560028*day)*r;
    const lon = (280.459 + .98564736*day + 1.915*sin(m) + .020*sin(2*m))*r;
    const e = (23.439 - .00000036*day)*r;
    const dec = asin(sin(e)*sin(lon)), ra = atan2(cos(e)*sin(lon),cos(lon));
    const hour = (280.46061837 + 360.98564736629*day + 4.22)*r - ra;
    return asin(sin(lat)*sin(dec)+cos(lat)*cos(dec)*cos(hour))/r;
  }

  function height(series, t) {
    const i = series.findIndex(p => p[0] >= t);
    if (i < 0) return NaN;
    const [end, b] = series[i];
    if (end === t) return b;
    if (!i) return NaN;
    const [start, a] = series[i-1];
    return end-start <= 1500 ? a + (b-a)*(t-start)/(end-start) : NaN;
  }

  // Used only when HMC has no turn table. Suppress small reversals at double lows.
  function approximate(series) {
    const events = [];
    for (const [t,v] of series) {
      if (!Number.isFinite(height(series,t-3600) + height(series,t+3600))) continue;
      const around = series.filter(p => Math.abs(p[0]-t) <= 4500).map(p => p[1]);
      const low = Math.min(...around), high = Math.max(...around);
      if (high-low < 6 || (v !== high && v !== low)) continue;
      const kind = v === high ? 'HW' : 'LW', previous = events.at(-1);
      if (previous?.[2] === kind) {
        if (kind === 'HW' ? v <= previous[1] : v >= previous[1]) continue;
        events.pop();
      }
      events.push([t,v,kind]);
    }
    return events;
  }

  function state({tide, weather}, now) {
    const fresh = (t, limit) => now-t >= -120 && now-t <= limit;
    const meteo = Object.fromEntries(Object.entries(weather || {}).filter(([,v]) =>
      Number.isFinite(v?.value) && fresh(v.time,v.model ? 3000 : 5400)));
    const valid = fresh(tide?.fetched,21600);
    const forecast = valid ? tide.forecast : [];
    const observed = (tide?.observed || []).filter(p => p[0] <= now && now-p[0] <= 21600);
    const measured = fresh(observed.at(-1)?.[0],2400) ? observed.at(-1) : null;
    const change = measured ? measured[1]-height(observed,measured[0]-1800) : NaN;
    const trend = !Number.isFinite(change) ? null : Math.abs(change)<3 ? 0 : Math.sign(change);
    const official = valid && fresh(tide.issued,21600) && tide.extremes.some(p => p[0]>now);
    const events = official ? tide.extremes : approximate(forecast);
    const prev = events.filter(p => p[0]<=now).at(-1);
    const future = events.filter(p => p[0]>now && p[0]-now<=18*3600);
    const next = future.find(p => p[0]-now<=36000);
    const turns = future.filter((p,i) => i === future.findIndex(q => p[2]===q[2])).slice(0,2);
    const turning = events.find(p => Math.abs(p[0]-now)<=480);
    const delta = height(forecast,now+1200)-height(forecast,now-1200);
    const flow = next ? (next[2]==='HW' ? 1 : -1) :
      measured && now-measured[0]<=1200 && trend ? trend : Math.abs(delta)>=3 ? Math.sign(delta) : 0;
    let normalized = NaN;
    if (prev && next && next[2]!==prev[2] && next[0]-prev[0]<39600) {
      const progress = .5-.5*Math.cos(Math.PI*(now-prev[0])/(next[0]-prev[0]));
      normalized = flow>0 ? progress : 1-progress;
    }
    const scene = {sun:sun(now), tide:normalized};
    for (const k of ['wind','wave','cloud','rain']) scene[k] = meteo[k]?.value ?? NaN;
    return {now, meteo, observed, forecast, measured, trend, flow, turning, turns, scene,
      official, predicted:height(forecast,now), fetched:valid ? tide.fetched : null,
      astronomical:valid && tide.model==='astronomisch',
      surge:valid && fresh(tide.issued,1800) ? tide.surge : NaN};
  }
  const api = {height, state, sun};
  if (typeof window !== 'undefined') window.astraTide = api;
  if (typeof module !== 'undefined') module.exports = api;
})();
