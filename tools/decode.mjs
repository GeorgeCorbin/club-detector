import {identify} from "./frames.mjs";
// Adapt Club Scan's 48 kHz, 96-sample stride export to OSSTagLab's tone track.
import {readFileSync} from 'node:fs';
import {classify} from '../vendor/osstaglab/tag-decoder.js';
const [header,...rows]=readFileSync(process.argv[2],'utf8').trim().split(/\r?\n/);
if(header!=='approx_seconds,peak_Hz,peak_dBFS,dB_over_band_average') throw Error('Expected Compare Clubs CSV');
const hz=rows.map(line=>{
  const [,f,level,contrast]=line.split(',').map(Number);
  return level>=-65 && contrast>=11 && f>=17000 && f<=20200 ? f : NaN;
});
// No impact-band measurements were stored. Never infer ball contact from this export.
const events=classify({hz:Float64Array.from(hz),hopMs:2,startMs:0,impactDb:undefined});
console.log(JSON.stringify(events.map(identify),null,2));
