import {random} from '../../engine/core.mjs'
import {bonus,keys} from './arena.mjs'

// Cap increments independently of candidate prices. Sample identical matchups
// for the two policies and keep all ten unordered comparisons per seed.
export function trades(seed){
  const rng={rng:{state:(seed^0x79a2e15d)>>>0}},out=[]
  const maxDelta=[3,6,2,2,3]
  const draw=i=>1+Math.floor(random(rng)*maxDelta[i])
  for(let i=0;i<keys.length;i++)for(let j=i+1;j<keys.length;j++)
    out.push({id:''+i+j,left:bonus(i,draw(i)),right:bonus(j,draw(j))})
  return out
}
