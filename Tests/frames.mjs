import assert from 'node:assert/strict';
import {identify} from '../tools/frames.mjs';
const e={type:'frames',restHz:17906,symbols:[-4,-1,-2,1,-2,4],repeats:8,frames:10};
assert.equal(identify(e).tag,'A');
assert.equal(identify({...e,restHz:17859,symbols:[-2,-4,-4,-4,-2,4]}).tag,'B');
for(const change of [{restHz:18200},{repeats:5},{symbols:[1,1,1,1,1,1]}]){
  assert.equal(identify({...e,...change}).tag,'unknown');
}
for(const type of ['hop','tone','impact']) assert.equal(identify({type}).tag,undefined);
