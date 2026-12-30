import {unit,emit,def} from './core.mjs'
export function victory(g){
  if(g.result) return g.result
  const lost=g.players.map(p=>{
    if(unit(g,'x'+p.owner).health===0) return 'crystal'
    if(p.board.some(id=>!g.instances[id].token)) return null
    for(const z of ['deck','hand']) for(const id of p[z])
      if(g.cfg.capacity[def(g,g.instances[id]).type]) return null
    return 'exhaustion'
  })
  if(!lost.some(Boolean)) return null
  let winner=lost[0]&&lost[1]?null:lost[0]?1:0
  if(winner===null&&g.cfg.tie==='crystalFirst'&&lost[0]!==lost[1])
    winner=lost[0]==='crystal'?1:0
  g.result={winner,lost,reason:winner===null?'draw':lost[1-winner]}
  emit(g,'result',g.result)
  return g.result
}
