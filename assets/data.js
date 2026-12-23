/* Astra Getij · Rijkswaterstaat WaterWebservices, Hydro Meteo Centrum and Open-Meteo.
 * The scheduled Node job obtains official curves and turns. The browser reads
 * that snapshot and fetches the latest station readings and weather directly.
 * All timestamps are Unix seconds. Tide heights are centimetres relative to NAP.
 */
(() => {
  'use strict';
  const browser = typeof window !== 'undefined';
  const rws = 'https://ddapi20-waterwebservices.rijkswaterstaat.nl/ONLINEWAARNEMINGENSERVICES/';
  const hmcURL = 'https://waterberichtgeving.rws.nl/dynamisch/hmc-api/getij.json';
  const airURL = 'https://api.open-meteo.com/v1/forecast?latitude=52.07&longitude=4.22&current=temperature_2m,wind_speed_10m,wind_direction_10m,precipitation,cloud_cover&timeformat=unixtime&wind_speed_unit=ms';
  const seaURL = 'https://marine-api.open-meteo.com/v1/marine?latitude=52.09&longitude=4.18&current=wave_height,sea_surface_temperature&timeformat=unixtime&cell_selection=sea';
  const mirror = 'https://raw.githubusercontent.com/rpg86x/astra-getij/readings/latest.json';
  const stations = ['hoekvanholland.lagelicht', 'hollandsekust.zuid.alpha', 'hollandsekust.zuid.windparkzuid'];
  const labels = ['Hoek van Holland · Lage Licht', 'Hollandse Kust Zuid · Alpha', 'Hollandse Kust Zuid · Windpark Zuid'];
  const quantities = ['WINDSHD', 'WINDRTG', 'T', 'Hm0'];
  const filter = "(CODE='scheveningen' AND GROOTHEIDCODE='WATHTE' AND HOEDANIGHEIDCODE='NAP' AND WAARDEBEPALINGSMETHODECODE='other:F007') OR " +
    "(CODE IN ('" + stations.join("','") + "') AND GROOTHEIDCODE IN ('" + quantities.join("','") + "'))";
  const wfsURL = 'https://geo.rijkswaterstaat.nl/services/ogc/hws/DDAPI20/ows?SERVICE=WFS&VERSION=2.0.0&REQUEST=GetFeature&TYPENAMES=DDAPI20:locatiesmetlaatstewaarneming&outputFormat=application%2Fjson&count=80&CQL_FILTER=' + encodeURIComponent(filter).replace(/'/g, '%27');

  const clock = () => Math.floor(Date.now() / 1000);
  const epoch = s => typeof s === 'string' && /(?:Z|[+-]\d\d:\d\d)$/.test(s) ? Date.parse(s) / 1000 : NaN;
  const list = a => Array.isArray(a) ? a : [];
  const sorted = map => [...map.values()].sort((a, b) => a[0] - b[0]);
  const level = v => Number.isFinite(v) && Math.abs(v) < 2000;
  const within = (value, lo, hi) => Number.isFinite(value) && value >= lo && value <= hi;

  async function json(url, body, timeout = browser ? 4800 : 8500) {
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), timeout);
    try {
      const options = {signal: controller.signal, credentials: 'omit', cache: 'no-store', referrerPolicy: 'no-referrer'};
      if (body) Object.assign(options, {method: 'POST', headers: {'Content-Type':'application/json'}, body: JSON.stringify(body)});
      const response = await fetch(url, options);
      if (!response.ok || Number(response.headers.get('content-length')) > 5000000) return null;
      const value = await response.json();
      return value && typeof value === 'object' && !Array.isArray(value) ? value : null;
    } catch {
      return null; // Each upstream is independent. A partial report is still useful.
    } finally {
      clearTimeout(timer);
    }
  }

  function tideRequest(now) {
    const base = Math.floor(now / 600) * 600;
    // RWS requests use fixed MET throughout the year. Responses include offset.
    const stamp = hours => new Date((base + (hours + 1) * 3600) * 1000).toISOString().replace('Z', '+01:00');
    return {
      Locatie: {Code:'scheveningen'},
      AquoPlusWaarnemingMetadata: {AquoMetadata: {
        Compartiment:{Code:'OW'}, Eenheid:{Code:'cm'}, Grootheid:{Code:'WATHTE'}, Hoedanigheid:{Code:'NAP'}
      }},
      Periode: {Begindatumtijd:stamp(-12), Einddatumtijd:stamp(42)}
    };
  }
  const stationRequest = {
    LocatieLijst: stations.map(Code => ({Code})),
    AquoPlusWaarnemingMetadataLijst: quantities.map(Code => ({AquoMetadata:{Grootheid:{Code}, ProcesType:'meting'}}))
  };

  function coversDay(rows, now) {
    let last = now;
    for (const [t] of rows) {
      if (t <= now) continue;
      if (t - last > 1800) return false;
      if (t >= now + 86400) return true;
      last = t;
    }
    return false;
  }

  function parseTide(water, hmc, now) {
    const bins = new Map(['meting', 'verwachting', 'astronomisch'].map(k => [k, new Map()]));
    for (const row of list(water?.WaarnemingenLijst)) {
      const m = row?.AquoMetadata;
      if (row?.Locatie?.Code !== 'scheveningen' || m?.Grootheid?.Code !== 'WATHTE' ||
          m.Compartiment?.Code !== 'OW' || m.Eenheid?.Code !== 'cm' || m.Hoedanigheid?.Code !== 'NAP' ||
          m.Groepering?.Code !== '' || m.Typering?.Code !== 'NVT' || m.WaardeBewerkingsMethode?.Code !== 'NVT') continue;
      const bin = bins.get(m.ProcesType);
      if (!bin) continue;
      for (const v of list(row.MetingenLijst)) {
        const t = epoch(v?.Tijdstip), cm = v?.Meetwaarde?.Waarde_Numeriek;
        if (!['00','06','07','90'].includes(v?.WaarnemingMetadata?.Kwaliteitswaardecode) || !level(cm)) continue;
        if (within(t, now - 13 * 3600, m.ProcesType === 'meting' ? now : now + 43 * 3600)) bin.set(t, [t, cm]);
      }
    }
    const observed = sorted(bins.get('meting'));
    const predicted = sorted(bins.get('verwachting')), astro = sorted(bins.get('astronomisch'));
    const useAstro = !coversDay(predicted, now) && coversDay(astro, now);
    const forecast = useAstro ? astro : predicted.some(([t]) => t > now) ? predicted : [];
    const tide = {station:'Scheveningen', fetched:now, observed, forecast, extremes:[],
                  model:useAstro ? 'astronomisch' : 'verwachting'};
    const site = hmc?.locaties?.SCHE, issued = epoch(hmc?.timestamp);
    if (site && within(issued, now - 7200, now + 300)) {
      tide.issued = issued; // File creation time. HMC does not timestamp the latest gauge reading.
      if (level(site.actueel?.opzet_cm)) tide.surge = site.actueel.opzet_cm;
      if (level(site.actueel?.waterstand_cm_nap)) tide.latest = site.actueel.waterstand_cm_nap;
      const turns = new Map();
      for (const e of Object.values(site.extremen || {})) {
        const event = useAstro ? e?.astro : e?.hmc;
        const t = event?.epoch, cm = event?.waterstand_cm_nap;
        if (['LW','HW'].includes(e?.type) && level(cm) && within(t, issued - 4*86400, issued + 6*86400))
          turns.set(t, [t, cm, e.type]);
      }
      tide.extremes = sorted(turns);
    }
    if (!forecast.length) tide.model = tide.extremes.length || level(tide.latest) ? 'hmc' : 'meting';
    return observed.length || forecast.length || tide.extremes.length || level(tide.latest) ? tide : null;
  }

  // m/s, degrees from north, metres, °C, °C, percent, mm/h.
  const ranges = {wind:[0,80], direction:[0,360], wave:[0,35], sea:[-3,40], air:[-50,60], cloud:[0,100], rain:[0,500]};
  function record(out, key, value, time, station, model, now, preferred = false) {
    const previous = out[key];
    if (!within(value, ...ranges[key]) || !within(time, now - (model ? 3000 : 5400), now + 120)) return;
    if (previous && (previous.model !== model ? model :
        previous.time > time || (previous.time === time && !preferred))) return;
    out[key] = {value, time, station, model};
  }
  function reading(out, code, quantity, unit, medium, method, datum, height, time, value, now) {
    const i = stations.indexOf(code);
    if (i < 0 || !Number.isFinite(value)) return;
    const add = (key, val) => record(out, key, val, time, labels[i], false, now, i === 0 ? height === '0' : i === 1);
    if (i === 0 && medium === 'LT') {
      // Ten-minute mean corrected for height, not a gust.
      if (quantity === 'WINDSHD' && method === 'other:F136' && unit === 'm/s') add('wind', value);
      if (quantity === 'WINDRTG' && method === 'other:F034' && unit === 'graad' && datum === 'WARNDN') add('direction', value);
    } else if (i > 0 && medium === 'OW') {
      if (quantity === 'Hm0' && unit === 'cm') add('wave', value / 100);
      if (quantity === 'T' && unit === 'oC') add('sea', value);
    }
  }
  function observations(data, now) {
    const out = {};
    if (data?.Succesvol !== true) return out;
    for (const row of list(data.WaarnemingenLijst)) {
      const m = row?.AquoMetadata;
      if (m?.ProcesType !== 'meting') continue;
      for (const v of list(row.MetingenLijst)) {
        const q = v?.WaarnemingMetadata;
        if (q?.Kwaliteitswaardecode !== '00') continue;
        reading(out, row.Locatie?.Code, m.Grootheid?.Code, m.Eenheid?.Code, m.Compartiment?.Code,
          m.WaardeBepalingsMethode?.Code, m.Hoedanigheid?.Code, q.Bemonsteringshoogte,
          epoch(v.Tijdstip), v.Meetwaarde?.Waarde_Numeriek, now);
      }
    }
    return out;
  }

  function estimates(out, data, sea, now) {
    const u = data?.current_units, v = data?.current;
    if (!v || u?.time !== 'unixtime' || data.utc_offset_seconds !== 0) return;
    const name = sea ? 'Open-Meteo · Noordzee' : 'Open-Meteo · Kijkduin';
    function add(source, key, unit, scale = 1) {
      if (u[source] === unit && Number.isFinite(v[source]))
        record(out, key, v[source] * scale, v.time, name, true, now);
    }
    if (sea) {
      add('wave_height', 'wave', 'm');
      add('sea_surface_temperature', 'sea', '°C');
    } else {
      add('temperature_2m', 'air', '°C');
      add('wind_speed_10m', 'wind', 'm/s');
      add('wind_direction_10m', 'direction', '°');
      add('cloud_cover', 'cloud', '%');
      if (u.interval === 'seconds' && within(v.interval, 1, 3600)) add('precipitation', 'rain', 'mm', 3600 / v.interval);
    }
  }

  async function collect(retry = true) {
    const [water, hmc, meteo] = await Promise.all([
      json(rws + 'OphalenWaarnemingen', tideRequest(clock()), 5250),
      json(hmcURL, null, 5250),
      json(rws + 'OphalenLaatsteWaarnemingen', stationRequest, 5250)
    ]);
    const now = clock();
    const report = {tide:parseTide(water, hmc, now), weather:observations(meteo, now)};
    if (retry && !report.tide?.forecast.length) {
      await new Promise(resolve => setTimeout(resolve, 350));
      const second = await collect(false);
      if (second.tide && (!report.tide || second.tide.forecast.length)) report.tide = second.tide;
      Object.assign(report.weather, second.weather);
    }
    return report;
  }

  function snapshotTide(raw, now) {
    if (raw?.station !== 'Scheveningen' || !within(raw.fetched, now - 21600, now + 120) ||
        !['verwachting','astronomisch','hmc','meting'].includes(raw.model)) return null;
    const rows = (items, turns = false) => {
      const byTime = new Map();
      for (const row of list(items)) {
        if (!Array.isArray(row) || !within(row[0], now - 7*86400, now + 7*86400) || !level(row[1])) continue;
        if (turns && !['HW','LW'].includes(row[2])) continue;
        byTime.set(row[0], row.slice(0, turns ? 3 : 2));
      }
      return sorted(byTime);
    };
    const tide = {station:raw.station, fetched:raw.fetched, model:raw.model,
                  observed:rows(raw.observed).filter(([t]) => t <= now),
                  forecast:rows(raw.forecast), extremes:[]};
    if (within(raw.issued, now - 21600, now + 120)) {
      tide.issued = raw.issued;
      tide.extremes = rows(raw.extremes, true);
      if (level(raw.latest)) tide.latest = raw.latest;
      if (level(raw.surge)) tide.surge = raw.surge;
    }
    return tide.observed.length || tide.forecast.length || tide.extremes.length || level(tide.latest) ? tide : null;
  }

  async function snapshot() {
    // The readings branch is refreshed independently of the static site.
    const remote = await json(mirror, null, 4200);
    const now = clock();
    let source = remote, tide = snapshotTide(remote?.tide, now);
    if (!tide || !tide.forecast.length || now - tide.fetched > 1200) {
      const local = await json('./data/latest.json', null, 3500);
      const backup = snapshotTide(local?.tide, now);
      if (backup && (!tide || backup.fetched > tide.fetched || (!tide.forecast.length && backup.forecast.length))) {
        source = local;
        tide = backup;
      }
    }
    const weather = {};
    for (const key of Object.keys(ranges)) {
      const v = source?.weather?.[key];
      if (typeof v?.station === 'string' && typeof v.model === 'boolean')
        record(weather, key, v.value, v.time, v.station, v.model, now);
    }
    return {tide, weather};
  }

  // DDAPI20 WFS exposes only the last observation per series. Its current
  // GeoJSON feed labels fixed MET times with Z. Confirm that anomaly against
  // at least two active stations in the same response before subtracting 1h.
  // Never apply it to the REST series, HMC timestamps or server timeStamp.
  function appendLatest(report, geo, now) {
    const created = epoch(geo?.timeStamp);
    if (!within(created, now - 1200, now + 120)) return;
    const rows = list(geo.features).map(f => f?.properties).filter(p => p?.KWALITEITSWAARDE_CODE === '00');
    const future = new Set(rows.filter(p =>
      within(epoch(p.TIJDSTIP_LAATSTE_METING) - created, 300, 3600)).map(p => p.CODE));
    if (future.size < 2) return;
    for (const p of rows) {
      const time = epoch(p.TIJDSTIP_LAATSTE_METING) - 3600, value = p.WAARDE_LAATSTE_METING;
      if (!within(time, created - 2400, created) || time > now) continue;
      if (p.CODE === 'scheveningen' && p.GROOTHEIDCODE === 'WATHTE' && p.HOEDANIGHEIDCODE === 'NAP' &&
          p.COMPARTIMENTCODE === 'OW' && p.EENHEIDCODE === 'cm' && p.WAARDEBEPALINGSMETHODECODE === 'other:F007' &&
          p.WAARDEBEWERKINGSMETHODECODE === 'NVT' && p.TYPERINGCODE === 'NVT' && level(value)) {
        if (!report.tide) report.tide = {station:'Scheveningen', fetched:now, observed:[], forecast:[], extremes:[], model:'meting'};
        const series = report.tide.observed;
        if (!series.length || series[series.length - 1][0] < time) series.push([time, value]);
      } else {
        reading(report.weather, p.CODE, p.GROOTHEIDCODE, p.EENHEIDCODE, p.COMPARTIMENTCODE,
          p.WAARDEBEPALINGSMETHODECODE, p.HOEDANIGHEIDCODE, String(p.BEMONSTERINGSHOOGTE), time, value, now);
      }
    }
  }

  async function fetchCoast() {
    const [report, geo, air, sea] = await Promise.all([
      browser ? snapshot() : collect(), browser ? json(wfsURL) : null, json(airURL), json(seaURL)
    ]);
    const now = clock();
    if (geo) appendLatest(report, geo, now);
    estimates(report.weather, air, false, now);
    estimates(report.weather, sea, true, now);
    return report;
  }

  if (browser) window.fetchCoast = fetchCoast;
  if (typeof module !== 'undefined') module.exports = {fetchCoast};
})();
