(() => {
  'use strict';
  const $ = id => document.getElementById(id);
  const put = (id, text) => { if ($(id).textContent !== text) $(id).textContent = text; };
  const labels = {
    donate:['Doneer','Donate'], measured:['Meting','Observed'], prediction:['Verwachting','Forecast'],
    details:['Kustgegevens','Coastal data'], refresh:['Verversen','Refresh'], refreshing:['Ophalen…','Updating…'],
    mac:['Download voor Mac','Download for Mac'], coffee:['Trakteer op koffie','Buy me a coffee'],
    notice:['De getijverwachting geldt voor Scheveningen. Golven op zee kunnen afwijken van de branding bij Kijkduin. Gebruik deze weergave niet voor navigatie of zwemveiligheid.',
      'Tides are forecast for Scheveningen. Offshore waves can differ from the surf at Kijkduin. Do not rely on this display for navigation or swimming decisions.'],
    desc:['Alle tijden zijn lokaal voor de Nederlandse kust. De waterstand staat in centimeters ten opzichte van NAP. De getijfase volgt de verwachte keerpunten. De trend vergelijkt de laatste meting met die van een half uur eerder.',
      'Times are local to the Dutch coast. Water levels are in centimetres relative to NAP, the Dutch vertical datum. Tide phases follow predicted high and low tides. The trend compares the latest observation with the one half an hour earlier.'],
    high:['Hoogwater','High tide'], low:['Laagwater','Low tide'], rise:['Vloed','Flood tide'], set:['Eb','Ebb tide'],
    rising:['Het water komt op','The water is rising'], falling:['Het water zakt','The water is falling'],
    flat:['Gemeten peil vrijwel gelijk','Little change in measured level'],
    oppositeUp:['Het peil stijgt nog','The measured level is still rising'],
    oppositeDown:['Het peil daalt nog','The measured level is still falling'],
    waiting:['Getij laden','Loading tides'], unavailable:['Geen getijdata','Tides unavailable'],
    unknown:['Getijfase onzeker','Tide uncertain'], stale:['Geen recente meting','No recent reading'],
    noData:['Geen recente gegevens','No recent data'], measuredAt:['gemeten om','observed at'],
    wind:['Wind','Wind'], wave:['Golven op zee','Offshore waves'], sea:['Zeewater','Sea temperature'],
    air:['Lucht','Air temperature'], cloud:['Bewolking','Cloud cover'], rain:['Neerslag','Precipitation'],
    model:['model','model'], pause:['Animatie pauzeren','Pause animation'], play:['Animatie hervatten','Resume animation'],
    full:['Volledig scherm','Full screen'], shrink:['Volledig scherm verlaten','Exit full screen'],
    close:['Sluiten','Close'], astro:['Astronomisch getij','Astronomical tide'],
    expected:['verwacht','expected'], surge:['Verschil met het astronomisch getij','Difference from the astronomical tide'],
    gauge:['Waterstand','Water level'], approx:['Geschatte tijden uit de getijcurve','Times estimated from the tide curve'],
    turnsMissing:['Geen keerpunten beschikbaar','No high or low tides available'],
    fetched:['Getij opgehaald om','Tides retrieved at'], retry:['Automatisch opnieuw over enkele minuten','Retrying automatically in a few minutes']
  };
  let saved;
  try { saved = localStorage.getItem('astra-getij-language'); } catch {}
  const requested = new URL(location.href).searchParams.get('lang');
  let lang = ((['nl','en'].includes(requested) ? requested : saved) === 'en') ? 'en' : 'nl';
  const tr = (nl,en) => lang==='nl' ? nl : en;
  const t = key => tr(...labels[key]);
  const now = () => Math.floor(Date.now()/1000);
  const format = opts => new Intl.DateTimeFormat(tr('nl-NL','en-GB'), {timeZone:'Europe/Amsterdam',...opts});
  const timeFormat = format({hour:'2-digit',minute:'2-digit',hourCycle:'h23'});
  const time = stamp => timeFormat.format(stamp*1000);
  const date = stamp => format({weekday:'long',day:'numeric',month:'long'}).format(stamp*1000);
  const numeric = (v,places=1) => v.toFixed(places).replace('.',tr(',','.'));
  const nap = value => (value>0 ? '+' : value<0 ? '−' : '')+Math.abs(Math.round(value))+' cm NAP';
  const gap = '  ·  ';
  const icon = key => '<svg aria-hidden="true"><use href="#'+key+'"/></svg>';
  function duration(seconds) {
    const m = Math.max(1,Math.ceil(seconds/60));
    return tr('over ','in ')+(m>=60 ? Math.floor(m/60)+tr(' u ',' h ') : '')+
      (m%60 ? m%60+' min' : '');
  }

  const panel = $('panel');
  let report = {}, state, busy = false, first = true, lastRequest = 0, lastMinute = 0;
  let scene;
  try { scene = window.astraSea($('water')); } catch { $('pause').hidden = true; }
  let paused = matchMedia('(prefers-reduced-motion: reduce)').matches;
  matchMedia('(prefers-reduced-motion: reduce)').addEventListener?.('change',e => { if (paused!==e.matches) toggleMotion(); });
  scene?.pause(paused);

  function title(s) {
    const {turning,flow,measured,trend,predicted} = s;
    let heading, detail, arrow = '';
    if (turning) {
      heading = t(turning[2]==='HW' ? 'high' : 'low');
      detail = tr('Verwacht rond ','Expected around ')+time(turning[0]);
    } else if (flow) {
      heading = t(flow>0 ? 'rise' : 'set');
      arrow = icon(flow>0 ? 'rise' : 'set');
      if (trend===flow) detail = t(flow>0 ? 'rising' : 'falling');
      else {
        heading = tr(heading+' verwacht',heading+' expected');
        detail = trend===null ? (measured ? tr('Te weinig metingen voor een trend','Not enough readings for a trend') : t('stale')) :
          t(trend===0 ? 'flat' : trend>0 ? 'oppositeUp' : 'oppositeDown');
      }
    } else {
      heading = t(first ? 'waiting' : measured ? 'unknown' : 'unavailable');
      detail = first ? 'Scheveningen' : measured ? t(trend===0 ? 'flat' : 'turnsMissing') : t('retry');
    }
    const markup = heading+arrow;
    if ($('tide').dataset.last!==markup) {
      $('tide').innerHTML = markup;
      $('tide').dataset.last = markup;
      $('tide').className = heading.length>11 ? 'extra' : heading.length>6 ? 'long' : '';
    }
    put('trend',detail);
    const level = measured ? nap(measured[1]) : Number.isFinite(predicted) ? nap(predicted) : '';
    const source = measured ? t('measuredAt')+' '+time(measured[0]) : t(s.astronomical ? 'astro' : 'prediction');
    $('reading').innerHTML = level ? level+'<span>·</span>'+source : '';
  }
  function turns(s) {
    $('turns').innerHTML = s.turns.map(([stamp,value,kind]) => {
      const high = kind==='HW';
      return '<div class="turn"><div class="turn-label">'+icon(high ? 'rise' : 'set')+
        t(high ? 'high' : 'low')+'<small>'+nap(value)+'</small></div><div class="turn-time"><time>'+
        (s.official ? '' : '≈ ')+time(stamp)+'</time><span>'+duration(stamp-s.now)+'</span></div></div>';
    }).join('') || (first ? '' : t('turnsMissing'));
  }

  function windName(degrees) {
    if (!Number.isFinite(degrees)) return '';
    const names = tr('N NNO NO ONO O OZO ZO ZZO Z ZZW ZW WZW W WNW NW NNW',
      'N NNE NE ENE E ESE SE SSE S SSW SW WSW W WNW NW NNW');
    return names.split(' ')[Math.round(degrees/22.5)%16]+' ';
  }
  function valueOf(key) {
    const m = state.meteo, item = m[key];
    if (!item) return '—';
    const v = item.value;
    if (key==='wind') {
      const deg = m.direction?.model===item.model && Math.abs(m.direction.time-item.time)<=1200 ? m.direction.value : NaN;
      return windName(deg)+Math.round(v*3.6)+' km/h';
    }
    if (key==='wave') return numeric(v,2)+' m';
    if (key==='cloud') return Math.round(v)+'%';
    if (key==='rain') return numeric(v)+' mm/'+tr('u','h');
    return numeric(v)+' °C';
  }
  function sourceOf(item,full) {
    if (!item) return t('noData');
    const station = item.station.replace('Noordzee',tr('Noordzee','North Sea'));
    return (full ? station : station.split(' · ')[0])+
      (item.model ? gap+t('model') : '')+gap+time(item.time);
  }
  function weather(s) {
    const container = $('weather');
    container.replaceChildren();
    for (const [k,symbol] of [['wind','wind'],['wave','sea'],['sea','temp']]) {
      const div = document.createElement('div');
      div.className = 'row';
      div.innerHTML = icon(symbol)+'<span>'+t(k)+'</span><strong>'+valueOf(k)+'</strong><small></small>';
      div.lastChild.textContent = sourceOf(s.meteo[k],false);
      container.append(div);
    }
    put('air',s.meteo.air ? 'Kijkduin '+valueOf('air')+gap+'Open-Meteo'+gap+t('model') : '');
    const model = s.astronomical ? t('astro') : s.forecast.length || s.official ? t('prediction') : s.measured ? t('measured') : t('noData');
    put('status','Rijkswaterstaat'+gap+'Scheveningen'+gap+model+
      (s.fetched && s.now-s.fetched>1800 && s.forecast.length ? ' ('+time(s.fetched)+')' : ''));
  }

  function details(s) {
    put('description',t('desc')+(!s.official && s.turns.length ? ' '+t('approx')+'.' : ''));
    put('surge',Number.isFinite(s.surge) ? t('surge')+' '+nap(s.surge).replace(' NAP','')+' (HMC '+time(report.tide.issued)+').' : '');
    const table = $('table');
    table.replaceChildren();
    function row(name,value,note) {
      const div = document.createElement('div');
      for (const [tag,txt] of [['span',name],['b',value],['small',note]]) {
        const el = document.createElement(tag);
        el.textContent = txt;
        div.append(el);
      }
      table.append(div);
    }
    row(t('gauge'),s.measured ? nap(s.measured[1]) : '—','Scheveningen'+gap+(s.measured ? t('measuredAt')+' '+time(s.measured[0]) : t('stale')));
    for (const k of ['wind','wave','sea','air','cloud','rain']) row(t(k),valueOf(k),sourceOf(s.meteo[k],true));
    put('updated',s.fetched && (s.forecast.length || s.official) ? t('fetched')+' '+time(s.fetched) : t('turnsMissing'));
    $('refresh').disabled = busy;
    $('refresh').querySelector('span').textContent = t(busy ? 'refreshing' : 'refresh');
  }

  function draw() {
    state = window.astraTide.state(report,now());
    lastMinute = Math.floor(state.now/60);
    put('clock',time(state.now));
    put('date',date(state.now));
    title(state);
    turns(state);
    weather(state);
    if (panel.open) details(state);
    scene?.update(state.scene);
    window.astraPlot(state,lang);
  }
  async function refresh() {
    if (busy) return;
    busy = true;
    lastRequest = now();
    if (panel.open) details(state);
    try {
      const next = await window.fetchCoast();
      const old = report.tide, incoming = next.tide;
      // Preserve an unexpired curve if only the direct gauge feed is available.
      if (old?.forecast.length && now()-old.fetched<=21600 &&
          (!incoming?.forecast.length || incoming.fetched<old.fetched)) {
        const last = old.observed.at(-1)?.[0] || 0;
        next.tide = {...old, observed:old.observed.concat((incoming?.observed || []).filter(p=>p[0]>last))};
      }
      report = {tide:next.tide, weather:{...report.weather,...next.weather}};
    } catch { /* The age checks in state() also apply after a failed refresh. */ }
    finally { busy = false; first = false; draw(); }
  }

  const root = document.documentElement;
  let theatre = false, idleTimer;
  const full = () => !!(document.fullscreenElement || document.webkitFullscreenElement || theatre);
  function controls() {
    for (const [id,key,symbol,shortcut] of [
      ['close','close','close-ico','Esc'],['about','details','more','I'],
      ['pause',paused?'play':'pause',paused?'play':'pause-ico','P'],
      ['full',full()?'shrink':'full',full()?'shrink':'expand','F']
    ]) {
      $(id).setAttribute('aria-label',t(key));
      $(id).title = t(key)+' ('+shortcut+')';
      $(id).querySelector('use').setAttribute('href','#'+symbol);
    }
  }
  function language() {
    root.lang = lang;
    document.title = 'Astra Getij · Kijkduin '+tr('en','and')+' Scheveningen';
    document.querySelectorAll('[data-copy]').forEach(el => {el.textContent = t(el.dataset.copy);});
    document.querySelectorAll('[data-lang]').forEach(el => el.setAttribute('aria-pressed',el.dataset.lang===lang));
    controls();
    draw();
  }
  function select(l) {
    lang = l;
    try {
      localStorage.setItem('astra-getij-language',lang);
      const url = new URL(location.href);
      url.searchParams.set('lang',lang);
      history.replaceState(null,'',url);
    } catch {}
    language();
  }
  function awaken() {
    clearTimeout(idleTimer);
    root.classList.remove('idle');
    if (full() && !panel.open) idleTimer = setTimeout(()=>root.classList.add('idle'),3500);
  }
  function resizeMode() {
    controls();
    awaken();
  }
  async function toggleFull() {
    try {
      if (theatre) theatre = false;
      else if (full()) await (document.exitFullscreen || document.webkitExitFullscreen).call(document);
      else await (root.requestFullscreen || root.webkitRequestFullscreen).call(root);
    } catch { theatre = true; }
    $('full').blur();
    resizeMode();
  }
  function toggleInfo() {
    if (panel.open) panel.close();
    else {
      details(state);
      panel.showModal();
      awaken();
    }
  }
  function toggleMotion() {
    paused = !paused;
    scene?.pause(paused);
    controls();
  }
  document.querySelectorAll('[data-lang]').forEach(el => el.onclick = () => select(el.dataset.lang));
  $('about').onclick = $('close').onclick = toggleInfo;
  $('pause').onclick = toggleMotion;
  $('full').onclick = toggleFull;
  $('refresh').onclick = refresh;
  panel.onclose = awaken;
  panel.onclick = e => {
    const box = panel.getBoundingClientRect();
    if (e.target===panel && (e.clientX<box.left || e.clientX>box.right || e.clientY<box.top || e.clientY>box.bottom)) panel.close();
  };
  document.addEventListener('keydown',e => {
    if (e.ctrlKey || e.metaKey || e.altKey || e.repeat) return;
    awaken();
    switch (e.key.toLowerCase()) {
      case 't': select(tr('en','nl')); break;
      case 'r': refresh(); break;
      case 'p': toggleMotion(); break;
      case 'f': if (!panel.open) toggleFull(); break;
      case 'i': toggleInfo(); break;
      case 'escape': if (theatre && !panel.open) toggleFull(); break;
    }
  });
  document.addEventListener('fullscreenchange',resizeMode);
  document.addEventListener('webkitfullscreenchange',resizeMode);
  document.addEventListener('pointermove',awaken);
  document.addEventListener('pointerdown',awaken);
  const poll = () => {
    if (document.hidden) return;
    const stamp = now();
    if (Math.floor(stamp/60)!==lastMinute) draw();
    if (stamp-lastRequest>=300 || stamp<lastRequest) refresh();
  };
  language();
  refresh();
  if (window.ResizeObserver) new ResizeObserver(()=>window.astraPlot(state,lang)).observe($('graph'));
  else window.addEventListener('resize',()=>window.astraPlot(state,lang));
  document.addEventListener('visibilitychange',poll);
  window.addEventListener('online',refresh);
  setInterval(poll,1000);
})();
