//! Pure virtual cargo manifests. Renderer/physics nodes are not shared with Rust.
use std::collections::{HashMap, HashSet};
#[derive(Debug, Clone)]
pub struct Bag {
    pub state: String,
    pub ids: Vec<i64>,
}
#[derive(Debug, Clone)]
pub struct Record {
    pub state: String,
    pub reward: f64,
}
#[derive(Debug, PartialEq)]
pub struct Deposit {
    pub bags: Vec<i64>,
    pub manifest: Vec<i64>,
    pub reward: f64,
}

pub fn plan_deposit(
    ids: &[i64],
    bags: &HashMap<i64, Bag>,
    records: &HashMap<i64, Record>,
    source: &str,
    free: i64,
) -> Option<Deposit> {
    if ids.is_empty() || ids.len() as i64 > free {
        return None;
    }
    let mut seen_bags = HashSet::new();
    let mut seen_records = HashSet::new();
    let mut manifest = Vec::new();
    let mut reward = 0.0;
    for id in ids {
        if !seen_bags.insert(*id) {
            return None;
        }
        let bag = bags.get(id)?;
        if bag.state != source {
            return None;
        }
        for rodent in &bag.ids {
            if !seen_records.insert(*rodent) {
                return None;
            }
            let record = records.get(rodent)?;
            if record.state != "bag" || !record.reward.is_finite() || record.reward < 0.0 {
                return None;
            }
            manifest.push(*rodent);
            reward += record.reward;
        }
    }
    if manifest.is_empty() || !reward.is_finite() {
        return None;
    }
    Some(Deposit {
        bags: ids.to_vec(),
        manifest,
        reward,
    })
}
/// 0 = full; -1 = allocate new; other = existing bag. Latest fitting bag wins.
pub fn working_bag(hand: &[(i64, i64)], volume: i64, capacity: i64, carry_limit: i64) -> i64 {
    if volume <= 0 || capacity <= 0 {
        return 0;
    }
    for &(id, units) in hand.iter().rev() {
        if units.saturating_add(volume) <= capacity {
            return id;
        }
    }
    if (hand.len() as i64) < carry_limit && volume <= capacity {
        -1
    } else {
        0
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn manifest_exactly_once() {
        let bags = HashMap::from([
            (
                1,
                Bag {
                    state: "carried".into(),
                    ids: vec![11, 12],
                },
            ),
            (
                2,
                Bag {
                    state: "carried".into(),
                    ids: vec![13],
                },
            ),
        ]);
        let records = HashMap::from([
            (
                11,
                Record {
                    state: "bag".into(),
                    reward: 1.0,
                },
            ),
            (
                12,
                Record {
                    state: "bag".into(),
                    reward: 0.5,
                },
            ),
            (
                13,
                Record {
                    state: "bag".into(),
                    reward: 5.0,
                },
            ),
        ]);
        assert_eq!(
            plan_deposit(&[1, 2], &bags, &records, "carried", 2),
            Some(Deposit {
                bags: vec![1, 2],
                manifest: vec![11, 12, 13],
                reward: 6.5
            })
        );
        assert_eq!(plan_deposit(&[1, 1], &bags, &records, "carried", 2), None);
        assert_eq!(plan_deposit(&[1, 2], &bags, &records, "carried", 1), None);
        assert_eq!(plan_deposit(&[1, 2], &bags, &records, "flying", 2), None);
        let mut corrupt = bags.clone();
        corrupt.get_mut(&2).unwrap().ids.push(11);
        assert_eq!(
            plan_deposit(&[1, 2], &corrupt, &records, "carried", 2),
            None
        );
    }
    #[test]
    fn independent_bag_capacity() {
        assert_eq!(working_bag(&[(1, 4), (2, 11)], 2, 12, 3), 1);
        assert_eq!(working_bag(&[(1, 12), (2, 12)], 2, 12, 3), -1);
        assert_eq!(working_bag(&[(1, 12), (2, 12)], 2, 12, 2), 0);
    }
}
