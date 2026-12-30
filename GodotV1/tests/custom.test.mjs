import test from 'node:test'
import assert from 'node:assert/strict'
import {customDeck,session} from '../ui/session.mjs'
import {decks} from '../ai/policy.mjs'
import {cards,config} from '../engine/core.mjs'
test('自组牌与预设各自独立，排序不改变原列表',()=>{
  const list=decks[0].cards.slice().reverse()
  const copy=[...list]
  const d=customDeck({name:' 自选 ',pressure:8,cards:list})
  assert.deepEqual(list,copy)
  assert.equal(d.pressure,1)
  assert.equal(d.name,'自选')
  assert.ok(d.cards.slice(0,3).every(id=>cards[id].type==='hero'))
})
test('自组牌拒绝非法 ID、超额副本、缺少候选英雄和空名称',()=>{
  const heroes=decks[0].cards.slice(0,3)
  for(const list of [[...heroes,'unknown'],heroes.slice(1),[...heroes,heroes[0]],null]){
    assert.throws(()=>customDeck({name:'牌组',cards:list}))
  }
  assert.throws(()=>customDeck({name:'  ',cards:heroes}))
  for(const type of ['minion','equipment','spell','building','relic']){
    const id=Object.values(cards).find(d=>d.type===type).id
    const list=heroes.concat(Array(config.copies[type]).fill(id))
    assert.doesNotThrow(()=>customDeck({name:'甲',cards:list}))
    assert.throws(()=>customDeck({name:'甲',cards:list.concat(id)}))
  }
})
test('玩家与对手都可使用自组牌，交接视图不泄露自选列表',()=>{
  const chosen=[decks[2],decks[5]].map((d,i)=>({name:'新阵容'+i,cards:d.cards}))
  const m=session({mode:'local',left:8,right:9,clientDecks:chosen})
  const s=m.info()
  assert.deepEqual(s.names,['新阵容0','新阵容1'])
  assert.equal(s.settings.clientDecks,undefined)
  assert.equal(JSON.stringify(s).includes('hero_saga_dragonlance'),false)
  assert.deepEqual(s.heroes.map(c=>c.defId),chosen[0].cards.slice(0,3))
  m.action({actions:[{id:s.heroes[2].id,pos:s.heroSpawn[0]}]})
  const t=m.action({ready:true})
  assert.equal(t.player,1)
  assert.equal(t.board.length,2)
  assert.deepEqual(t.heroes.map(c=>c.defId),chosen[1].cards.slice(0,3))
})
