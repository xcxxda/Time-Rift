#!/usr/bin/env python3
"""Static validator for the Shixu Liexia TCG V1.0 candidate card catalog."""
from __future__ import annotations
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent
CATALOG_PATH = ROOT / "CARD_CATALOG.json"
EXPECTED = {
    "hero": 8,
    "minion": 72,
    "building": 12,
    "spell": 20,
    "relic": 10,
    "equipment": 6,
}
ALLOWED_SPELL_TIMINGS = {"pre_move", "during_move", "attack_phase"}
ALLOWED_EFFECT_TYPES = {
    "deal_damage", "modify_stat", "restore", "summon", "grant_keyword", "mark",
    "control_movement", "move_unit", "reflect_damage", "reduce_damage",
    "increment_counter", "revive"
}
ALLOWED_TRIGGERS = {
    "passive", "on_summon", "on_round_start", "on_round_end", "on_attack_phase_start",
    "on_attack", "on_attack_hit", "on_attack_received", "on_damage_received",
    "on_counterattack_hit", "after_attack", "on_follow_move_success", "on_death",
    "on_kill", "on_friendly_minion_death", "on_hero_death", "on_evolution",
    "on_enemy_enter_hex", "on_enemy_end_move_hex", "on_enemy_end_move_area",
    "on_spell_resolution", "on_relic_activation", "on_equip",
    "on_divine_shield_removed", "on_round_interval", "on_after_movement"
}
ALLOWED_CONDITIONS = {
    "target_is_damaged", "target_moved_this_round", "target_is_building",
    "target_is_crystal", "target_is_building_or_crystal", "target_has_taunt",
    "attack_distance_eq_4", "did_not_move_this_round", "damage_was_dealt",
    "distance_to_hero_lte_2", "friendly_minion_died_this_round",
    "evolved_and_first_friendly_minion_death_this_round",
    "evolved_and_kill_count_after_evolution_gte_2", "soul_marks_gte_5",
    "at_least_3_friendly_minions_have_died_after_hero_death"
}
REQUIRED_BASE = {"id", "name", "type", "cost", "rarity", "effect_text", "effects", "balance_status"}

def main() -> int:
    data = json.loads(CATALOG_PATH.read_text(encoding="utf-8"))
    cards = data.get("cards", [])
    errors: list[str] = []
    ids = [c.get("id") for c in cards]
    if len(ids) != len(set(ids)):
        errors.append("卡牌ID存在重复。")
    counts = {}
    for kind in EXPECTED:
        counts[kind] = sum(c.get("type") == kind for c in cards)
    if counts != EXPECTED:
        errors.append(f"卡牌数量不匹配：{counts}，期望：{EXPECTED}")
    if data.get("card_count") != sum(EXPECTED.values()):
        errors.append("card_count 与实际卡牌数量不一致。")
    if data.get("counts_by_type") != EXPECTED:
        errors.append("counts_by_type 与期望数量不一致。")

    for card in cards:
        cid = card.get("id", "<missing-id>")
        missing = REQUIRED_BASE - set(card)
        if missing:
            errors.append(f"{cid}: 缺少基础字段 {sorted(missing)}")
        if not isinstance(card.get("effects"), list):
            errors.append(f"{cid}: effects 必须是数组")
        else:
            for effect in card["effects"]:
                if effect.get("type") not in ALLOWED_EFFECT_TYPES:
                    errors.append(f"{cid}: 未知通用效果操作 {effect.get('type')}")
                if effect.get("trigger") not in ALLOWED_TRIGGERS:
                    errors.append(f"{cid}: 未知trigger {effect.get('trigger')}")
                if effect.get("condition") is not None and effect.get("condition") not in ALLOWED_CONDITIONS:
                    errors.append(f"{cid}: 未知condition {effect.get('condition')}")

        kind = card.get("type")
        if kind in {"hero", "minion", "building"}:
            stats = card.get("stats")
            needed = {"attack", "health", "defense", "move", "attack_speed", "range"}
            if not isinstance(stats, dict) or not needed.issubset(stats):
                errors.append(f"{cid}: stats字段不完整")
            else:
                if kind == "minion":
                    if not 1 <= stats["range"] <= 6:
                        errors.append(f"{cid}: 小兵攻击范围必须为1至6")
                    if not 1 <= stats["move"] <= 4:
                        errors.append(f"{cid}: 小兵移动力必须为1至4")
                    if not 1 <= stats["attack_speed"] <= 5:
                        errors.append(f"{cid}: 小兵攻击速度必须为1至5")
                    expected_pattern = "line" if stats["range"] > 1 else "melee"
                    if card.get("attack_pattern") != expected_pattern:
                        errors.append(f"{cid}: attack_pattern与range不一致")
                if kind == "building" and stats["move"] != 0:
                    errors.append(f"{cid}: 建筑不可移动，move必须为0")
        elif kind == "spell":
            if card.get("submit_phase") != "before_movement_orders":
                errors.append(f"{cid}: 法术必须在移动指令前提交")
            if card.get("timing") not in ALLOWED_SPELL_TIMINGS:
                errors.append(f"{cid}: 非法法术结算窗口 {card.get('timing')}")
            if card.get("tracks_enemy_unit") is not False:
                errors.append(f"{cid}: 敌方法术不得追踪移动目标")
            if not isinstance(card.get("effects"), list) or not card["effects"]:
                errors.append(f"{cid}: 法术必须有结构化effects")
            if card.get("budget_bp") is not None:
                if card.get("over_budget"):
                    errors.append(f"{cid}: 法术超预算")
                if card.get("estimated_bp", 0) < card["budget_bp"] * 0.85:
                    errors.append(f"{cid}: 法术低于预算85%，需要复核")
        elif kind == "relic":
            if card.get("activation_by_hero") is not False:
                errors.append(f"{cid}: 奇物不得要求英雄施放")
            if card.get("uses_per_game", 0) < 1:
                errors.append(f"{cid}: 奇物必须有有限使用次数")
            if card.get("total_effect_bp", 0) > 18:
                errors.append(f"{cid}: 奇物总价值估值超过18 BP")
        elif kind == "hero":
            if card.get("cost") != 0:
                errors.append(f"{cid}: 英雄首次部署应为免费")
            if not card.get("death_rule"):
                errors.append(f"{cid}: 英雄必须定义死亡规则")

        if kind in {"minion", "building"}:
            if card.get("over_budget"):
                errors.append(f"{cid}: 单位/建筑超预算")
            if card.get("estimated_bp", 0) < card.get("budget_bp", 0) * 0.85:
                errors.append(f"{cid}: 单位/建筑低于预算85%，需要复核")

    if errors:
        print("V1.0静态校验失败：")
        for e in errors:
            print("-", e)
        return 1

    print("V1.0静态校验通过")
    print("卡牌数量：", counts)
    print("总数：", len(cards))
    print("法术结算窗口：", {
        t: sum(c.get("timing") == t for c in cards if c.get("type") == "spell")
        for t in sorted(ALLOWED_SPELL_TIMINGS)
    })
    print("注意：本脚本只验证结构和静态BP，不验证真实对局胜率。")
    return 0

if __name__ == "__main__":
    raise SystemExit(main())
