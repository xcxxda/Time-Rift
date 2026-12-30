import {pacing} from './pace-stats.mjs'
import {readFileSync} from 'node:fs'
import {out} from './fit.mjs'

export function tempoReport(pct,table){
  const fit=pacing(),a=pacing('pace-flat').flat.all,b=pacing('pace-middle').middle.all
  const guide=pacing('pace-guide').guide.all
  const pressure=pacing('pace-stress').stress,ref=pacing('pace-control').control
  const names=['第 1–5 轮','第 6–10 轮','第 11 轮及以后','1–2 费','3–4 费','5–7 费']
  const pace=b.phases.map(([death,next,three,mean],i)=>[names[i],pct(death),pct(next),pct(three),mean.toFixed(2)])
  const note='平均每局 '+b.mean.toFixed(2)+' 回合。小兵之间的普通攻击中，'+pct(b.trade)+' 由双方同时阵亡收尾。存活小兵在首次交战后的回合贡献了 '+pct(b.future)+' 的总伤害。'
  const review=table(['方案','整局轮数','12 轮内结束','超过 22 轮','攻击时互换','双方有阵亡','后续伤害','水晶终局'],
    [['无加价',a],['攻 4 血 6',b]].map(([k,g])=>[k,g.mean.toFixed(2),pct(g.quick/g.count),pct(g.long/g.count),pct(g.trade),pct(g.exchange),pct(g.future),pct(g.crystal/g.count)]))
  const scan=table(['攻血门槛','首段轮数','中段轮数','末段轮数','直接互换','末段交战 ≥ 3 轮','整局超过 22 轮'],
    Object.entries(fit).map(([name,{all:g}],i)=>[['无','4 / 4','3 / 5','4 / 6','5 / 7'][i],...g.phases.slice(0,3).map(p=>p[3].toFixed(2)),pct(g.trade),pct(g.phases[2][2]),pct(g.long/g.count)]))
  const reasons={}
  for(const line of readFileSync(new URL('pace-middle.csv',out),'utf8').trim().split('\n').slice(1)){
    const reason=line.split(',')[6]
    reasons[reason]=(reasons[reason]||0)+1
  }
  const doc=[
    '## 攻血加价后的战斗节奏',
    '**攻击从第 5 点、血量从第 7 点开始，每个新增点改收 4 点。** 只对超出的部分翻倍。1 至 3 费普通近战可用 2/2、3/3、4/4，4 至 7 费可用 5/4、5/6、6/6、6/7。4 费也可用 4/6 作为偏防守的选择。',
    note+' 这是对当前地图、30 血水晶和成对抽牌的观察。双方以耗尽结束 '+reasons.exhaustion+' 局，水晶摧毁 '+reasons.crystal+' 局，平局 '+(reasons.draw??0)+' 局，截断 '+(reasons.limit??0)+' 局。整体时长受牌库耗尽影响很大。当前数据没有显示高攻普遍引起速胜，限制高攻主要为减少极端伤害。',
    table(['分组','首战当轮死亡','下一轮再次普攻','作战 ≥ 3 轮','平均交战轮数'],pace),
    '上三行按小兵首次参加小兵间攻防的实际回合分组，下三行按同批小兵的费用分组。交战轮数按发生小兵攻防或首次交战后有主动攻击的不同回合计算，含首次受击，不含空走和等待，观察至对局结束。费用越高平均交战越久。按时间划分，后期短于中期，仍比开局长。',
    review,
    '两套各 30,000 局，种子 51000000 至 51002499。直接互换为小兵间一次普通攻击及反击使双方同时阵亡的次数，除以小兵间普攻次数。双方有阵亡按出现阵亡的回合统计。后续伤害为小兵首次接战之后各轮的实际伤害占全部实际伤害的比例，含反击和水晶伤害。12 和 22 轮仅为观察分界。',
    '按标准、偏攻、偏血三种方案，各费用有一个试验位对标准位，另两张同费同身材。每个方案使用两种走位、同种子交换座位。偏攻与偏血分别以约 75% 和 25% 的新增攻血点数投入攻击，在不超预算前提下挑选接近目标的整数配置，可有最多 2 点余量。不同费用档的可用射程和移动组合保持一致。测试只计算五维，不加续战技能。',
    '### 门槛和极端组',
    scan,
    '每个门槛 12,000 局，起始种子 50000000。攻 4 血 6 兼顾互换和控制长局。另测将高费均衡位向血量倾斜的版本，24,000 局直接互换为 '+pct(guide.trade)+'，不建议让所有高费兵都偏血。全套偏攻压力测试中，偏攻方对水晶的平均伤害由 '+(ref.attack.crystalDamage/ref.attack.count).toFixed(2)+' 变为 '+(pressure.attack.crystalDamage/pressure.attack.count).toFixed(2)+'。全套偏血时，末段连续或间隔参加至少三轮战斗占比为 '+pct(pressure.health.phases[2][2])+'，对照为 '+pct(ref.health.phases[2][2])+'。极端堆血仍需要逐卡观察。',
    '[门槛比较](pace.csv) · [最终联测](pace-middle.csv) · [无加价对照](pace-flat.csv) · [偏血方案](pace-guide.csv) · [极端组](pace-stress.csv) · [极端对照](pace-control.csv)'
  ].join('\n\n')
  return {doc,pace,note}
}
