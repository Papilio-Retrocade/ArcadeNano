// usage: node obsshot.mjs <env file> <out.png> [source]
import fs from 'node:fs';
const [envFile, out, source = 'Video Capture Device 2'] = process.argv.slice(2);
const env = Object.fromEntries(fs.readFileSync(envFile, 'utf8').split(/\r?\n/).filter(l => l.includes('=') && !l.startsWith('#')).map(l => { const i = l.indexOf('='); return [l.slice(0, i).trim(), l.slice(i + 1).trim()]; }));
const { default: OBSWebSocket } = await import('file:///C:/development/papilio-works/plans/video-pipeline-poc/node_modules/obs-websocket-js/dist/json.js');
const obs = new OBSWebSocket();
await obs.connect(env.OBS_WS_URL, env.OBS_WS_PASSWORD);
const r = await obs.call('GetSourceScreenshot', { sourceName: source, imageFormat: 'png', imageWidth: 1280, imageHeight: 720 });
fs.writeFileSync(out, Buffer.from(r.imageData.split(',')[1], 'base64'));
await obs.disconnect();
console.log('saved', out);
