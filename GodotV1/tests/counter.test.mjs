import test from 'node:test'
import assert from 'node:assert/strict'
import {game,put} from './fixture.mjs'
import {engine} from '../engine/game.mjs'
import {unit,place} from '../engine/core.mjs'
import {remaining,targets,attack,skip,order,damage,forecast,counterReason,settle} from '../engine/combat.mjs'
import {session} from '../ui/session.mjs'
import {readFileSync} from 'node:fs'
import {replay} from '../engine/replay.mjs'
function board(){
  const deck=['ash_servant','ash_servant'],g=game(deck,deck)
  const a=put(g,0,'servant',[-1,0]),b=put(g,1,'servant',[0,0]),c=put(g,0,'servant',[0,-1]),d=put(g,1,'servant',[1,-1])
  for(const u of [a,b,c,d])Object.assign(u,{health:8,maxHealth:8,attack:2,effects:[],range:1})
  g.phase='COMBAT_RESOLUTION';g.round=1;g.order=[a.id,c.id,b.id,d.id]
  const ask=()=>{engine.declare(g,0,b.id);return g.pendingAttack.id}
  const choose=x=>engine.respond(g,1,ask(),x)
  return {g,a,b,c,d,ask,choose}
}
const check=(name,run)=>test(name,()=>run(board()))
check('01 主动后禁止反击',({g,a,b,choose})=>{choose(false);assert.equal(a.used,1);assert(counterReason(g,a,b))})
check('02 反击后不能主动',({g,b,choose})=>{choose(true);assert.equal(b.used,1);assert.deepEqual(targets(g,b),[])})
check('03 多次受击',({g,b,choose})=>{choose(true);engine.declare(g,0,b.id);assert(!g.pendingAttack);assert.equal(b.used,1)})
check('04 放弃后主动',({g,a,b,choose})=>{choose(false);engine.declare(g,0,null);engine.declare(g,1,a.id);assert.equal(b.flags.action,'attack')})
check('05 放弃后再次被问',({g,b,choose})=>{choose(false);assert.equal(b.used,0);choose(true);assert.equal(b.used,1)})
check('06 下一轮刷新',({g,a,b,choose})=>{choose(true);engine.declare(g,0,null);if(g.round===1)engine.declare(g,1,null);assert.equal(g.round,2);assert.equal(remaining(g,b),1);assert.equal(a.used,0)})
check('07 致死反击',({g,a,b,choose})=>{b.health=1;choose(true);assert.equal(a.health,6);assert(!unit(g,b.id))})
check('08 同归于尽',({g,a,b,choose})=>{a.health=b.health=1;choose(true);assert.deepEqual(g.events.filter(e=>['attack','counter','death'].includes(e.type)).map(e=>e.type),['attack','counter','death','death'])})
check('09 盾挡',({a,b,choose})=>{b.divine=true;choose(true);assert.deepEqual([a.health,b.health,b.divine],[6,8,false])})
check('10 射程与射线',({g,a,b})=>{a.pos=[-2,0];a.range=2;a.pattern='line';assert(counterReason(g,b,a));engine.declare(g,0,b.id);assert(!g.pendingAttack);b.pattern='line';b.range=3;assert(!counterReason(g,b,a))})
check('11 建筑',({b,choose})=>{b.type='building';choose(true);assert.equal(b.used,1)})
check('12 法术',({g,a,b})=>{damage(g,b,1,a,'spell');assert.equal(b.used,0);assert(!g.events.find(e=>e.type==='counter'))})
check('13 反伤',({a,b,choose})=>{b.effects=[{trigger:'attacked',type:'reflect',amount:1}];choose(false);assert.equal(a.health,7);assert.equal(b.used,0)})
check('14 禁止递归',({g,choose})=>{choose(true);assert.equal(g.events.filter(e=>e.type==='counter').length,1)})
check('15 同速一致',({g})=>assert.deepEqual(order(g),order(board().g)))
check('16 反击后轮到时自动移除',({g,b,choose})=>{choose(true);engine.declare(g,0,null);assert(!g.order.includes(b.id))})
check('17 死者不行动',({g,b,choose})=>{b.health=1;choose(false);engine.declare(g,0,null);assert(!g.order.includes(b.id))})
check('18 拒绝重复或过期',({g,a,b,ask})=>{const id=ask();assert.equal(a.used,0);assert.equal(b.health,8);assert.throws(()=>engine.respond(g,1,id+'x',true));engine.respond(g,1,id,true);assert.throws(()=>engine.respond(g,1,id,true));assert.equal(b.used,1)})
check('19 非法玩家和变位',({g,b,ask})=>{const id=ask();assert.throws(()=>engine.respond(g,0,id,true));b.pos=[1,0];assert.throws(()=>engine.respond(g,1,id,true));assert.equal(b.used,0)})
check('20 预览只读且与实战一致',({g,a,b,choose})=>{b.divine=true;const before=JSON.stringify(g),r=forecast(g,b.id);assert.equal(JSON.stringify(g),before);choose(true);assert.deepEqual([a.health,b.health],[r.fight.a.hp,r.fight.b.hp])})
const file=n=>JSON.parse(readFileSync('reports/'+n+'.json'))
test('21 AI 等待与会话隔离',()=>{
 const t=file('v2-commands')[0],m=session({...t,front:null,mode:'ai'},'new/')
 let s=m.info()
 for(const cmd of t.inputs.filter(x=>x.p===0)){if(s.pending)break;s=m.action(cmd)}
 assert.equal(s.pending.defender,0)
 assert.throws(()=>m.action({player:0,counter:true,transaction:s.pending.id.replace('new/','old/')}))
 assert.throws(()=>m.action({target:null}))
 for(let i=0;i<5;i++){const v=m.action({resume:true});assert.deepEqual(v.pending,s.pending);assert.equal(v.revision,s.revision);assert.deepEqual(v.board,s.board)}
})
for(const [n,k] of [[22,'v2'],[23,'pre']])test(n+' 版本回放 '+k,()=>{
 const {archive:r}=file(k+'-0');const g=replay(r);assert.deepEqual(g.result,r.result)
 if(n===22){const cmd=r.inputs.find(x=>'counter' in x);delete cmd.counter;assert.throws(()=>replay(r))}
})
test('24 完整战局含亡语、进阶、复活及水晶胜负',()=>{
 const games=[0,2,7].map(i=>replay(file('v2-'+i).archive))
 for(const key of ['deathrattle','evolve','revive'])assert(games.some(g=>g.events.some(e=>e.type===key)))
 assert(games.some(g=>g.result.reason==='crystal'))
})
check('25 手动跳过与无目标轮空',({g,a,c})=>{attack(g,null);c.range=0;skip(g);assert.equal(a.used,1);assert.equal(c.used,0)})
check('26 同轮复活保持次数',({g,a})=>{a.type='hero';a.used=1;a.health=0;settle(g);const u=place(g,g.instances[a.id],a.pos,{revival:true});assert.equal(remaining(g,u),0)})

check('27 反击射线被敌方挡住',({g,a,b,c})=>{
  b.range=3;b.pattern='line';a.pos=[-2,0];c.pos=[-1,0]
  assert.match(counterReason(g,b,a),/阻挡/)
})
check('28 等待时实体消失、死亡、次数耗尽都拒绝',()=>{
  for(const mutate of [({a})=>a.health=0,({b})=>b.health=0,({a})=>a.used++,({b})=>b.used++,({g,b})=>g.board.splice(g.board.indexOf(b),1)]){
    const t=board(),id=t.ask(),seq=t.g.seq
    mutate(t)
    assert.throws(()=>engine.respond(t.g,1,id,true))
    assert.equal(t.g.seq,seq)
  }
})
check('29 反伤致死不算反击',({a,b,g,choose})=>{
  a.health=1;b.effects=[{trigger:'attacked',type:'reflect',amount:1}]
  choose(false);assert(!unit(g,a.id));assert.equal(b.used,0);assert(!g.events.some(e=>e.type==='counter'))
})
check('30 仅反击击杀攻击者',({a,b,g,choose})=>{
  a.health=1;choose(true);assert(g.events.some(e=>e.type==='kill'&&e.id===b.id&&e.target===a.id))
  assert.equal(b.used,1)
})
