//! Deterministic scoring functions for the virtual rodent AI. They do not
//! alter collision masks, speeds, cooldowns, or the existing world geometry.
pub fn escape_score(distance: f64, travel: f64, bonus: f64, history: f64, repeated: bool) -> f64 {
    distance * 0.72 - travel * 0.78 + bonus - history - if repeated { 2.7 } else { 0.0 }
}
#[allow(clippy::too_many_arguments)]
pub fn explore_score(
    distance: f64,
    heading: f64,
    visits: i64,
    new_room: bool,
    passage: bool,
    memory: f64,
    jitter: f64,
    cross: bool,
    portal_distance: f64,
) -> f64 {
    let mut score = 0.95 / (1.0 + visits as f64)
        + if new_room { 0.85 } else { 0.0 }
        + if passage { 0.42 } else { 0.0 };
    score += heading * 0.28 - (distance - 3.1).abs() * 0.25 - memory + jitter;
    if cross {
        score += 2.45 - (portal_distance - 2.5).max(0.0) * 0.30;
    }
    score
}
pub fn calm_pace(
    previous: f64,
    delta: f64,
    normal: f64,
    species: &str,
    damage: i64,
    active: bool,
    last_waypoint: bool,
    distance: f64,
    paused: bool,
) -> f64 {
    let factor = if species == "fast" || species == "gold" {
        0.60
    } else if damage == 0 {
        0.56
    } else {
        0.48
    };
    let mut desired = normal * factor;
    if active && last_waypoint {
        desired *= (distance * 1.45).clamp(0.34, 1.0);
    }
    if paused {
        desired = 0.0;
    }
    let step = (delta * 5.0).max(0.0);
    previous + (desired - previous).clamp(-step, step)
}
pub fn pace_multiplier(frantic: bool, panic: f64, gold: bool) -> f64 {
    if frantic {
        1.0 + panic * if gold { 0.17 } else { 0.23 }
    } else {
        1.0
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn calm_and_threat_scores() {
        assert!(escape_score(8.0, 2.0, 3.3, 0.0, false) > escape_score(4.0, 2.0, 3.3, 0.0, false));
        assert!(
            explore_score(3.1, 1.0, 0, true, true, 0.0, 0.0, false, 0.0)
                > explore_score(3.1, 1.0, 4, false, false, 0.0, 0.0, false, 0.0)
        );
        assert!(
            (calm_pace(1.0, 0.1, 3.0, "common", 0, true, true, 0.5, false) - 1.218).abs() < 0.01
        );
        assert_eq!(
            calm_pace(1.0, 0.1, 3.0, "common", 0, false, false, 0.0, true),
            0.5
        );
        assert_eq!(pace_multiplier(false, 1.0, false), 1.0);
        assert!((pace_multiplier(true, 1.0, true) - 1.17).abs() < 1e-10);
    }
}
