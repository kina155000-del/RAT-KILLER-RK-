//! Engine-independent career, progression and deterministic simulation rules.
use crate::catalog::*;

pub type Career = [[i64; 3]; 5];
pub const TITLE_STARS: [i64; 6] = [0, 3, 9, 18, 30, 45];
pub const TITLES: [&str; 6] = [
    "Aprendiz",
    "Operador",
    "Técnico",
    "Especialista",
    "Maestro",
    "Leyenda de campo",
];
pub const FIELD_THRESHOLDS: [i64; 6] = [0, 1, 3, 6, 10, 15];

pub fn career_total(career: &Career, difficulty: i64) -> i64 {
    career
        .get(difficulty as usize)
        .map_or(0, |r| r.iter().sum())
}
pub fn unlocked(career: &Career) -> i64 {
    let mut highest = 0;
    for d in 0..4 {
        if career_total(career, d as i64) < CAREER_REQUIRED[d] || career[d][1] + career[d][2] == 0 {
            break;
        }
        highest = d as i64 + 1;
    }
    highest
}
pub fn career_goal(d: i64) -> i64 {
    POPULATIONS.get(d as usize).map_or(0, |p| (p + 1) / 2)
}
pub fn target(d: i64, mode: i64) -> i64 {
    let count = *POPULATIONS.get(d as usize).unwrap_or(&0);
    if mode == 1 {
        (count as f64 * 0.75).round() as i64
    } else {
        count
    }
}
pub fn can_play(career: &Career, bypass: bool, d: i64, mode: i64) -> bool {
    (0..3).contains(&mode) && d >= 0 && d <= if bypass { 4 } else { unlocked(career) }
}
pub fn rank_index(kills: i64) -> i64 {
    RANK_KILLS.iter().rposition(|k| kills >= *k).unwrap_or(0) as i64
}
pub fn rank_bonus(before: i64, after: i64) -> i64 {
    let from = rank_index(before) + 1;
    let to = rank_index(after);
    (from..=to).map(|i| RANK_REWARDS[i as usize]).sum()
}
pub fn contract_bonus(value: i64, d: i64) -> i64 {
    CONTRACT_PAY
        .get(d as usize)
        .map_or(0, |pay| pay + value * (d + 1))
}
pub fn equip_value(id: &str, level: i64) -> Option<f64> {
    equipment(id).map(|e| e.values[level.clamp(1, e.values.len() as i64) as usize - 1])
}
pub fn equip_license(id: &str, level: i64) -> i64 {
    equipment(id)
        .and_then(|e| {
            level
                .checked_sub(1)
                .and_then(|i| e.licenses.get(i as usize))
        })
        .copied()
        .unwrap_or(0)
}
pub fn helper_price(role: &str, slot: i64, tier: i64) -> i64 {
    if !HELPER_ROLES.contains(&role) || !(0..3).contains(&slot) || !(0..3).contains(&tier) {
        return 0;
    }
    let base = equipment(role).unwrap().costs[tier as usize];
    (base * SLOT_PRICE[slot as usize] + 99) / 100
}
pub fn upgrade_price(id: &str, level: i64) -> i64 {
    let Some(item) = item(WEAPONS, id) else {
        return 0;
    };
    let base = (item.price.max(100) as f64) * 0.15;
    (base * 1.25_f64.powi((level.clamp(1, MAX_WEAPON_LEVEL) - 1) as i32)).round() as i64
}
pub fn reward_for(id: &str, gold_active: bool) -> f64 {
    species_reward(id).unwrap_or(0.0)
        * if gold_active && id != "gold" {
            2.0
        } else {
            1.0
        }
}
pub fn goals(d: i64, mode: i64) -> [i64; 3] {
    let bronze = career_goal(d);
    let gold = target(d, mode);
    [
        bronze,
        bronze + ((gold - bronze) as f64 * 0.60).ceil() as i64,
        gold,
    ]
}
pub fn medal(d: i64, mode: i64, delivered: i64) -> i64 {
    goals(d, mode)
        .into_iter()
        .filter(|g| delivered >= *g)
        .count() as i64
}
pub fn stars(records: &Career) -> i64 {
    records
        .iter()
        .enumerate()
        .map(|(d, row)| {
            row.iter()
                .enumerate()
                .map(|(m, n)| medal(d as i64, m as i64, *n))
                .sum::<i64>()
        })
        .sum()
}
pub fn required_personal(d: i64, mode: i64) -> i64 {
    let objective = if mode == 0 {
        career_goal(d)
    } else {
        target(d, mode)
    };
    (objective as f64 * 0.35).ceil() as i64
}
pub fn seal_bit(d: i64, mode: i64) -> i64 {
    if !(0..5).contains(&d) || !(0..3).contains(&mode) {
        0
    } else {
        1 << (d * 3 + mode)
    }
}
pub fn seals(mask: i64) -> i64 {
    (mask & MAX_FIELD_MASK).count_ones() as i64
}
pub fn field_rank(mask: i64) -> i64 {
    let count = seals(mask);
    FIELD_THRESHOLDS
        .iter()
        .rposition(|n| count >= *n)
        .unwrap_or(0) as i64
}
pub fn title(count: i64) -> &'static str {
    TITLES[TITLE_STARS.iter().rposition(|n| count >= *n).unwrap_or(0)]
}
pub fn field_text(mask: i64) -> String {
    let rank = field_rank(mask);
    let count = seals(mask);
    if rank == 5 {
        "Dominio de campo V · 15/15 sellos".to_string()
    } else {
        format!(
            "Dominio de campo {rank}/5 · {count}/{} sellos",
            FIELD_THRESHOLDS[rank as usize + 1]
        )
    }
}
pub fn half(value: f64) -> f64 {
    if !value.is_finite() {
        0.0
    } else {
        (value.clamp(0.0, MAX_COUNTER as f64) * 2.0).floor() * 0.5
    }
}
pub fn upgraded_stats(damage: i64, cooldown: f64, mag: i64, level: i64) -> (i64, f64, i64) {
    let n = level.clamp(1, MAX_WEAPON_LEVEL) - 1;
    (
        (damage as f64 * (1.0 + n as f64 * 0.12)).round() as i64,
        cooldown * 0.965_f64.powi(n as i32),
        mag + if mag > 0 { n / 3 } else { 0 },
    )
}
pub fn mastery_stats(damage: i64, cooldown: f64, reload: f64, mask: i64) -> (i64, f64, f64) {
    let rank = field_rank(mask) as f64;
    (
        (damage as f64 * (1.0 + 0.02 * rank)).round() as i64,
        cooldown * (1.0 - 0.025 * rank),
        reload * (1.0 - 0.02 * rank),
    )
}
pub fn species_roll<F: FnMut() -> f64>(d: i64, mut roll: F) -> &'static str {
    let d = d.clamp(0, 4);
    if roll() < 0.0005 {
        return "gold";
    }
    if roll() < MUTANTS[d as usize] {
        let n = roll();
        if d >= 3 && n < 0.24 {
            return "tank";
        }
        if d >= 2 && n < 0.48 {
            return "radio";
        }
        return "mutant";
    }
    if roll() < 0.12 + d as f64 * 0.035 {
        return "fast";
    }
    if roll() < 0.25 { "mouse" } else { "common" }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn catalogue_parity() {
        assert_eq!(
            (WEAPONS.len(), TRAPS.len(), EQUIPMENT.len(), SUITS.len()),
            (13, 7, 20, 3)
        );
        for &id in &WEAPON_ORDER {
            assert!(item(WEAPONS, id).is_some());
        }
        for &id in &HELPER_ROLES {
            assert_eq!(equipment(id).unwrap().costs.len(), 3);
        }
        assert_eq!(
            [
                helper_price("assistant", 0, 0),
                helper_price("assistant", 1, 0),
                helper_price("assistant", 2, 0)
            ],
            [350, 560, 840]
        );
        assert_eq!(reward_for("gold", true), 500.0);
        assert_eq!(reward_for("mouse", true), 1.0);
    }
    #[test]
    fn genuine_unlocks_and_mastery() {
        let mut c = Career::default();
        assert!(can_play(&c, false, 0, 2));
        assert!(!can_play(&c, false, 4, 2));
        assert!(can_play(&c, true, 4, 2));
        assert_eq!(unlocked(&c), 0);
        c[0] = [2, 0, 0];
        assert_eq!(unlocked(&c), 0);
        c[0] = [1, 1, 0];
        assert_eq!(unlocked(&c), 1);
        assert_eq!(goals(4, 2), [100, 160, 200]);
        assert_eq!(stars(&[[200; 3]; 5]), 45);
        assert_eq!(field_rank(MAX_FIELD_MASK), 5);
        assert_eq!(required_personal(0, 2), 7);
    }
    #[test]
    fn exact_money_and_rank() {
        assert_eq!(rank_bonus(49, 400), 390);
        assert_eq!(rank_bonus(400, 49), 0);
        assert_eq!(half(1.75), 1.5);
        assert_eq!(half(f64::NAN), 0.0);
        assert_eq!(target(2, 1), 53);
        assert_eq!(upgrade_price("broom", 1), 15);
    }
    #[test]
    fn native_roulette_consumes_same_draws() {
        let mut draws = [0.0001].into_iter();
        assert_eq!(species_roll(4, || draws.next().unwrap()), "gold");
        let mut draws = [0.5, 0.25, 0.1].into_iter();
        assert_eq!(species_roll(4, || draws.next().unwrap()), "tank");
        let mut draws = [0.5, 0.8, 0.7, 0.1].into_iter();
        assert_eq!(species_roll(0, || draws.next().unwrap()), "mouse");
    }
}
