// Run before and after a UI change. The second run reuses the recorded inputs verbatim.
import {replay} from '../engine/replay.mjs'
import {session} from '../ui/session.mjs'
import {play} from '../sim/play.mjs'
import {config} from '../engine/core.mjs'
import {readFileSync,writeFileSync} from 'node:fs'
import assert from 'node:assert/strict'
const baseline=process.argv.includes('--baseline')
const cfg=structuredClone(config)
cfg.deploy.sharedPlan=true
const commands=[]
for (const left of [0,2,7]) {
  const options={left,right:(left+3)%8,seed:left===0?1105:1103+left,mode:'local',front:null}
  const old=JSON.parse(readFileSync('reports/pre-'+left+'.json'))
  assert.deepEqual(replay(old.archive).result,old.archive.result)
  const path='reports/v2-'+left+'.json'
  const before=baseline?null:JSON.parse(readFileSync(path))
  const inputs=before?.archive.inputs??play(left,options.right,options.seed,{cfg}).inputs
  const match=session(options,"") // Replay fixtures use deterministic transport IDs.
  const steps=[]
  let state=match.info(),prev=0,frames=0
  function send(cmd){
    steps.push(cmd)
    assert.equal(state.player,cmd.p)
    state=match.action(cmd)
    if(state.passing){
      assert.deepEqual(Object.keys(state),['passing','player'])
      state=match.action({ready:true})
    }
    for(const f of state.presentation??[]){
      assert(f.seq>prev && f.privateTo===null)
      prev=f.seq
      frames++
    }
  }
  for(const cmd of inputs){
    assert.equal(state.player,cmd.p)
    send({p:cmd.p,...(cmd.actions?{actions:cmd.actions}:{target:cmd.target})})
    if(state.pending)send({counter:cmd.counter,p:cmd.defender,player:cmd.defender,transaction:state.pending.id})
  }
  const {presentation,...final}=state
  const archive=match.action({export:true})
  assert(archive.result)
  const actual=JSON.parse(JSON.stringify({archive,final}))
  assert.deepEqual(replay(archive).result,archive.result)
  commands.push({...options,inputs:steps,result:archive.result})
  if(baseline)writeFileSync(path,JSON.stringify(actual))
  else{
    assert.deepEqual(actual,before)
    const first=archive.events.find(e=>e.type==='commit').seq
    assert.equal(frames,archive.events.filter(e=>e.privateTo===null&&e.seq>=first).length)
  }
  console.log(options.seed,inputs.length,archive.events.length,frames,archive.result.reason,baseline?'saved':'identical')
}
writeFileSync('reports/v2-commands.json',JSON.stringify(commands))
