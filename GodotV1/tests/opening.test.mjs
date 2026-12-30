import test from 'node:test'
import assert from 'node:assert/strict'
import {session} from '../ui/session.mjs'
import {newGame,engine} from '../engine/game.mjs'
import {decks,decide} from '../ai/policy.mjs'
import {config} from '../engine/core.mjs'
import {view} from '../engine/round.mjs'
const choice=(s,i=0)=>({id:s.heroes[i].id,pos:s.heroSpawn[i]})
test('首轮候选英雄三选一，空提交与多选均拒绝，预览不占格',()=>{
  for(let i=0;i<3;i++){
    const m=session({heroes:'auto',mode:'ai'})
    const s=m.info()
    assert.equal(s.board.length,2)
    assert.deepEqual(s.heroes.map(c=>c.defId),decks[1].cards.slice(0,3))
    assert.ok(s.opening)
    assert.throws(()=>m.action({actions:[]}),/一名英雄/)
    assert.throws(()=>m.action({actions:[choice(s),choice(s,1)]}),/已满/)
    const a=choice(s,i)
    m.action({preview:true,actions:[a]})
    assert.deepEqual(m.info(),s)
    const after=m.action({actions:[a]})
    assert.equal(after.heroes.length,2)
    assert.equal(after.board.filter(u=>u.type==='hero'&&u.owner===1).length,1)
    assert.deepEqual(after.board.filter(u=>u.type==='hero'&&u.owner===0).map(u=>u.id),[a.id])
    assert.equal(after.mana,s.mana)
  }
})
test('双方英雄选择独立且保密，次轮可从剩余两名英雄中手动选择',()=>{
  const m=session({mode:'local'})
  const s=m.info(),a=choice(s,2)
  assert.deepEqual(m.action({actions:[a]}),{player:1,passing:true})
  const t=m.action({ready:true})
  assert.ok(t.opening&&t.heroes.length===3&&t.board.length===2)
  const b=choice(t,1)
  m.action({actions:[b]})
  let next=m.action({ready:true})
  assert.deepEqual(new Set(next.board.filter(u=>u.type==='hero').map(u=>u.id)),new Set([a.id,b.id]))
  assert.equal(next.phase,'MOVE_ORDER_COMMIT')
  for(let i=0;i<2;i++){
    next=m.action({actions:[]})
    if(next.passing)next=m.action({ready:true})
  }
  assert.ok(!next.opening&&next.heroes.length===2&&next.round===2)
  m.action({preview:true,actions:[choice(next,0)]})
  assert.throws(()=>m.action({actions:[choice(next,0),choice(next,1)]}),/已满/)
  m.action({actions:[]})
})
test('首轮限制独立于后续英雄上限，八套 AI 在两侧都只部署一位英雄',()=>{
  for(const d of decks){
    const cfg=structuredClone(config)
    cfg.deploy.heroesPerRound=3
    const g=newGame([d.cards,d.cards],{cfg})
    for(const p of [0,1]){
      const s=view(g,p)
      const actions=decide(g,p,d.pressure)
      assert.equal(actions.filter(a=>s.heroes.some(c=>c.id===a.id)).length,1)
      engine.submit(g,p,actions)
    }
    assert.equal(g.board.filter(u=>u.type==='hero').length,2)
  }
})
