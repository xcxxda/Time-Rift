# 时序裂隙 · Godot V1.0 候选版

双击本目录的 [play.cmd](play.cmd) 或上一级的 [启动时序裂隙.cmd](../启动时序裂隙.cmd)。可用 Godot 4.8 导入 [project.godot](project.godot)，按 F5 运行。已在本机 Windows 上用实际启动脚本、Vulkan 和 Godot 无头模式验证。

[主菜单](reports/lobby.png) · [选择阵容](reports/custom.png) · [首发三选一](reports/opening.png) · [预放置](reports/preview.png) · [战场](reports/battle.png) · [移动](reports/movement.png) · [临时网格](reports/grid.png) · [攻击](reports/attack.png) · [结算](reports/result.png)

## 动态行动与移动更新

拖出移动范围时，移动虚影会吸附到合理的可达格。点击预移动虚影可撤销，拖动可改位。仅敌方可以进攻时仍会显示行动栏。F8 面板顶部切换到移动交互和开关页。[查看实测与截图](docs/FLOW.md)

## 开始对战

- **快速对战** 默认使用蓝方裂隙追击、红方霜誓防线和种子 1103。人机布阵和同屏双人可以在上方切换阵营，分别选择牌组。点种子按钮可更换序列。要指定整数种子可编辑 [data/ui.json](data/ui.json)。
- **首发英雄** 从三名候选英雄中选一名。金色虚影预览当前位置，带勾的虚影表示已列入计划。提交前可拖动虚影或点「重选英雄」。另外两名英雄保留在候补区，后续回合可手动选择。
- **战场方向** 当前玩家的水晶在下方，对手在上方。同屏模式切换玩家时先遮挡画面，点「进入战场」后视角翻转。默认隐藏六边形线框。按住 Alt 临时显示网格和坐标，也可在菜单里常开。
- **部署** 拖动手牌到己方有效位置，或先点手牌再点地面亮点。装备要选己方合法英雄。拖到无效位置松手会取消这次拖动。双方提交后结算。
- **施法** 预先指定法术和奇物。友方增益绑定实例，敌方落点固定。线形区域点起点和相邻格确定方向，传送先点友军再点空格。移动中和攻击轮的效果按窗口自动释放。
- **移动** 拖动棋子或先点棋子再点落点。点敌人表示追随，按住 Shift 点占用格可规划换位。虚线显示计划路线。双方都确认后，按照移动力、种子和落点冲突结算。
- **攻击** 当前攻击者有金色光圈。左键点红色目标，或从攻击者拖向目标。也可跳过。建筑按攻速行动。
- **操作** 右键查看手牌、棋子、预放置单位或首发英雄详情，再点右键关闭。金色为攻击，红色为生命。Esc 取消当前选择或开关菜单，F11 切换全屏。对局结束可导出回放，屏幕提示实际保存路径。
- **胜负** 摧毁对手水晶或使对手卡组中的全部英雄、小兵和建筑均在墓地即获胜。衍生物会占据场上名额，不计入卡组耗尽判定。只有模拟器设有 60 回合统计上限，玩家遇到永久对峙可从菜单返回主界面。

## 收藏与组牌

[浏览收藏簿](reports/album.png) · [编辑牌组](reports/builder.png) · [查看全部 128 张插图](reports/all-cards.png)

- 从主菜单或选阵页打开「收藏与组牌」。点击类型、费用、星标组合筛选，搜索框可查名称、词条和效果。滚轮或左右方向键翻页。右键查看详情。
- 右侧可新建牌组，或点击预设创建独立副本。点击卡牌或拖到右栏加入，点右栏条目移除一张，点击英雄头像移除该英雄。可撤销增减操作，费用曲线统计非英雄牌。鼠标放在右栏时滚轮单独滚动牌组。
- 名称限 1 至 10 字，保存时检查重名、候选英雄人数、同名上限及卡库编号。当前配置需要 3 名不同的候选英雄，总张数没有固定限制。保存后可改名、编辑、删除或点击「出战」。预设牌组会保留。
- 星标和自组牌写入本机 `user://collection-v1.json`，Windows 默认路径为 `%APPDATA%\Godot\app_userdata\时序裂隙\collection-v1.json`。读取失败时保留原文件并暂停写入。界面测试使用 [独立的测试存档](reports/test-collection.json)。

## 运行方式

