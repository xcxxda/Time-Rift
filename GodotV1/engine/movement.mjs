import {at,unit,has,requireRule,emit,random,effect,check} from './core.mjs'
import {key,distance,same,aligned} from './hex.mjs'

export function blocks(g,u,kind){
  if(!u) return false
  if(u.type==='crystal') return kind==='movement'?g.cfg.crystal.blocksMovement:true
  if(u.type!=='building') return kind==='projectiles'
  const k='blocks_'+kind
  return has(u,k)||has(u,kind==='movement'?'阻挡移动':'阻挡弹道')||g.cfg.movement[k]
}
export function points(g,u){
  if(!u||u.type==='building'||u.type==='crystal'||u.born===g.round&&!has(u,'立即移动')) return 0
  return Math.max(0,u.move+(u.moveBonus||0)-(u.slow||0))
}
export function routes(g,u,n=points(g,u)){
  const paths=new Map([[key(u.pos),[]]]),queue=[u.pos]
  const blocked=new Set(g.board.filter(x=>blocks(g,x,'movement')).map(x=>key(x.pos)))
  for(const p of queue){
    const path=paths.get(key(p))
    if(path.length>=n) continue
    for(const x of g.map.near(p)){
      const k=key(x)
      if(!paths.has(k)&&!blocked.has(k)){
        paths.set(k,[...path,x]);queue.push(x)
      }
    }
  }
  return paths
}
export function validateMoves(g,p,actions){
  for(const a of actions){
    const u=unit(g,a.id),n=points(g,u)
    requireRule(u?.owner===p&&n>0,'单位本轮不能移动')
    if(a.follow){
      const target=unit(g,a.follow)
      requireRule(target&&target.owner!==p&&!a.pos&&!a.path,'追随目标无效')
    }else{
      requireRule(g.map.has(a.pos)&&!same(u.pos,a.pos),'移动目标无效')
      if(a.path){
        requireRule(Array.isArray(a.path)&&a.path.length&&a.path.length<=n&&a.path.every((x,i)=>
          g.map.has(x)&&distance(x,i?a.path[i-1]:u.pos)===1&&!blocks(g,at(g,x),'movement'))&&same(a.pos,a.path.at(-1)),'路径不合法')
      }else requireRule(routes(g,u,n).has(key(a.pos)),'目标超出移动范围')
    }
  }
}
function chase(g,u,target,n){
  const inReach=x=>distance(x,target)<=u.range&&(u.pattern!=='line'||aligned(x,target))
  if(!target||inReach(u.pos)) return []
  let best=[],d=distance(u.pos,target)
  for(const path of routes(g,u,n).values()){
    if(!path.length) continue
    const dist=distance(path.at(-1),target)
    if(inReach(path.at(-1))&&dist>0)return path
    if(dist<d&&dist>0){best=path;d=dist}
  }
  return best
}
// Resolve final occupancy atomically. A non-moving occupant is never displaced.
// If every fallback is taken, reserve the origin and unwind the chain pointing to it.
function assign(g,plans){
  const dest=new Map(),taken=new Set(),groups=new Map()
  for(const u of g.board) if(!plans.has(u.id)) taken.add(key(u.pos))
  for(const plan of plans.values()){
    const k=key(plan.end)
    if(!groups.has(k)) groups.set(k,[])
    groups.get(k).push(plan)
  }
  const losers=[]
  for(const [k,group] of groups){
    if(taken.has(k)){losers.push(...group);continue}
    if(group.length>1){
      for(const plan of group) plan.tie??=random(g)
      group.sort((a,b)=>b.n-a.n||a.tie-b.tie)
    }
    dest.set(group[0].u.id,group[0].end);taken.add(k)
    losers.push(...group.slice(1))
  }
  for(const plan of losers){
    const {u,end,path}=plan
    const choices=groups.get(key(end)).length>1?
      g.map.near(end).slice().sort((a,b)=>distance(a,u.pos)-distance(b,u.pos)):[]
    if(g.cfg.movement.fallback==='path') choices.push(...path.slice(0,-1).reverse())
    const pos=choices.find(x=>!taken.has(key(x)))
    if(pos){dest.set(u.id,pos);taken.add(key(pos));continue}
    let cur=u
    while(cur){
      const other=[...dest].find(([,x])=>same(x,cur.pos))
      dest.set(cur.id,cur.pos);taken.add(key(cur.pos))
      cur=other?plans.get(other[0]).u:null
    }
  }
  return dest
}
export function move(g,actions,h={}){
  const plans=new Map(),waiting=new Map(),limits=new Map()
  let dest=new Map()
  for(const a of actions){
    const u=unit(g,a.id)
    if(!u||u.flags.teleported||points(g,u)<=0) continue
    limits.set(u.id,points(g,u));waiting.set(u.id,a)
  }
  while(waiting.size){
    let ready=[...waiting.values()].filter(a=>!waiting.has(a.follow))
    if(!ready.length){
      if(g.cfg.movement.followCycle==='stay') break
      ready=[...waiting.values()]
    }
    const batch=ready.map(a=>{
      const u=unit(g,a.id),n=limits.get(a.id)
      const target=unit(g,a.follow)
      const path=!u?[]:a.follow?chase(g,u,target&&(dest.get(a.follow)||target.pos),n):
        a.path??routes(g,u,n).get(key(a.pos))??[]
      waiting.delete(a.id)
      return {u,n,path,follow:a.follow}
    })
    // Movement events are interleaved step by step, before reserving endpoints.
    for(let i=0;i<Math.max(...batch.map(x=>x.path.length));i++){
      for(const plan of batch){
        const {u,path}=plan,pos=path[i]
        if(!pos||!unit(g,u.id)) continue
        emit(g,'step',{id:u.id,pos,cost:i+1})
        if(h.enter?.(g,u,pos)) plan.path=path.slice(0,i+1)
        if(g.result) return
      }
    }
    for(const plan of batch) if(plan.path.length&&unit(g,plan.u.id)){
      plan.end=plan.path.at(-1)
      plans.set(plan.u.id,plan)
    }
    dest=assign(g,plans)
  }
  for(const [id,pos] of dest){
    const {u,end,path,follow}=plans.get(id),from=u.pos
    u.pos=pos;u.moved=!same(pos,from)
    if(u.moved&&follow&&unit(g,follow)){
      u.flags.followed=true
      u.progress.follow++
    }
    emit(g,'move',{id,from,pos,follow,cost:path.length,conflict:!same(end,pos)})
  }
  h.afterMove?.(g)
  check(g)
}
