import {readFileSync,writeFileSync} from 'node:fs'
import {createInterface} from 'node:readline/promises'
import {archive,replay} from '../engine/replay.mjs'
import {play} from './play.mjs'
const args=process.argv.slice(2)
if(args[0]==='--match'){
  const [,a,b,seed,file='reports/selected.json']=args
  writeFileSync(file,JSON.stringify(archive(play(+a,+b,+seed,{reverse:args.includes("--reverse")}))))
  console.log('已导出',file)
}else{
  const rec=JSON.parse(readFileSync(args.find(a=>!a.startsWith('--'))||'reports/replay.json','utf8'))
  const g=replay(rec)
  console.log('逐事件校验通过',g.seq,'条',g.result)
  if(args.includes('--step')){
    const cli=createInterface({input:process.stdin,output:process.stdout})
    for(const e of g.events){
      console.log(e)
      if(await cli.question('回车继续，q 退出 > ')==='q') break
    }
    cli.close()
  }
}