这是可以直接运行和编辑的本地工程。界面、输入、绘制和动画由 Godot 的 GDScript 实现。[ui/bridge.gd](ui/bridge.gd) 用本地标准输入输出管道连接 [ui/bridge.mjs](ui/bridge.mjs)，与批量模拟共用 [engine](engine) 下的同一套规则。无需浏览器、端口、网络账号或 npm 安装。

需要 Godot 4.8、Node.js 24 和 Python 3。启动时执行随包的 [validate_catalog.py](validate_catalog.py)，校验错误会阻止开局。当前机器的 Godot 路径已写入启动脚本，Node 和 Python 路径见 [data/runtime.json](data/runtime.json)。移动到另一台电脑或原安装路径失效时，设置 GODOT、RIFT_NODE、RIFT_PYTHON 环境变量指向各自的可执行文件，或使用 PATH 中的 godot、node、python。本工程依赖磁盘上的资源和脚本，尚未打包为自带运行时的独立安装程序。

[docs](docs) 留存候选包中的原始说明，其中的历史版本数字和“尚未模拟”是输入材料的状态。当前使用 [CARD_CATALOG.json](CARD_CATALOG.json) 的 1.0-candidate 数据，共 8 英雄、72 小兵、12 建筑、20 法术、10 奇物、6 装备。规则见 [GAME_RULES](docs/GAME_RULES.md)，成本曲线见 [CARD_DESIGN_SPEC](docs/CARD_DESIGN_SPEC.md)，实测结果在 [reports](reports)。

## 19 项待定规则的试用值

下表列出本次原型运行参数，均可调整，并未作为定稿规则。主要入口为 [data/rules.json](data/rules.json)、[data/map_config.json](data/map_config.json)、[data/ui.json](data/ui.json) 和 [data/decks.json](data/decks.json)。改动后重新启动游戏，重新模拟时保留旧配置以便对照。

|项目|当前试用值|配置键|
|---|---|---|
|地图|7 行，宽度 8、9 格交错，共 59 格。两侧各 11 个出生格。两座水晶位于 (-4,0)、(4,0)|map_config 的 shape、halfWidth、halfHeight、holes、spawn、heroSpawn、crystals|
|水晶生命|30|crystal.hp|
|卡组和抽牌|不强制总张数。八套测试牌各 26 张含 3 名英雄。起手 4 张，每回合抽 1 张含首轮。手牌上限 10，超出入墓。换牌 0 次，疲劳 0|deck.size、opening、draw、limit、overflow、mulligan、fatigue|
|法力|从 0 起每轮加 1，上限 10，每轮回满，不结转。可另列每轮曲线|mana.initial、growth、cap、refill、carry、curve|
|英雄|开局三选一。其余两名留在候补区，后续每轮最多再部署一名。初始落点优先级可调|deploy.heroes、deploy.heroesPerRound、ui.front|
|部署公开|双方都提交后，在结算时公开。换牌始终隐藏|visibility.cards|
|法术公开|触发才公开，提前公开选项为 commit|visibility.spells|
|建筑阻挡|无阻挡词条时默认不挡经过或弹道，仍占据终点|movement.blocks_movement、blocks_projectiles|
|反击次数|主动攻击、反击和主动跳过共用一次机会。R 反击，F 放弃并保留机会，不限时，不递归|combat.counterConsumes|
|同一窗口伤害|按稳定列表顺序，另可选 reverse 或 random|combat.simultaneousOrder|
|争格回退|优先相邻空格，无空格时沿路径倒退，必要时保留起点|movement.fallback|
|装备|每名英雄 2 槽，拒绝超限。可选替换最早装备。按生命上限的差值调整生命|equipment.slots、replace、healthChange|
|奇物|默认费用 0，按单卡次数和触发条件扣次|mana.relicCost|
|水晶伤害|接受近战和直线普通伤害，拒绝范围与贯穿。法术白名单为陨星坠落和月陨脉冲。贯穿免疫固定|crystal.melee、line、area、spells|
|同时失败|默认平局。可选 crystalFirst|tie|
|防御|暂不参与，可选 flat 按点减伤|combat.defense|
|召唤失败|部署费用返还，卡留在手中。已经释放但落空的法术正常耗费|deploy.refundFailed|
|复活|优先英雄出生格，满员或占满时下轮重试，比例生命向上取整|revive.place、blocked、rounding|
|施法距离|优先卡牌 cast_range，空值使用全局距离，默认无限。锚点默认为任意己方实体，传送另按主体距离检查|spells.range、anchor、radius、teleportWindow|

## 卡牌执行与需核对的文字

原始卡库保持不变。执行器使用结构化 effects，界面保留原文。部分字段和卡面不能完全对应，以下是可以影响实战的差异。

