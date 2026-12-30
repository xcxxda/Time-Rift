import test from 'node:test'
import assert from 'node:assert/strict'
import {game,put} from './fixture.mjs'
import {move,validateMoves,routes} from '../engine/movement.mjs'
import {attack,targets,mark,order} from '../engine/combat.mjs'
import {cards,check,place,zone,instance} from '../engine/core.mjs'
import {distance} from '../engine/hex.mjs'
import {session} from '../ui/session.mjs'
import {replay} from '../engine/replay.mjs'

test('三方争格含同方冲突，移动力高者占格，其余保持相邻且唯一',()=>{
  const g=game(['rift_scout','ash_servant'],['ash_servant'])
  const a=put(g,0,'scout',[-2,0]),b=put(g,0,'servant',[0,1]),c=put(g,1,'servant',[1,0])
  move(g,[b,c,a].map(u=>({id:u.id,pos:[0,0]})))
  assert.deepEqual(a.pos,[0,0])
  for(const u of [b,c])assert.equal(distance(u.pos,a.pos),1)
  check(g)
})
test('同移动力以种子裁决，重复执行获得一致事件和落点',()=>{
  function run(){
    const g=game(['rift_scout'],['rift_scout'])
    const a=put(g,0,'scout',[-2,0]),b=put(g,1,'scout',[2,0])
    move(g,[a,b].map(u=>({id:u.id,pos:[0,0]})))
    assert.equal(distance(a.pos,b.pos),1)
    assert.ok([a,b].some(u=>distance(u.pos,[0,0])===0))
    return g.events
  }
  assert.deepEqual(run(),run())
})
test('相邻格全满时退回最后可用路径格',()=>{
  const g=game(['rift_scout','ash_servant','ash_servant','ash_servant'],['rift_scout','ash_servant','ash_servant','ash_servant'])
  const a=put(g,0,'scout',[-3,0]),b=put(g,1,'scout',[3,0])
  g.map.near([0,0]).forEach((pos,i)=>put(g,i%2,'servant',pos))
  move(g,[a,b].map(u=>({id:u.id,pos:[0,0]})))
  assert.deepEqual([a,b].map(u=>distance(u.pos,[0,0])).sort(),[0,2])
  check(g)
})
test('普通单位可穿越，终点有驻军时不会挤走原占据者',()=>{
  const g=game(['rift_scout'],['ash_servant'])
  const a=put(g,0,'scout',[-1,0]),b=put(g,1,'servant',[0,0])
  move(g,[{id:a.id,pos:[1,0]}]);assert.deepEqual(a.pos,[1,0])
  move(g,[{id:a.id,pos:[0,0]}]);assert.deepEqual(b.pos,[0,0])
  assert.deepEqual(a.pos,[1,0]);check(g)
})
test('阻挡建筑同时排除最短通路和非法自选路径',()=>{
  const g=game(['rift_scout'],['building_no_pass_bulwark'])
  const a=put(g,0,'scout',[-1,0]);put(g,1,'bulwark',[0,0])
  assert.equal(routes(g,a).get('1,0').length,3)
  assert.throws(()=>validateMoves(g,0,[{id:a.id,pos:[1,0],path:[[0,0],[1,0]]}]))
})
test('先移动目标后追随，进入射程即停，已可攻击时不重复触发',()=>{
  const g=game(['rift_scout'],['ash_servant'])
  const a=put(g,0,'scout',[-2,0]),b=put(g,1,'servant',[0,0])
  move(g,[{id:a.id,follow:b.id},{id:b.id,pos:[1,0]}])
  assert.deepEqual(a.pos,[0,0]);assert.deepEqual(b.pos,[1,0])
  assert.equal(a.progress.follow,1)
  move(g,[{id:a.id,follow:b.id}]);assert.equal(a.progress.follow,1)
})
test('攻速从高到低，同速按种子确定顺序，水晶不参与',()=>{
  function run(){
    const g=game(['stoneback_giant','ash_servant'],['rift_scout'])
    const last=put(g,0,'giant',[-1,0]);put(g,0,'servant',[-1,1]);put(g,1,'scout',[0,0])
    const ids=order(g)
    assert.equal(ids.length,3);assert.equal(ids.at(-1),last.id)
    return ids
  }
  assert.deepEqual(run(),run())
})
test('V1 新兵可攻击一次，反击不递归且保留普通攻击机会',()=>{
  const g=game(['ash_servant'],['ash_servant'],{combat:{version:1,counterConsumes:false}})
  const a=put(g,0,'servant',[-1,0]),b=put(g,1,'servant',[0,0])
  a.born=g.round;g.order=[a.id,b.id]
  attack(g,b.id)
  assert.equal(g.events.filter(e=>e.type==='counter').length,1)
  assert.equal(b.used,0);assert.deepEqual(targets(g,a),[])
  assert.deepEqual(targets(g,b),[a])
})
test('远射受嘲讽约束，标记仅由一次友方攻击消耗',()=>{
  const g=game(['hero_li_starweaver','hero_mor_gravesong'],['hero_saga_dragonlance','shieldwall_recruit'])
  const a=put(g,0,'starweaver',[-2,0]),b=put(g,0,'gravesong',[0,-2])
  const t=put(g,1,'dragonlance',[0,0]),taunt=put(g,1,'recruit',[-2,2])
  assert.deepEqual(targets(g,a),[taunt])
  taunt.pos=[3,1];mark(g,t,0,3);g.order=[a.id,b.id]
  const hp=t.health
  attack(g,t.id);assert.equal(t.marks.length,0);attack(g,t.id)
  assert.equal(hp-t.health,a.attack+b.attack+3)
})
for (const [type,n] of [['minion',7],['hero',3],['building',2]]){
  test(type+' 场上容量 '+n+' 且超限不能转移实例',()=>{
    const list=Object.values(cards).filter(d=>d.type===type)
    const g=game(list.slice(0,n).map(d=>d.id))
    const cells=g.map.cells.filter(x=>x[1]<0)
    for(let i=0;i<n;i++)place(g,zone(g,0,'deck')[0],cells[i])
    const extra=instance(g,0,list[n])
    assert.throws(()=>place(g,extra,cells[n]),/容量/)
    assert.equal(extra.zone,null)
  })
}
test('Godot 会话拒绝中途导出，终局按原始输入重演',()=>{
  const current=session({mode:'ai',seed:12,left:1,right:3})
  assert.throws(()=>current.action({export:true}),/结束/)
  let s=current.info()
  s=current.action({actions:[{id:s.heroes[0].id,pos:s.heroSpawn[0]}]})
  for(let i=0;i<120&&!s.result;i++)s=current.action(s.pending?{counter:true,player:s.player,transaction:s.pending.id}:s.phase==='COMBAT_RESOLUTION'?{target:null}:{actions:[]})
  assert.ok(s.result)
  const saved=current.action({export:true})
  assert.deepEqual(replay(JSON.parse(JSON.stringify(saved))).result,s.result)
})
