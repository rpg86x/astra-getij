'use strict';
const {test} = require('node:test');
const assert = require('node:assert/strict');
const {state, height} = require('../assets/tide.js');
const now = 1800000000;
const tide = {station:'Scheveningen', model:'verwachting', issued:now, fetched:now,
  observed:[[now-2400,-44],[now-600,-32]],
  forecast:[[now-600,-32],[now,-23],[now+600,-14]],
  extremes:[[now-7200,-90,'LW'],[now+10800,125,'HW'],[now+36000,-83,'LW']]};
test('phase follows the next turn, trend follows the gauge',()=>{
  const rising = state({tide},now);
  assert.equal(rising.flow,1);
  assert.equal(rising.trend,1);
  assert.deepEqual(rising.turns,tide.extremes.slice(1));
  assert.equal(state({tide:{...tide,observed:[[now-1800,10],[now,1]]}},now).trend,-1);
  assert.equal(state({tide:{...tide,observed:[[now-1800,10],[now,9]]}},now).trend,0);
  assert.equal(state({tide},now+10860).turning[2],'HW');
  assert.equal(state({tide},now+12000).flow,-1);
});
test('age limits are applied even when refresh fails',()=>{
  assert.equal(state({tide},now+1801).measured,null);
  assert.deepEqual(state({tide},now+21601).turns,[]);
  assert.equal(state({tide},now+21601).flow,0);
  const weather = {wind:{time:now,model:false,value:9},air:{time:now,model:true,value:11}};
  assert.deepEqual(Object.keys(state({weather},now+3001).meteo),['wind']);
  assert.deepEqual(state({weather},now+5401).meteo,{});
});
test('missing data remains missing',()=>{
  assert.ok(Number.isNaN(height([[now-1800,1],[now,3]],now-900)));
  assert.equal(height(tide.forecast,now+300),-18.5);
  assert.ok(Number.isNaN(state({},now).predicted));
  assert.equal(state({},now).trend,null);
});
