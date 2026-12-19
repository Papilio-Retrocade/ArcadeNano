// usage: node obsaudio.mjs <env file> <seconds> [source]   prints peak/avg levels (dBFS) of an OBS input
import fs from 'node:fs';
const [envFile, secs = '8', source = 'HDMI_source'] = process.argv.slice(2);
const env = Object.fromEntries(fs.readFileSync(envFile, 'utf8').split(/\r?\n/).filter(l => l.includes('=') && !l.startsWith('#')).map(l => { const i = l.indexOf('='); return [l.slice(0, i).trim(), l.slice(i + 1).trim()]; }));
const { default: OBSWebSocket, EventSubscription } = await import('file:///C:/development/papilio-works/plans/video-pipeline-poc/node_modules/obs-websocket-js/dist/json.js');
const obs = new OBSWebSocket();
await obs.connect(env.OBS_WS_URL, env.OBS_WS_PASSWORD, { eventSubscriptions: EventSubscription.All | EventSubscription.InputVolumeMeters });
const db = v => v > 0 ? 20 * Math.log10(v) : -100;
let n = 0, peak = 0, sum = 0, names = new Set(), rows = [];
obs.on('InputVolumeMeters', e => {
  for (const inp of e.inputs) {
    names.add(inp.inputName);
    if (inp.inputName !== source) continue;
    const ch = inp.inputLevelsMul || [];
    const p = Math.max(0, ...ch.map(c => c[1] || 0)), m = Math.max(0, ...ch.map(c => c[0] || 0));
    n++; peak = Math.max(peak, p); sum += m; rows.push(p);
  }
});
await new Promise(r => setTimeout(r, Number(secs) * 1000));
await obs.disconnect();
console.log('inputs seen:', [...names].join(', '));
if (!n) console.log('no meter data for', source);
else {
  rows.sort((a, b) => a - b);
  const med = rows[Math.floor(rows.length / 2)];
  console.log(`samples ${n}  peak ${db(peak).toFixed(1)} dBFS  median-peak ${db(med).toFixed(1)} dBFS  avg-magnitude ${db(sum / n).toFixed(1)} dBFS`);
}
