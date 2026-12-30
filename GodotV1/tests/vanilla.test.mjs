import test from 'node:test'
import assert from 'node:assert/strict'
import {config,place,zone} from '../engine/core.mjs'
import {attack,targets} from '../engine/combat.mjs'
import {engine} from '../engine/game.mjs'
import {keys,prepare,sample,roster,bonus,pair,blank} from '../sim/vanilla/arena.mjs'
import {recommended,priceCard as quote,linear,releaseCases} from '../sim/vanilla/budget.mjs'

test('五项基础各 1 免费，所有加点从 1 起算，双 3 封顶',()=>{
  const base=[1,1,1,1,1]
  assert.deepEqual(quote(base),{value:0,cost:0})
  for(const [i,v] of [2,2,1,6,1].entries()){
    assert.deepEqual(quote(base.with(i,2)),{value:v,cost:Math.ceil(v/recommended.N)})
  }
  assert.deepEqual(quote([2,2,1,1,1]),{value:4,cost:1})
  assert.deepEqual(quote([2,2,2,1,1]),{value:5,cost:2})
  assert.deepEqual(quote([1,1,1,3,1]),{value:10,cost:3})
  assert.deepEqual(quote([2,1,2,1,2]),{value:4,cost:1})
  for(const k of [2,3]){
    assert.throws(()=>quote(base.with(k,4)))
    assert.throws(()=>blank('invalid',1,base.with(k,4)))
    assert.ok(quote(base.with(k,3)).value>0)
  }
  for(const [,a,b] of releaseCases(48000000)){
    for(let i=0;i<a.length;i++){
      assert.deepEqual(quote(a[i].x,linear),quote(b[i].x,linear))
      assert.equal(a[i].value,4*a[i].cost)
    }
  }
  const army=Array.from({length:6},()=>({x:base,cost:quote(base).cost}))
  const g=prepare(army,army,820,true)
  const id=g.players[0].hand[0]
  engine.submit(g,0,[{id,pos:g.map.spawn[0][0]}])
  engine.submit(g,1,[])
  assert.equal(g.players[0].mana,1)
  assert.ok(g.players[0].board.includes(id))
})

test('白板样本仅有五维，手牌和牌库逐位同费，强化位恰好各费一张',()=>{
  for(let i=0;i<keys.length;i++){
    const rows=sample(701+i,[1,1,1,1,1])
    const g=prepare(roster(rows,bonus(i)),roster(rows),701+i,true)
    const defs=[0,1].map(p=>['hand','deck'].flatMap(z=>zone(g,p,z).map(c=>g.defs[c.defId])))
    assert.equal(defs[0].length,21)
    for(const [j,row] of rows.entries()){
      const a=defs[0][j],b=defs[1][j]
      for(const d of [a,b]){
        assert.equal(d.type,'minion')
        assert.equal(d.cost,row.cost)
        assert.equal(d.stats.defense,0)
        assert.deepEqual(d.keywords,[])
        assert.deepEqual(d.effects,[])
        assert.equal(d.attack_pattern,d.stats.range>1?'line':'melee')
      }
      assert.deepEqual(keys.map(k=>a.stats[k]-b.stats[k]),bonus(i,Number(row.focus)))
      assert.deepEqual(keys.map(k=>b.stats[k]),row.x)
    }
    assert.deepEqual(rows.filter(r=>r.focus).map(r=>r.cost).sort(),[1,2,3,4,5,6,7])
  }
})

function melee(policy){
  const army=[[2,12,1,1,5],[4,3,1,1,3],[2,12,1,1,1],[1,5,1,1,2],[1,5,1,1,2]].map(x=>({cost:1,x}))
  const g=prepare(army,[{cost:1,x:[4,20,1,1,2]},...army],413,true,true,policy,true)
  const attackers=zone(g,0,'hand').slice(0,3).map((c,i)=>place(g,c,[[-1,0],[0,-1],[1,-1]][i]))
  const t=place(g,zone(g,1,'hand')[0],[0,0])
  g.order=[...attackers,t].map(u=>u.id)
  return {g,attackers,t}
}
test('首击可放弃，再反击，换速度档也不能再反击，仍有普攻，下一轮重置',()=>{
  const {g,attackers:[a,b,c],t}=melee()
  attack(g,t.id)
  assert.equal(a.health,12)
  assert.equal(g.events.filter(e=>e.type==='declineCounter').length,1)
  attack(g,t.id)
  assert.equal(b.health,0)
  attack(g,t.id)
  assert.equal(c.health,12)
  assert.equal(g.events.filter(e=>e.type==='counter').length,1)
  assert.equal(t.used,0)
  assert.ok(targets(g,t).includes(a))
  attack(g,a.id)
  assert.equal(a.health,8)
  assert.equal(t.used,1)
  // Close the round after the manually arranged combat, then let the real
  // round-start code reset flags and verify a new counter.
  g.phase='MOVE_ORDER_COMMIT'
  engine.submit(g,0,[]);engine.submit(g,1,[])
  assert.equal(g.round,2)
  assert.equal(t.flags.countered,undefined)
  g.order=[c.id]
  attack(g,t.id)
  assert.equal(c.health,8)
  assert.equal(t.used,0)
})
test('先反击后不能对同速或异速攻击再反击，自己的普攻不受限',()=>{
  let prompts=0
  const {g,attackers:[a,b,c],t}=melee(()=>{prompts++;return true})
  b.attack_speed=a.attack_speed
  for(let n=0;n<3;n++)attack(g,t.id)
  assert.deepEqual([a.health,b.health,c.health,prompts,t.used],[8,3,12,1,0])
  assert.ok(targets(g,t).length)
  assert.equal(config.combat.counterOncePerRound,undefined)
})
test('同种子换边可复跑，关闭昂贵的逐阶段检查不改变赛果',()=>{
  const rows=sample(749,[1,1,1,1,1])
  const a=roster(rows,bonus(3)),b=roster(rows)
  assert.deepEqual(pair(a,b,749),pair(a,b,749,undefined,true))
})
