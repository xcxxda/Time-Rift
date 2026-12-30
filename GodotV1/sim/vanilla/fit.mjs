import {readFileSync} from 'node:fs'
import {keys,maxima,minions,zero} from './arena.mjs'
import {trades} from './trades.mjs'

export const out=new URL('../../reports/vanilla/',import.meta.url)
export const prior=[4,4,8,16,2]
export const units=[6,8,10,12,16,18,20,24,30,36,48,60]
export const dot=(a,b)=>a.reduce((s,x,i)=>s+x*b[i],0)
const sigmoid=x=>1/(1+Math.exp(-x))
export function read(stage){
  const lines=readFileSync(new URL(stage+'.csv',out),'utf8').trim().split(/\r?\n/).slice(1)
  let pairs,prev
  return lines.map(line=>{
    const [seed,id,a,reasonA,turnsA,b,reasonB,turnsB]=line.split(',')
    let x
    if(['fit','holdout'].includes(stage)){
      if(seed!==prev){
        pairs=trades(+seed)
        prev=seed
      }
      const {left,right}=pairs.find(t=>t.id===id.slice(0,2))
      x=left.map((v,i)=>v-right[i])
    }
    return {seed:+seed,id,x,y:(+a + +b)/2,score:[+a,+b],reason:[reasonA,reasonB],rounds:+turnsA + +turnsB}
  })
}
export function pool(rows){
  const groups=new Map()
  for(const {x,y} of rows){
    const key=x.join(',')
    if(!groups.has(key))groups.set(key,{x,y:0,n:0})
    const g=groups.get(key)
    g.n++
    g.y+=y
  }
  return [...groups.values()].map(g=>({...g,y:g.y/g.n}))
}

// Coordinate-wise Newton steps for the paired, no-intercept logistic model.
// A single shared positive slope also calibrates each fixed price vector.
export function fit(data,prices){
  const rows=prices?data.map(g=>({...g,x:[dot(g.x,prices)]})):data
  const beta=prices?[0]:rows[0].x.map(()=>0)
  for(let pass=0;pass<150;pass++){
    let change=0
    for(const i of beta.keys()){
      let grad=0,info=0
      for(const {x,y,n} of rows){
        const p=sigmoid(dot(x,beta))
        grad+=n*(y-p)*x[i]
        info+=n*p*(1-p)*x[i]*x[i]
      }
      const step=info?grad/info:0
      beta[i]+=step
      change=Math.max(change,Math.abs(step))
    }
    if(change<1e-10)break
  }
  return prices?prices.map(v=>v*beta[0]):beta
}

export function test(data,beta){
  let loss=0,acc=0,total=0
  for(const {x,y,n} of data){
    const z=dot(x,beta)
    loss+=n*(Math.log1p(Math.exp(z))-y*z)
    acc+=n*(Math.abs(z)<1e-8?0.5:z>0?y:1-y)
    total+=n
  }
  return {loss:loss/total,accuracy:acc/total}
}
export function costs(prices,N){
  const fees=minions.map(d=>Math.ceil(dot(prices,keys.map((k,i)=>Math.min(maxima[i],d.stats[k])-1))/N))
  return {mean:fees.reduce((a,b)=>a+b,0)/fees.length,max:Math.max(...fees)}
}

// Enumerate all divisor tuples that leave every capped vanilla template
// playable under 10 mana. Refit the slope per tuple, never on validation data.
export function search(data,cap=10){
  let best={loss:Infinity},tried=0
  const vectors=minions.map(d=>keys.map((k,i)=>Math.min(maxima[i],d.stats[k])-1))
  const frontier=vectors.filter((x,i)=>!vectors.some((y,j)=>j!==i&&y.every((v,k)=>v>=x[k])&&(j<i||y.some((v,k)=>v>x[k]))))
  const sums=Float64Array.from(data,g=>g.y*g.n)
  const logits=new Float64Array(data.length)
  for(const N of units){
    const ds=Array.from({length:N},(_,i)=>i+1).filter(v=>N%v===0)
    for(const a of ds)for(const h of ds)for(const m of ds)for(const r of ds)for(const s of ds){
      const p=[a,h,m,r,s]
      if(frontier.some(x=>dot(x,p)>cap*N))continue
      tried++
      for(let i=0;i<data.length;i++)logits[i]=dot(data[i].x,p)
      let slope=0
      for(let it=0;it<15;it++){
        let g=0,d=0
        for(let i=0;i<data.length;i++){
          const z=logits[i],y=sigmoid(z*slope),n=data[i].n
          g+=z*(sums[i]-n*y)
          d+=n*y*(1-y)*z*z
        }
        slope=Math.max(0,slope+g/d)
        if(Math.abs(g/d)<1e-11)break
      }
      const result=test(data,p.map(v=>v*slope))
      if(result.loss<best.loss-1e-12)best={...result,N,prices:p,slope}
    }
  }
  return {...best,tried}
}
