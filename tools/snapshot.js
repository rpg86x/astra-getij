#!/usr/bin/env node
'use strict';

// Node 20+. Atomic output makes a failed poll safe to retry.
const {mkdirSync, writeFileSync, renameSync} = require('node:fs');
const {dirname} = require('node:path');
const assert = require('node:assert/strict');
const {fetchCoast} = require('../assets/data.js');

async function main() {
  const file = process.argv[2] || 'data/latest.json';
  const report = await fetchCoast();
  const {tide, weather} = report;
  const now = Math.floor(Date.now()/1000);
  assert(tide && tide.station === 'Scheveningen', 'No Scheveningen data');
  assert(Number.isFinite(tide.fetched) && Math.abs(tide.fetched - now) < 120, 'Incorrect collection time');
  assert(['verwachting','astronomisch'].includes(tide.model), 'No usable tidal prediction');
  for (const series of [tide.observed, tide.forecast, tide.extremes]) {
    let last = 0;
    for (const [time, height, type] of series) {
      assert(Number.isFinite(time) && time > last && Number.isFinite(height) && Math.abs(height) < 1000, 'Invalid tide row');
      if (series === tide.extremes) assert(type === 'HW' || type === 'LW');
      last = time;
    }
  }
  // An individual sensor or the HMC table may be down. The main curve must
  // still cover now through the next day, with no gaps wider than 20 minutes.
  let previous = tide.forecast.filter(([time]) => time <= now).at(-1)?.[0];
  assert(Number.isFinite(previous) && now - previous <= 1200, 'No current forecast');
  for (const [time] of tide.forecast) {
    if (time <= previous) continue;
    assert(time - previous <= 1200, 'Gap in forecast');
    previous = time;
    if (previous >= now + 86400) break;
  }
  assert(previous >= now + 86400, 'Short forecast');
  assert(!tide.observed.length || tide.observed.at(-1)[0] <= now, 'Future observation');
  for (const reading of Object.values(weather)) {
    assert(Number.isFinite(reading.time) && Number.isFinite(reading.value));
    assert(typeof reading.station === 'string' && typeof reading.model === 'boolean');
  }
  const temp = file + '.' + process.pid + '.tmp';
  mkdirSync(dirname(file), {recursive:true});
  writeFileSync(temp, JSON.stringify(report) + '\n', {flag:'wx'});
  renameSync(temp, file);
  console.log(new Date(tide.fetched * 1000).toISOString(), tide.station, tide.model,
              tide.observed.length, 'observations,', tide.forecast.length, 'predictions,',
              tide.extremes.length, 'turns, weather fields', Object.keys(weather).join(', '));
}

main().catch(error => { console.error(error.message); process.exitCode = 1; });
