# V1.0 卡牌效果执行参考

本游戏采用少量通用操作，不为每张卡写专属代码。所有卡牌的`effects`数组由通用事件执行器读取。`effect_text`只负责显示。

## 1. 结构

每条效果至少包含：

```json
{
  "trigger": "on_attack_hit",
  "type": "deal_damage",
  "condition": "target_is_damaged",
  "amount": 2,
  "duration": "current_round"
}
```

- `trigger`：何时检查效果。
- `type`：执行哪一种通用操作。
- `condition`：可选命名条件，由ConditionRegistry判断。
- 其余字段是该操作的参数。
- `once_per_round`、`max_triggers_per_round`、`max_triggers`、`expires`、`duration`用于限制频率和生命周期。

## 2. 仅有12种通用操作

| 操作 | 用途 | 常用参数 |
|---|---|---|
| `deal_damage` | 造成伤害 | `amount`（也兼容`damage`）、`primary_damage`、`adjacent_damage`、`unit_damage`、`building_damage`、`adjacent_enemy_damage`、`crystal_damage`、`radius`、`target_rule`、`max_targets`、`piercing` |
| `modify_stat` | 临时或装备数值变化 | `stat`、`amount`、`duration`、`target_rule`、`minimum` |
| `restore` | 治疗或修复 | `resource`、`amount`（也兼容`heal`）、`building_heal`、`crystal_heal`、`target_rule`、`radius`、`max_targets` |
| `summon` | 召唤衍生小兵 | `token`、`count`、`placement`、`requires_free_minion_slot` |
| `grant_keyword` | 获得关键词 | `keyword`、`charges`、`duration` |
| `mark` | 标记目标供下一次友军攻击利用 | `next_ally_attack_bonus_damage`、`consume_on_next_ally_attack` |
| `control_movement` | 停止或限制移动 | `control`（如`stop`）、`move_reduction`、`duration` |
| `move_unit` | 传送/移动友方单位 | `max_distance_from_current_position`、`destination` |
| `reflect_damage` | 反伤 | `amount`、`once_per_round` |
| `reduce_damage` | 减少受到的伤害 | `amount`、`condition` |
| `increment_counter` | 记录进阶/成长计数 | `counter`、`amount`、`evolution_threshold` |
| `revive` | 特殊复活 | `delay_full_rounds`、`health_fraction`/`health`、`uses`、`condition` |

不允许在执行器中新增`某某卡专用操作`。如果新卡需要新效果，优先组合以上12种操作。

## 3. 触发事件

当前V1.0卡池使用以下事件：

- `passive`
- `on_summon`
- `on_round_start`
- `on_round_end`
- `on_attack_phase_start`
- `on_attack`
- `on_attack_hit`
- `on_attack_received`
- `on_damage_received`
- `on_counterattack_hit`
- `after_attack`
- `on_follow_move_success`
- `on_death`
- `on_kill`
- `on_friendly_minion_death`
- `on_hero_death`
- `on_evolution`
- `on_enemy_enter_hex`
- `on_enemy_end_move_hex`
- `on_enemy_end_move_area`
- `on_spell_resolution`
- `on_relic_activation`
- `on_equip`
- `on_divine_shield_removed`
- `on_round_interval`
- `on_after_movement`

`on_spell_resolution`使用`phase`区分`pre_move`、`during_move`、`attack_phase`；`on_relic_activation`同样使用`phase`区分时机。

## 4. 命名条件

当前数据使用的条件谓词：

- `target_is_damaged`
- `target_moved_this_round`
- `target_is_building`
- `target_is_crystal`
- `target_is_building_or_crystal`
- `target_has_taunt`
- `attack_distance_eq_4`
- `did_not_move_this_round`
- `damage_was_dealt`
- `distance_to_hero_lte_2`
- `friendly_minion_died_this_round`
- `evolved_and_first_friendly_minion_death_this_round`
- `evolved_and_kill_count_after_evolution_gte_2`
- `soul_marks_gte_5`
- `at_least_3_friendly_minions_have_died_after_hero_death`

条件以命名谓词注册；未知条件必须在加载卡池时报告错误，不得静默视为true或false。

## 5. 必须统一执行的规则

1. 所有伤害进入统一伤害队列；反击、死亡、亡语、击杀/进阶顺序不可绕过。
2. `deal_damage`的溅射不是第二次普通攻击，不再次触发攻击命中链。
3. `summon`必须检查每方7个小兵上限；Token同样占位。
4. `grant_keyword`的`divine_shield`只能抵挡一次伤害事件；没有普通护盾。
5. `mark`只增强下一次友军攻击，触发后立刻消耗。
6. `modify_stat`必须有明确持续时间；回合结束时清理过期修正。
7. `revive`只能由明确卡牌条件触发，不能作为通用复活。
8. `move_unit`遵守空格、移动范围、建筑阻挡和同步移动规则。
9. 所有随机目标/顺序使用对局seed并写入日志。
10. 未识别操作、触发或条件必须让卡牌加载失败并输出错误。

## 6. 复杂度约束

V1.0核心效果操作固定为12种。新增卡牌优先复用现有操作组合，不增加新的专属触发系统。确实需要扩展时，先更新本文件、JSON Schema和自动化测试，再加入卡牌。
