// Public rendering data only. Never attach fields to an archived event or game unit.
const fields=['id','pos','owner','type','defId','token','name','pattern','range','health','maxHealth',
  'attack_speed','attack','buff','keywords','equipment','marks','divine','evolved']
function snapshot(u){
  return u && structuredClone(Object.fromEntries(fields.map(k=>[k,u[k]])))
}
const changes=new Set(['attack','counter','damage','shield','heal','gainShield','buff','mark','equip',
  'death','deathrattle','evolve','revive','summon','teleport','move','step','fatigue'])
export function watchBattle(g,announced=()=>[]){
  let pending=[]
  const previous=new Map(g.board.map(u=>[u.id,snapshot(u)]))
  const steps=new Map()
  g.observe=e=>{
    if(e.privateTo!==null)return
    const frame=structuredClone(e)
    if(e.type==='attack'||e.type==='pass')frame.lineup=announced()
    pending.push(frame)
    if(e.type==='kill')frame.pos=previous.get(e.target)?.pos
    if(!changes.has(e.type))return
    const id=e.type==='fatigue'?'x'+e.owner:e.id
    frame.id=id
    frame.before=previous.get(id)??null
    if(e.type==='step')steps.set(id,e.pos)
    if(['move','teleport','death','summon'].includes(e.type))steps.delete(id)
    const u=snapshot(unitAt(id))
    if(u&&steps.has(id))u.pos=[...steps.get(id)]
    frame.after=u??null
    const source=unitAt(e.source)??previous.get(e.source)
    if(source)frame.origin=[...source.pos]
    if(e.target)frame.victim=snapshot(unitAt(e.target))
    if(u)previous.set(id,u)
    // Keep the last pose available for deathrattles. A revival starts a new life.
    if(e.type==='summon')frame.before=null
    if(e.type==='death'&&frame.before)frame.before={...frame.before,pos:[...e.pos]}
  }
  function unitAt(id){return g.board.find(u=>u.id===id)}
  return ()=>{
    const frames=pending
    pending=[]
    for(const u of g.board)previous.set(u.id,snapshot(u))
    return frames
  }
}