- 古弩守望者的文字写下轮攻击减 1，数据是正 1。当前按数据加 1。
- 远界弩手、日冕神射手的文字分别要求距离恰好 4、5，数据未给出距离条件。当前合法普通攻击均有该项加成。
- 晶簇工匠的文字指定修复建筑，数据仅给出攻击后恢复 2 和单个目标，当前使用相邻受伤友方单位的通用恢复逻辑。
- 火炮阵地按手动选取普通攻击目标结算结构化主目标和邻格伤害各 2。伤害模式由 combat.artillery 控制。
- 维克的复活延迟字段和“下一回合”表述有歧义。revive.fixedHpNextRound 开启时，固定生命的该项复活在下一轮执行。英雄进阶技能按所属条件和进阶状态触发。

调整卡牌时先在卡库补全或修改结构化字段，避免靠中文文案解析或按牌名写分支。候选包自带校验器固定了分类数量，扩池时需要同步更新计数、校验器和测试。新效果在 [engine/schema.mjs](engine/schema.mjs) 声明并接入对应的结算模块，再加规则测试。未识别的类型、触发器和条件将拒载。

美术由内置 image_gen 原创生成，未使用其他游戏的角色或美术文件。[art](art) 包含主视觉、遗迹战场 [citadel.png](art/citadel.png)、收藏簿 [grimoire.png](art/grimoire.png) 和八张 4×4 图集，插图按 [illustrations.json](data/illustrations.json) 的序号切分。新增图集时同步修改 [painting.gd](ui/painting.gd) 中的加载数量和图集测试。完整提示词见 [prompts.txt](art/prompts.txt)。卡图是按棋子和卡面尺寸设计的图集切片，放大时细节有限。衍生棋子复用灵体插图。

## 界面测试与复现

在本目录打开 PowerShell，运行 `.\verify.ps1 -InterfaceOnly`。该模式校验卡库，执行除模拟测试以外的 Node 功能测试、Godot 管道测试、界面交互、240 帧水晶绘制及本次客户端回放校验。它不会运行牌组训练、批量模拟或改写 BP 审计。单独执行 `.\verify.ps1` 会额外运行模拟器的单元测试、静态 BP 审计和历史回放校验。

- [44 项功能测试](reports/ui-regression.log) 覆盖规则、自组牌校验、牌组隔离和图片资源。
- [Godot 管道](reports/bridge.log) 验证 128 张卡牌、8 套预设和首回合交互。
- [界面测试](reports/smoke.log) 覆盖双视角下的 59 个格子及边界、收藏筛选、自组牌翻页与增删、首发选择、拖放与撤销、移动、瞄准、右键详情及同屏交接。
- [实机截图日志](reports/launcher.log) 由启动脚本进入截图模式生成。重新截图可在本目录运行 `.\play.cmd --resolution 1600x900 -- --capture`。测试会更新 [客户端回放](reports/client-replay.json) 和测试存档。
- [历史 BP 明细](reports/bp.md) 单列费用和身材的复算结果，效果估值读取卡库。

## 历史模拟的复现方法

以下命令会重写相应模拟结果。先保存仍然需要的旧报告。短试验命令只将估计打印到终端，不改动游戏数据。

```powershell
node sim/trial.mjs data/decks.json 40
node sim/batch.mjs 1000 20261229
node sim/batch.mjs 1000 20261229 --baseline
node sim/replay.mjs --match 0 1 20269229 reports/selected.json
node sim/replay.mjs reports/selected.json --step
```

[逐局索引](reports/matches.jsonl) 每行包含左右卡组下标、种子、提交顺序、回合及结果等摘要。用 left、right、seed 替换上例中的三个数字。若该行 reverse 为 true，生成回放命令末尾加 --reverse。完整回放带有配置、初始牌组、地图、操作与事件，校验时还需匹配版本的引擎和卡库。

## 历史报告与限制

[早期 24 张测试牌](reports/baseline/simulation.md)、[此前的 26 张测试牌](reports/previous-opening/simulation.md) 和 [首发三选一版本](reports/simulation.md) 的报告来自不同阶段。本次界面与场地更新没有进行牌组训练或重新平衡，也未修改单卡与预设牌组。

历史统计的总场次包括平局和达到回合上限的对局。不同规则、种子和策略下的胜率不能直接比较，也不能据此推断玩家体验。报告中的建筑保护次数以嘲讽建筑承接普通攻击近似。组合出现表示同一方在同一局使用了两张卡，不要求同时在场。
