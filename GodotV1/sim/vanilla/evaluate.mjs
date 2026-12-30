import {read,pool,fit,test,dot} from './fit.mjs'
import {swaps} from './compact.mjs'

export const extras=['移至 3','射程至 3','出手至 3','移动和射程均至少 2','射程和出手均至少 2','攻击至少 5 且射程至少 2']
export function features([a,h,m,r,s]){
  return [a-1,h-1,m-1,r-1,s-1,+(m===3),+(r===3),+(s>=3),+(m>=2&&r>=2),+(r>=2&&s>=2),+(a>=5&&r>=2)]
}
export function loadSwaps(stage){
  let seed,rows
  return read(stage).map(t=>{
    if(seed!==t.seed){
      seed=t.seed
      rows=swaps(seed).map(({a,b,base,id})=>{
        const x=Array(5+extras.length).fill(0)
        let count=0
        for(let i=0;i<base.length;i++)if(base[i].focus){
          const l=features(a[i].x),r=features(b[i].x)
          for(let k=0;k<x.length;k++)x[k]+=l[k]-r[k]
          count++
        }
        return {id,x:x.map(v=>v/count)}
      })
    }
    return {...t,x:rows.find(row=>row.id===t.id.slice(0,2)).x}
  })
}
export function compress(raw){
  return pool(raw.map(r=>({...r,x:r.x.slice(0,5)})))
}
export function evaluate(train,valid,p){
  const beta=fit(train,p)
  return {train:test(train,beta),valid:test(valid,beta),beta}
}
export const predict=(r,beta)=>dot(beta,r.x)
