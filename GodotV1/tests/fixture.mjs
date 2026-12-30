import {cards,createGame,config,place,zone,transfer} from '../engine/core.mjs'
export function game(a=[],b=[],opts={}){
  const cfg=structuredClone(config)
  Object.entries(opts).forEach(([k,v])=>Object.assign(cfg[k],v))
  return createGame([a,b].map(ids=>ids.map(id=>cards[id]?id:'minion_'+id)),{cfg,seed:23})
}
export function take(g,p,part){
  const c=zone(g,p,'deck').find(c=>c.defId.endsWith(part))
  transfer(g,c,'hand',true)
  return c.id
}
export function put(g,p,id,pos){
  const u=place(g,zone(g,p,'deck').find(c=>c.defId.endsWith(id)),pos)
  u.born=-1
  return u
}
