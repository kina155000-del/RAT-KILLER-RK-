//! Durable mutation logic. The engine adapter commits the returned snapshot
//! through the existing atomic disk transaction; rejected actions never mutate it.
use crate::{catalog::*, domain::*};
use std::collections::BTreeMap;

#[derive(Debug, Clone, PartialEq)]
pub struct ProfileState {
    pub coins: f64,
    pub total_kills: i64,
    pub matches: i64,
    pub wins: i64,
    pub career: Career,
    pub mastery: Career,
    pub all_missions_unlocked: bool,
    pub weapon_seals: BTreeMap<String, i64>,
    pub weapons: BTreeMap<String, i64>,
    pub equipment: BTreeMap<String, i64>,
    pub helper_slots: BTreeMap<String, [i64; 2]>,
    pub suits: Vec<String>,
    pub traps: Vec<String>,
    pub equipped_weapon: String,
    pub equipped_suit: String,
    pub equipped_trap: String,
    pub last_settled_session: i64,
    pub cargo_session: i64,
    pub cargo_reward: f64,
    pub cargo_delivered: i64,
}
impl Default for ProfileState {
    fn default() -> Self {
        Self {
            coins: 0.0,
            total_kills: 0,
            matches: 0,
            wins: 0,
            career: Career::default(),
            mastery: Career::default(),
            all_missions_unlocked: false,
            weapon_seals: BTreeMap::new(),
            weapons: BTreeMap::from([("broom".into(), 1)]),
            equipment: BTreeMap::new(),
            helper_slots: BTreeMap::new(),
            suits: vec!["basic".into()],
            traps: vec!["snap".into()],
            equipped_weapon: "broom".into(),
            equipped_suit: "basic".into(),
            equipped_trap: "snap".into(),
            last_settled_session: 0,
            cargo_session: 0,
            cargo_reward: 0.0,
            cargo_delivered: 0,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Rejection {
    Invalid,
    Locked,
    Insufficient,
    Stale,
    ActiveMission,
    Maxed,
}
type Outcome = Result<(), Rejection>;

impl ProfileState {
    pub fn equipment_level(&self, id: &str) -> i64 {
        *self.equipment.get(id).unwrap_or(&1)
    }
    pub fn helper_level(&self, role: &str, slot: i64) -> i64 {
        if !HELPER_ROLES.contains(&role) || !(0..3).contains(&slot) {
            return 0;
        }
        if slot == 0 {
            return (self.equipment_level(role) - 1).clamp(0, 3);
        }
        self.helper_slots
            .get(role)
            .map_or(0, |extra| extra[slot as usize - 1].clamp(0, 3))
    }
    pub fn field_mask(&self, id: &str) -> i64 {
        *self.weapon_seals.get(id).unwrap_or(&0)
    }
    pub fn equipment_lock(&self, id: &str, level: i64) -> String {
        let license = equip_license(id, level);
        let unlocked = unlocked(&self.career);
        if unlocked < license {
            return format!("Requiere licencia {}", DIFFICULTY_NAMES[license as usize]);
        }
        if let Some(e) = equipment(id) {
            if level > 0 {
                if let Some(required) = e.stars.get(level as usize - 1) {
                    let current = stars(&self.mastery);
                    if current < *required {
                        return format!(
                            "Requiere {required} estrellas de maestría ({current}/{required})"
                        );
                    }
                }
            }
        }
        String::new()
    }
    pub fn helper_lock(&self, role: &str, slot: i64) -> String {
        if !HELPER_ROLES.contains(&role) || !(0..3).contains(&slot) {
            return "Ayudante no válido.".into();
        }
        let tier = self.helper_level(role, slot);
        if tier >= 3 {
            return String::new();
        }
        if slot > 0 && self.helper_level(role, slot - 1) == 0 {
            return format!("Adquiere primero el ayudante #{slot}.");
        }
        let license = slot.max(equip_license(role, tier + 1));
        if unlocked(&self.career) < license {
            return format!("Requiere licencia {}", DIFFICULTY_NAMES[license as usize]);
        }
        self.equipment_lock(role, tier + 1)
    }
    fn spend(&mut self, cost: i64) -> Outcome {
        if cost < 0 {
            return Err(Rejection::Invalid);
        }
        if self.coins < cost as f64 {
            return Err(Rejection::Insufficient);
        }
        self.coins -= cost as f64;
        Ok(())
    }
    fn unlocked_item(&self, item: &Item, require_license: bool) -> bool {
        rank_index(self.total_kills) >= item.rank
            && (!require_license || unlocked(&self.career) >= item.license)
    }
    pub fn action(
        &mut self,
        action: &str,
        id: &str,
        slot: i64,
        expected: i64,
        active: i64,
    ) -> Outcome {
        match action {
            "upgrade_helper" => {
                if !HELPER_ROLES.contains(&id) || !(0..3).contains(&slot) {
                    return Err(Rejection::Invalid);
                }
                if active != 0 {
                    return Err(Rejection::ActiveMission);
                }
                let tier = self.helper_level(id, slot);
                if tier >= 3 {
                    return Err(Rejection::Maxed);
                }
                if expected != -1 && expected != tier {
                    return Err(Rejection::Stale);
                }
                if !self.helper_lock(id, slot).is_empty() {
                    return Err(Rejection::Locked);
                }
                let cost = helper_price(id, slot, tier);
                if cost <= 0 {
                    return Err(Rejection::Invalid);
                }
                self.spend(cost)?;
                if slot == 0 {
                    self.equipment.insert(id.into(), tier + 2);
                } else {
                    let mut extra = [self.helper_level(id, 1), self.helper_level(id, 2)];
                    extra[slot as usize - 1] = tier + 1;
                    self.helper_slots.insert(id.into(), extra);
                }
            }
            "upgrade_equipment" => {
                let e = equipment(id).ok_or(Rejection::Invalid)?;
                let level = self.equipment_level(id);
                let cost = e.costs.get((level - 1) as usize).ok_or(Rejection::Maxed)?;
                if expected != -1 && level != expected {
                    return Err(Rejection::Stale);
                }
                if !self.equipment_lock(id, level).is_empty() {
                    return Err(Rejection::Locked);
                }
                self.spend(*cost)?;
                self.equipment.insert(id.into(), level + 1);
            }
            "buy_weapon" => {
                let it = item(WEAPONS, id).ok_or(Rejection::Invalid)?;
                if self.weapons.contains_key(id) {
                    return Err(Rejection::Invalid);
                }
                if !self.unlocked_item(it, true) {
                    return Err(Rejection::Locked);
                }
                self.spend(it.price)?;
                self.weapons.insert(id.into(), 1);
                self.equipped_weapon = id.into();
            }
            "upgrade_weapon" => {
                let level = *self.weapons.get(id).ok_or(Rejection::Invalid)?;
                if item(WEAPONS, id).is_none() {
                    return Err(Rejection::Invalid);
                }
                if level >= MAX_WEAPON_LEVEL {
                    return Err(Rejection::Maxed);
                }
                if expected != -1 && level != expected {
                    return Err(Rejection::Stale);
                }
                self.spend(upgrade_price(id, level))?;
                self.weapons.insert(id.into(), level + 1);
            }
            "buy_suit" => {
                let it = item(SUITS, id).ok_or(Rejection::Invalid)?;
                if self.suits.iter().any(|s| s == id) {
                    return Err(Rejection::Invalid);
                }
                if !self.unlocked_item(it, false) {
                    return Err(Rejection::Locked);
                }
                self.spend(it.price)?;
                self.suits = SUIT_ORDER
                    .iter()
                    .filter(|s| **s == id || self.suits.iter().any(|x| x == **s))
                    .map(|s| s.to_string())
                    .collect();
                self.equipped_suit = id.into();
            }
            "equip_weapon" => {
                if !self.weapons.contains_key(id) || item(WEAPONS, id).is_none() {
                    return Err(Rejection::Invalid);
                }
                self.equipped_weapon = id.into();
            }
            "equip_suit" => {
                if !self.suits.iter().any(|s| s == id) || item(SUITS, id).is_none() {
                    return Err(Rejection::Invalid);
                }
                self.equipped_suit = id.into();
            }
            "buy_trap" => {
                let it = item(TRAPS, id).ok_or(Rejection::Invalid)?;
                if self.traps.iter().any(|s| s == id) {
                    return Err(Rejection::Invalid);
                }
                self.spend(it.price)?;
                self.traps = TRAP_ORDER
                    .iter()
                    .filter(|s| **s == id || self.traps.iter().any(|x| x == **s))
                    .map(|s| s.to_string())
                    .collect();
                self.equipped_trap = id.into();
            }
            "equip_trap" => {
                if !self.traps.iter().any(|s| s == id) || item(TRAPS, id).is_none() {
                    return Err(Rejection::Invalid);
                }
                self.equipped_trap = id.into();
            }
            _ => return Err(Rejection::Invalid),
        }
        Ok(())
    }
    pub fn redeem(&mut self, code: &str) -> Outcome {
        match code {
            "RK10000" => {
                if self.coins > MAX_COUNTER as f64 - 10_000.0 {
                    return Err(Rejection::Maxed);
                }
                self.coins += 10_000.0;
            }
            "RKALL" => self.all_missions_unlocked = true,
            "RKMAX" => {
                for id in WEAPON_ORDER {
                    self.weapons.insert(id.to_owned(), MAX_WEAPON_LEVEL);
                }
                self.suits = SUIT_ORDER.map(str::to_owned).to_vec();
                self.traps = TRAP_ORDER.map(str::to_owned).to_vec();
                for e in EQUIPMENT {
                    self.equipment
                        .insert(e.id.to_owned(), e.values.len() as i64);
                }
                for role in HELPER_ROLES {
                    self.helper_slots.insert(role.to_owned(), [3, 3]);
                }
            }
            _ => return Err(Rejection::Invalid),
        }
        Ok(())
    }
    pub fn checkpoint(
        &mut self,
        active: i64,
        session: i64,
        reward: f64,
        delivered: i64,
    ) -> Outcome {
        if session != active
            || session <= self.last_settled_session
            || reward < self.cargo_reward
            || delivered < self.cargo_delivered
        {
            return Err(Rejection::Stale);
        }
        self.cargo_session = session;
        self.cargo_reward = half(reward);
        self.cargo_delivered = delivered;
        Ok(())
    }
    #[allow(clippy::too_many_arguments)]
    pub fn settle(
        &mut self,
        active: i64,
        session: i64,
        earned: f64,
        kills: i64,
        success: bool,
        d: i64,
        mode: i64,
        weapon: &str,
        personal: i64,
    ) -> Outcome {
        if session <= 0 || session != active || session <= self.last_settled_session {
            return Err(Rejection::Stale);
        }
        let next = self
            .total_kills
            .saturating_add(kills.clamp(0, MAX_COUNTER))
            .min(MAX_COUNTER);
        self.coins = (self.coins + half(earned)).min(MAX_COUNTER as f64);
        self.coins =
            (self.coins + rank_bonus(self.total_kills, next) as f64).min(MAX_COUNTER as f64);
        self.total_kills = next;
        self.matches = (self.matches + 1).min(MAX_COUNTER);
        self.wins = (self.wins + i64::from(success)).min(self.matches);
        if success
            && can_play(&self.career, self.all_missions_unlocked, d, mode)
            && self.cargo_session == session
            && self.cargo_delivered >= career_goal(d)
            && self.cargo_delivered <= kills
        {
            let goal = if mode == 0 {
                career_goal(d)
            } else {
                target(d, mode)
            };
            if kills >= goal {
                let (row, col) = (d as usize, mode as usize);
                self.career[row][col] = (self.career[row][col] + 1).min(1_000_000);
                self.mastery[row][col] = self.mastery[row][col].max(self.cargo_delivered);
                if self.weapons.contains_key(weapon)
                    && weapon == self.equipped_weapon
                    && personal <= kills
                    && personal >= required_personal(d, mode)
                {
                    self.weapon_seals
                        .insert(weapon.into(), self.field_mask(weapon) | seal_bit(d, mode));
                }
            }
        }
        self.last_settled_session = session;
        self.cargo_session = 0;
        self.cargo_reward = 0.0;
        self.cargo_delivered = 0;
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn codes_do_not_fabricate_credentials() {
        let mut p = ProfileState::default();
        p.redeem("RK10000").unwrap();
        p.redeem("RK10000").unwrap();
        assert_eq!(p.coins, 20_000.0);
        p.redeem("RKALL").unwrap();
        p.redeem("RKMAX").unwrap();
        assert_eq!(p.coins, 20_000.0);
        assert_eq!(unlocked(&p.career), 0);
        assert_eq!(stars(&p.mastery), 0);
        for role in HELPER_ROLES {
            assert_eq!(
                [
                    p.helper_level(role, 0),
                    p.helper_level(role, 1),
                    p.helper_level(role, 2)
                ],
                [3, 3, 3]
            );
        }
        assert_eq!(p.weapons.len(), 13);
        assert!(p.weapon_seals.is_empty());
    }
    #[test]
    fn independent_crew_and_stale_purchase() {
        let mut p = ProfileState {
            coins: 20_000.0,
            ..Default::default()
        };
        assert!(p.action("upgrade_helper", "assistant", 1, 0, 0).is_err());
        p.action("upgrade_helper", "assistant", 0, 0, 0).unwrap();
        assert!(p.action("upgrade_helper", "assistant", 0, 0, 0).is_err());
        assert!(p.action("upgrade_helper", "assistant", 1, 0, 0).is_err());
        p.career[0] = [1, 1, 0];
        p.action("upgrade_helper", "assistant", 1, 0, 0).unwrap();
        assert_eq!(p.coins, 19_090.0);
        assert_eq!(p.helper_level("assistant", 1), 1);
        assert_eq!(p.helper_level("assistant", 2), 0);
        assert!(p.action("upgrade_helper", "assistant", 2, 0, 0).is_err());
        p.career[1] = [1, 1, 1];
        p.action("upgrade_helper", "assistant", 2, 0, 0).unwrap();
        assert_eq!(p.coins, 18_250.0);
    }
    #[test]
    fn journal_exact_once_and_certification() {
        let mut p = ProfileState::default();
        p.checkpoint(1, 1, 12.5, 10).unwrap();
        assert!(p.checkpoint(1, 1, 5.0, 5).is_err());
        p.settle(1, 1, 27.5, 20, true, 0, 2, "broom", 20).unwrap();
        assert_eq!(p.coins, 27.5);
        assert_eq!(p.career[0][2], 1);
        assert_eq!(p.mastery[0][2], 10);
        assert_eq!(p.field_mask("broom"), 4);
        let saved = p.clone();
        assert!(p.settle(1, 1, 27.5, 20, true, 0, 2, "broom", 20).is_err());
        assert_eq!(p, saved);
        p.checkpoint(2, 2, 4.5, 3).unwrap();
        p.settle(2, 2, 4.5, 3, false, -1, -1, "", 0).unwrap();
        assert_eq!(p.coins, 32.0);
        assert_eq!(p.career[0][2], 1);
        assert_eq!(p.matches, 2);
    }
}
