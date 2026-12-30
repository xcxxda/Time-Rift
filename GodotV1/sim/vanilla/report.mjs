import {writeFileSync,readFileSync,existsSync} from 'node:fs'
import {out,read,prior,pool} from './fit.mjs'
import {probes} from './compact.mjs'
import {loadSwaps,evaluate} from './evaluate.mjs'
import {recommended,priceCard,releaseBands,bands} from './budget.mjs'
import {tempoReport} from './tempo-report.mjs'

const pct=v=>(v*100+1e-9).toFixed(2)+'%'
const n=v=>v.toLocaleString('en-US')
const table=(titles,rows)=>[titles,titles.map(()=>'---'),...rows].map(row=>'| '+row.join(' | ')+' |').join('\n')
const avg=xs=>xs.reduce((x,y)=>x+y,0)/xs.length
function stats(rows){
  const grouped=new Map()
  for(const t of rows){
    if(!grouped.has(t.seed))grouped.set(t.seed,[])
    grouped.get(t.seed).push(t.y)
  }
  const v=[...grouped.values()].map(avg),mean=avg(v)
  const radius=1.96*Math.sqrt(avg(v.map(y=>(y-mean)**2))/(v.length-1))
  return {mean,lo:mean-radius,hi:mean+radius}
}
const select=(rows,id)=>rows.filter(t=>t.id.slice(0,-1)===id)
const rate=(rows,id)=>stats(select(rows,id)).mean
const get=(rows,id)=>pct(stats(rows.filter(t=>t.id===id)).mean)
const final=read('release'),first=read('immediate'),probe=read('probe'),budget=read('budget'),cheap=read('discount')
const results=releaseBands.map(([id,a,b])=>{
  const rows=select(final,id),{mean,lo,hi}=stats(rows)
  return [a,b,get(rows,id+'D'),get(rows,id+'P'),pct(mean),pct(lo)+'–'+pct(hi),pct(rate(first,id))]
})
const reasons={crystal:0,exhaustion:0,draw:0,limit:0}
for(const r of final)for(const reason of r.reason)reasons[reason]++
const conditional=(id,fn)=>pct(stats(select(probe,id).filter(t=>fn(probes(t.seed)))).mean)
const probeRows=[
  ['血量 +1','攻血相同','攻血不同','health',p=>p.attack===p.health],
  ['攻击 +1','射程 1','射程 3','attack',p=>p.range===1],
  ['移动 +1','1 → 2','2 → 3','move',p=>p.fromM===1],
  ['移动 +1','射程 1','射程 3','move',p=>p.range===1],
  ['射程 +1','1 → 2','2 → 3','range',p=>p.fromR===1],
  ['射程 +1','移动 1','移动 3','range',p=>p.move===1],
  ['射程 +1','出手 1','出手 3','range',p=>p.speed===1],
  ['出手 +1','1 → 2','2 → 3','attack_speed',p=>p.fromS===1],
  ['出手 +1','射程 1','射程 3','attack_speed',p=>p.range===1]
].map(([k,a,b,id,fn])=>[k,a,conditional(id,fn),b,conditional(id,p=>!fn(p))])
const trialRows=[]
for(const [src,label,list] of [[budget,'初测',[2,3,4]],[cheap,'降价',[2,3]]])for(const count of list){
  const s=bands.map(([id])=>rate(src,count+id))
  trialRows.push([label+' · '+count,...s.map(pct),(100*avg(s.map(x=>Math.abs(x-.5)))).toFixed(2)])
}
const runs=[
  ['probe','分档与组合',41000000,5000],['small','小数值属性互换',42000000,2000],['check','独立预测对照',43000000,1500],
  ['budget','每费 2、3、4 点',44000000,1500],['discount','低预算降价',45000000,1500],
  ['final','每费 4 点、出手单价 2',46000000,3000],['tempo','出手降价试验',47000000,2500],
  ['release','推荐价目复测',48000000,3000],['immediate','首次反击敏感性',48000000,1500]
]
let total=0
const runRows=runs.map(([key,label,start,count])=>{
  const games=read(key).length*2
  total+=games
  return [label,'['+key+'.csv]('+key+'.csv)',start,count,n(games)]
})
const train=pool(loadSwaps('small')),valid=pool(loadSwaps('check'))
const comparison=[
  ['原附件，关闭复合项',prior],['原卡库大数值拟合',[12,5,1,30,6]],['五项同价',[1,1,1,1,1]],
  ['攻血出手同价，射程固定',[2,2,1,6,2]],['攻血出手同价，射程递减',[2,2,1,6,2,0,-2]],
  ['推荐，出手降价、射程递减',[2,2,1,6,1,0,-2]]
].map(([name,p])=>{
  const fit=evaluate(train,valid,train[0].x.map((_,i)=>p[i]??0))
  return [name,fit.valid.loss.toFixed(4),pct(fit.valid.accuracy)]
})
const {doc,pace,note}=tempoReport(pct,table)
const examples=[[1,1,1,1,1],[2,2,1,1,1],[2,1,2,1,2],[1,2,1,2,1],[2,3,1,2,1],[2,1,1,3,1],[3,3,2,2,2],[5,4,1,1,1],[5,6,1,1,1],[6,7,1,1,1]]
const md=[
'# 时序裂隙 · 五属性白板定价',
'**建议每费 4 点，基础五项各 1 免费。** 攻击和血量每点各 2 点，超过 4 攻或 6 血的部分每点各 4 点。移动和出手每点各 1 点。射程从 1 到 2 收 6 点，从 2 到 3 再收 4 点。移动与射程最多 3 格。前三费普通近战每多 1 费可以多 1 攻和 1 血。',
'只对五项的增量计价。总点数除以 4 向上取整。未用完的点数是设计余量。原模型的两项复合加价在此关闭。按项目当前法力上限，超过 10 费的组合不建议采用。',
table(['攻击','血量','移动','射程','出手','点数','费用'],examples.map(x=>[...x,priceCard(x).value,priceCard(x).cost])),
doc,
'## 加价前的基础单价复测',
'每组 3,000 个新种子，两个走位策略，每种各交换一次座位。合计 72,000 局。表内为左侧方案的得分率，越接近 50% 越均衡。每局胜 1 分、负 0 分，平局和截断各 0.5 分。区间按种子合并四局后，用均值 ± 1.96 倍标准误估算。末列另用前 1,500 个种子测试首次可反击就出手，单列的 36,000 局不计入主结果。',
table(['左侧','右侧','默认推进','保持射距','两策略平均','95% 区间','首次即反击'],results),
'默认推进采用项目 AI。保持射距策略只改变走位，优先选择可以攻击、能威胁水晶且较少受到还击的格子。所有对局中，两方执行同一策略。**不建议只堆移动。** 纯移动对血量偏弱，建议把 1 移动与 1 出手配给同一张牌。保持射距时射程 2 的收益较高，重点观察高攻击的二格射手。',
'基础单价复测中摧毁水晶 '+n(reasons.crystal)+' 局，耗尽 '+n(reasons.exhaustion)+' 局，规则平局 '+n(reasons.draw)+' 局，60 回合截断 '+reasons.limit+' 局。平均 '+(avg(final.map(t=>t.rounds))/2).toFixed(2)+' 回合。对称抽牌下耗尽占 '+pct(reasons.exhaustion/(final.length*2))+'，模拟对换兵很敏感。不能据此推断玩家胜率或完整卡组节奏。',
'## 边际收益与关键门槛',
'在同一套基础阵容上，每个费用档只改一张小兵，给其中一方加 1 点属性，另一方保持原样。下表为强化方得分率，已合并两种走位。各行比较不同初始条件。数值反映一组七张小兵的变化，不能解释成一张卡使整副牌胜率增加同样的幅度。',
table(['强化项','条件 A','A 得分率','条件 B','B 得分率'],probeRows),
'- **击杀和存活**　面对 3 攻，3 血会被一击打掉，4 血能存活。面对 4 血，3 攻变 4 攻可把两次攻击变成一次。对手仍可进行合法的临死反击。制卡时先检查常见对手的攻血分界。',
'- **射程和走位**　1 到 2 格第一次允许在近战反击距离外射击。2 到 3 格扩大直线覆盖，额外收益较小。移动较高时射程的边际收益反而下降，两项不再相乘收费。',
'- **出手**　从慢于对方变成同速，获得随机抢先的机会。超过对方才稳定先行动。若仍快于相同目标，继续堆速度不会增加攻击次数。主复测的出手为 1 至 3，高于 3 属外推。',
'## 如何选每费预算',
'比较同费互换时，取左侧得分率距 50% 的绝对差，五组等权平均。初测的五项分别是攻击 +1、出手 +1、移动 +2、射程 1→2、射程 2→3。前三组对血量 +1，射程分别对 1 攻 2 血和 1 攻 1 血。初测出手单价 2，其他价格与推荐相同。',
table(['每费点数','攻','出手','移动','射程 1→2','射程 2→3','平均偏离（百分点）'],trialRows),
'降价试验将出手改为 1 点，测试出手 +2 对 1 血。每费 2 点时两次射程升级各 2 点，均对 1 血。每费 3 点时两次分别 4、2 点，各对 1 攻 1 血和 1 血。每组实际兑换量随价格变动。最终选每费 4 点，出手降为 1 点后单独复测了完整组合。',
'## 固定费用下的属性预测',
'每组用不同剂量互换两项属性，七个实验位共用一组增量。训练集 80,000 局拟合每套价格的单一倍率，独立对照 60,000 局。用两边平均点差预测得分概率。对数损失越小越好，点数打平时方向命中记一半。原附件按攻击、血量、移动、射程、出手的顺序取 4、4、8、16、2。这里只比较五项，去掉复合项。最终选择还考虑同费交换、数字大小与易算程度。',
table(['价目','对数损失','方向命中率'],comparison),
'## 测试范围与复现',
'GodotV1 同一战斗引擎。仅生成普通小兵，防御为 0，无英雄、建筑、法术、奇物、装备、衍生物和特殊词条。每方 21 张，1 到 7 费各三张。抽牌槽逐一对齐，费用相同，交换座位，随机数由种子控制。每个费用档最多一张实验牌，预算不足时该位不做替换。射程 1 使用近战，2 至 3 使用六轴直线。保留水晶 30 血、原有移动冲突、召唤首轮不能移动、同速随机、反击后判死等规则。',
'每个单位每个攻击轮至多反击一次，反击不占普攻。每次合法受击前由 AI 决定。能反杀或将被打死就反击。若本次不能反杀，且本轮还有攻击力不低于当前攻击者、在互相射程内、可被反杀的敌人等待出手，则保留机会。只看公开场面，不预读对方选择。',
'分档和属性互换保持槽位原费，避免费用影响单项测量。同价复测则将全套牌按对应方案计费，对局前逐卡校验。新规则只用于本次模拟和试算器，不改正式卡库或玩家对战的默认配置。',
'下表的基础测试合计 **'+n(total)+' 局**，另有上文节奏专项 168,000 局，后者每行一局。先前按大身材卡库跑的校准未计入下表。下表文件每行对应同一个种子的正反两局，含双方交换前后的实验方得分、胜负原因和回合数。D 为默认推进，P 为保持射距。互换组的 0 至 4 依次表示攻击、血量、移动、射程、出手。',
table(['阶段','记录','起始种子','种子数','局数'],runRows),
'在 GodotV1 目录依次执行下列命令可重新生成结果。重复执行会更新相应报告和项目根目录的试算器。',
'\x60\x60\x60powershell\n'+['1000','2500 middle','2500 flat','2000 guide','1000 stress','1000 control'].map(args=>'node sim/vanilla/pace.mjs '+args).join('\n')+'\n\x60\x60\x60',
'```powershell\n'+runs.map(([key,,,count])=>'node sim/vanilla/run.mjs '+key+' '+count).join('\n')+'\nnode sim/vanilla/report.mjs\nnode --test --test-isolation=none\n```'
].join('\n\n')+'\n'
writeFileSync(new URL('平衡报告.md',out),md)
const template=new URL('calculator.html.in',import.meta.url)
if(existsSync(template)){
  const html=readFileSync(template,'utf8')
    .replace('/*PRICING*/','const recommended='+JSON.stringify(recommended)+';\n'+priceCard.toString())
    .replace('/*DATA*/',JSON.stringify({results,probeRows,pace,note}))
  writeFileSync(new URL('../../../五维费用模型.html',import.meta.url),html)
}
console.log(total,results,comparison)
