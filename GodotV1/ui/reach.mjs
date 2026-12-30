import {at,unit,requireRule} from '../engine/core.mjs'
import {canHit,targets,power} from '../engine/combat.mjs'
import {same} from '../engine/hex.mjs'

// Reuse the combat rules on a temporary board, vacating the origin of a
// moving piece. Empty ground indicates reach, rings indicate legal targets.
export function reach(g,id,pos){
  const actor=unit(g,id)
  requireRule(actor&&g.map.has(pos)&&(!at(g,pos)||same(actor.pos,pos)),'无效的射程起点')
  const u={...actor,pos}
  const board=g.board.map(t=>t===actor?u:t)
  const projected={...g,board}
  const cells=[]
  if(u.pattern!=='none'&&power(u)>0){
    for(const x of g.map.cells){
      const t=at(projected,x)??{pos:x,owner:1-u.owner,type:'minion'}
      if(canHit(projected,u,t))cells.push(x)
    }
  }
  return {cells,targets:targets(projected,u).map(t=>t.id)}
}
