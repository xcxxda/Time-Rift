import {newGame,engine} from '../engine/game.mjs'
import {unit,config} from '../engine/core.mjs'
import {decide,decks} from '../ai/policy.mjs'
export function play(a,b,seed,options={}){
  const sides=[decks[a],decks[b]]
  const g=newGame(sides.map(s=>s.cards),{seed,...options})
  const limit=g.cfg.simulation.roundLimit
  while(!g.result&&g.round<=limit){
    if(g.phase==='COMBAT_RESOLUTION'){
      const p=unit(g,g.order[0]).owner
      engine.attack(g,p,decide(g,p,sides[p].pressure))
    }else{
      const choices=sides.map((s,p)=>decide(g,p,s.pressure))
      for(const p of options.reverse?[1,0]:[0,1])engine.submit(g,p,choices[p])
    }
  }
  return g
}
