import test from 'node:test'
import assert from 'node:assert/strict'
import {game,put} from './fixture.mjs'
import {visibleOrder,session} from '../ui/session.mjs'
import {engine} from '../engine/game.mjs'
import {order,skip,targets} from '../engine/combat.mjs'
import {routes,points,validateMoves} from '../engine/movement.mjs'
import {reach} from '../ui/reach.mjs'
import {readFileSync} from 'node:fs'
function scenario(){
 const deck=['ash_servant','ash_servant'],g=game(deck,deck)
 const a=put(g,0,'servant',[-1,0]),b=put(g,1,'servant',[0,0]),c=put(g,0,'servant',[0,-1]),d=put(g,1,'servant',[1,-1])
 for(const u of [a,b,c,d])Object.assign(u,{health:8,maxHealth:8,effects:[],attack:2,move:2,range:1})
 g.round=1;g.phase='COMBAT_RESOLUTION';g.order=[a.id,c.id,b.id,d.id]
 const ids=()=>visibleOrder(g).map(t=>t.id)
 function attack(counter){engine.declare(g,0,b.id);engine.respond(g,1,g.pendingAttack.id,counter)}
 return {g,a,b,c,d,ids,attack}
}
const check=(title,f)=>test(title,()=>f(scenario()))
check('01 enemy only',({ids,a,b,c,d})=>{a.used=c.used=1;assert.deepEqual(ids(),[b.id,d.id])})
check('02 allies only',({ids,a,b,c,d})=>{b.used=d.used=1;assert.deepEqual(ids(),[a.id,c.id])})
check('03 no actions',({ids,a,b,c,d})=>{a.used=b.used=c.used=d.used=1;assert.deepEqual(ids(),[])})
check('04 no attack',({ids,a})=>{a.attack=0;assert(!ids().includes(a.id))})
check('05 no target',({ids,a})=>{a.range=0;assert(!ids().includes(a.id))})
check('06 remove attack',({ids,a,attack})=>{attack(false);assert(!ids().includes(a.id))})
check('07 remove counter',({ids,b,attack})=>{attack(true);assert(!ids().includes(b.id))})
check('08 decline retains place',({ids,b,attack})=>{attack(false);assert(ids().includes(b.id))})
check('09 pass',({ids,a,g})=>{engine.declare(g,0,null);assert(!ids().includes(a.id))})
check('10 death',({ids,b,attack})=>{b.health=1;attack(false);assert(!ids().includes(b.id))})
check('11 unblock and retain original order',({g,ids,a,b,c,d})=>{
 a.pos=[-2,0];a.range=2;a.pattern='line';c.pos=[-1,0];c.type='building';c.keywords=['阻挡弹道']
 const old=[...g.order];assert(!ids().includes(a.id));g.board.splice(g.board.indexOf(c),1)
 assert.equal(ids()[0],a.id);assert.deepEqual(g.order,old)
})
check('12 target eliminated',({ids,a,b})=>{b.health=0;assert(!ids().includes(a.id))})
check('13 automatic skip cannot return',({ids,a,g})=>{a.range=0;skip(g);a.range=2;assert(!ids().includes(a.id));assert.equal(a.used,0)})
check('14 pending stable',({ids,g,b})=>{const before=ids();engine.declare(g,0,b.id);assert.deepEqual(ids(),before)})
check('15 simultaneous death',({ids,a,b,attack})=>{a.health=b.health=1;attack(true);assert(!ids().includes(a.id)&&!ids().includes(b.id))})
check('16 no random draw when refreshing',({ids,g})=>{g.order=order(g);const before=JSON.stringify(g);for(let i=0;i<100;i++)ids();assert.equal(JSON.stringify(g),before)})
check('17 path blocked and detour',({g,a,c})=>{
 a.pos=[-2,0];c.pos=[-1,0];c.type='building';c.keywords=['阻挡移动']
 assert(!routes(g,a).has('0,0'));assert.equal(routes(g,a,3).get('0,0').length,3)
})
check('18 exhausted mover',({g,a})=>{a.slow=3;assert.equal(points(g,a),0);assert.throws(()=>validateMoves(g,0,[{id:a.id,pos:[-1,1]}]))})
check('19 follow and occupied endpoint',({g,a,b,c})=>{validateMoves(g,0,[{id:a.id,follow:b.id}]);validateMoves(g,0,[{id:a.id,pos:c.pos}])})
check('20 projection same as real position',({g,a})=>{
 const pos=[-1,1],r=reach(g,a.id,pos);a.pos=pos;assert.deepEqual(r.targets,targets(g,a).map(t=>t.id))
})
test('21 AI public snapshots survive automatic batches',()=>{
 const t=JSON.parse(readFileSync('reports/v2-commands.json'))[0],m=session({left:t.left,right:t.right,seed:t.seed,front:null,mode:'ai'})
 let s=m.info(),n=0
 for(const cmd of t.inputs.filter(x=>x.p===0)){
   s=m.action(cmd.counter===undefined?cmd:{...cmd,transaction:s.pending.id})
   for(const e of s.presentation.filter(f=>f.type==='attack')){
     assert.equal(e.lineup[0].id,e.id)
     assert(e.lineup.every(u=>u.legal&&u.left>0&&u.health>0))
     assert.equal(new Set(e.lineup.map(u=>u.id)).size,e.lineup.length)
     if(e.before.owner===1)n++
   }
 }
 assert(n>=2)
})

