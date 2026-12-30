import {readFileSync} from 'node:fs'
import {compileCard} from './schema.mjs'
import {makeMap,key,same} from './hex.mjs'
export const json = file=>JSON.parse(readFileSync(new URL('../'+file,import.meta.url),'utf8'))
export function requireRule(ok,message){if(!ok) throw new Error(message)}
export const config=json('data/rules.json'), mapConfig=json('data/map_config.json')
export const catalog=json('CARD_CATALOG.json')
export function loadCards(raw){
  const result=Object.create(null)
  requireRule(raw.catalog_version==='1.0-candidate'&&raw.card_count===raw.cards.length,'卡库版本或数量不一致')
  for(const [k,n] of Object.entries(raw.counts_by_type)) requireRule(raw.cards.filter(c=>c.type===k).length===n,'卡库分类错误 '+k)
  for(const card of raw.cards){
    const {id,type}=card
    requireRule(!result[id] && /^[a-z][a-z_0-9]*$/.test(id) && config.copies[type] && Number.isInteger(card.cost)&&card.cost>=0,'无效卡牌 '+id)
    if(config.capacity[type]) requireRule(card.stats?.health>0&&card.attack_pattern,'缺少身材 '+id)
    requireRule(card.rarity&&card.name&&card.effect_text&&card.balance_status&&Array.isArray(card.effects),'字段缺失 '+id)
    if(['minion','building','spell'].includes(type))
      requireRule(card.estimated_bp>=card.budget_bp*.85&&card.estimated_bp<=card.budget_bp+.5,'BP 越界 '+id)
    result[id]=compileCard(card)
  }
  return result
}
export const cards=loadCards(catalog)
const defaultMap=makeMap(mapConfig)
// RngState, Mulberry32. All shuffles and ties consume the same stream.
export function random(g){
  let t=g.rng.state=(g.rng.state+0x6D2B79F5)>>>0
  t=Math.imul(t^t>>>15,t|1)
  t^=t+Math.imul(t^t>>>7,t|61)
  const value=((t^t>>>14)>>>0)/4294967296
  if(g.record) emit(g,'random',{value},-1)
  return value
}
export function shuffle(g,list){
  const a=list.slice()
  for(let i=a.length-1;i>0;i--){
    const j=Math.floor(random(g)*(i+1))
    ;[a[i],a[j]]=[a[j],a[i]]
  }
  return a
}
export function emit(g,type,data={},privateTo=null){
  const e={seq:++g.seq,round:g.round,phase:g.phase,type,...data,privateTo}
  if(g.record) g.events.push(e)
  g.observe?.(e)
}
export const def=(g,c)=>g.defs[c.defId]
export const at=(g,pos)=>g.board.find(u=>same(u.pos,pos))
export const unit=(g,id)=>g.board.find(u=>u.id===id)
export const owned=(g,p)=>g.board.filter(u=>u.owner===p)
export const has=(u,k)=>u.keywords.includes(k)
export const count=(g,p,type)=>g.board.filter(u=>u.owner===p&&u.type===type).length
export const space=(g,p,type)=>count(g,p,type)<g.cfg.capacity[type]
export const zone=(g,p,z)=>g.players[p][z].map(id=>g.instances[id])
export const effect=(u,trigger)=>u.effects.filter(e=>e.trigger===trigger&&(!e.evolved||u.evolved))
export function transfer(g,c,to,hidden=false){
  const p=g.players[c.owner],from=c.zone
  requireRule(from!==to&&p[to] instanceof Array,'非法区域转移')
  if(from){
    const i=p[from].indexOf(c.id)
    requireRule(i>=0,'卡牌不在原区域')
    p[from].splice(i,1)
  }
  p[to].push(c.id)
  c.zone=to
  emit(g,'zone',{id:c.id,owner:c.owner,card:c.defId,from,to},hidden?c.owner:null)
}
export function instance(g,owner,d,token=false){
  const id='c'+(++g.next)
  return g.instances[id]={id,defId:d.id,owner,zone:null,token,uses:d.uses_per_game,revived:false}
}
export function place(g,c,pos,options={}){
  const d=def(g,c),s=d.stats
  requireRule(g.map.has(pos)&&!at(g,pos)&&space(g,c.owner,d.type),'占格或容量不合法')
  requireRule(c.zone!=='graveyard'||options.revival,'不可普通复活')
  requireRule(c.zone!=='board','重复部署')
  const u={id:c.id,owner:c.owner,defId:d.id,type:d.type,name:d.name,token:c.token,pos,
    ...s,maxHealth:s.health,pattern:d.attack_pattern,keywords:[...d.keywords],effects:[...d.effects],
    divine:d.keywords.includes('圣盾'),born:g.round,equipment:[],buff:0,used:0,marks:[],flags:{},
    progress:{kills:0,taken:0,unitDamage:0,follow:0,souls:0,hits:0,advancedKills:0,healed:0,fortified:0},evolved:false}
  const spent=g.spentHeroes?.[c.id]
  if(options.revival&&spent?.round===g.round){
    u.used=spent.used
    u.flags.action=spent.action
  }
  g.board.push(u)
  transfer(g,c,'board')
  emit(g,'summon',{id:u.id,owner:u.owner,card:d.id,pos,token:c.token})
  return u
}
export function validateDeck(ids,defs=cards,cfg=config){
  const counts=new Map()
  let heroes=0
  requireRule(Array.isArray(ids)&&(cfg.deck.size==null||ids.length===cfg.deck.size),'卡组张数不符')
  for(const id of ids){
    const d=defs[id]
    requireRule(d&&!d.token,'未知卡牌 '+id)
    counts.set(d.name,(counts.get(d.name)||0)+1)
    requireRule(counts.get(d.name)<=cfg.copies[d.type],'同名卡超限 '+d.name)
    if(d.type==='hero') heroes++
  }
  requireRule(heroes<=cfg.deck.maxHeroes,'英雄总数超限')
}
export function createGame(decks,{seed=1,cfg=config,map=mapConfig,defs=cards,record=true,observe,verify=true}={}){
  requireRule(decks.length===2&&Number.isInteger(seed),'需要双方卡组和整数种子')
  const g={seed,rng:{state:seed>>>0},decks,defs:Object.create(defs),cfg,map:map===mapConfig?defaultMap:makeMap(map),
    mapConfig:map,record,verify,observe,round:0,phase:'ROUND_START',result:null,board:[],instances:Object.create(null),
    events:[],inputs:[],seq:0,next:0,commits:[null,null],pending:[],order:[],revivals:[],players:[]}
  for(const owner of [0,1]){
    validateDeck(decks[owner],defs,cfg)
    const pos=g.map.crystals[owner],hp=cfg.crystal.hp
    g.players.push({owner,deck:[],hand:[],board:[],graveyard:[],equipped:[],pending:[],mana:0,maxMana:cfg.mana.initial,losses:0})
    g.board.push({id:'x'+owner,type:'crystal',name:'水晶',owner,pos,health:hp,maxHealth:hp,attack:0,range:0,pattern:'none',effects:[],keywords:[],marks:[],flags:{}})
    for(const id of shuffle(g,decks[owner])) transfer(g,instance(g,owner,defs[id]),'deck',true)
  }
  check(g)
  return g
}
export function check(g){
  if(!g.verify) return
  const seen=new Set(),positions=new Set()
  for(const p of g.players){
    for(const z of ['deck','hand','board','graveyard','equipped','pending']) for(const id of p[z]){
      const c=g.instances[id]
      requireRule(!seen.has(id)&&c?.zone===z&&c.owner===p.owner,'卡牌区域异常 '+id)
      seen.add(id)
    }
    for(const [type,n] of Object.entries(g.cfg.capacity)) requireRule(count(g,p.owner,type)<=n,'超出场上容量')
    requireRule(p.board.length===owned(g,p.owner).length-1,'场上数量异常')
    requireRule(unit(g,'x'+p.owner)?.health>=0,'水晶异常')
  }
  requireRule(seen.size===g.next,'卡牌丢失')
  for(const u of g.board){
    requireRule(g.map.has(u.pos)&&!positions.has(key(u.pos)),'重复或越界占格')
    positions.add(key(u.pos))
    if(u.type!=='crystal') requireRule(g.instances[u.id]?.zone==='board'&&u.health>0,'场上卡牌异常')
  }
}
