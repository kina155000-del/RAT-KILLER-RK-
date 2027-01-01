//! Rust-owned virtual contract state, independent of scene/UI/physical models.
use crate::domain::{career_goal, reward_for, target};
use std::collections::VecDeque;

#[derive(Debug, Default)]
pub struct MissionState {
    pub active_rats: i64,
    pub kills: i64,
    pub remaining_time: f64,
    pub gold_time: f64,
    pub respawn_queue: i64,
    pub spawn_cooldown: f64,
    floors: VecDeque<bool>,
}
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Completion {
    None,
    Contract,
    Extermination,
    TimeSuccess,
    TimeFailure,
}
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct Elimination {
    pub reward: f64,
    pub completion: Completion,
}
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Step {
    pub completion: Completion,
    pub respawn: Option<bool>,
}
impl MissionState {
    pub fn reset(&mut self, duration: f64) {
        *self = Self {
            remaining_time: duration,
            ..Self::default()
        };
    }
    pub fn spawn(&mut self) {
        self.active_rats += 1;
    }
    pub fn clear_queue(&mut self) {
        self.respawn_queue = 0;
        self.floors.clear();
    }
    pub fn clear_floors(&mut self) {
        self.floors.clear();
    }
    pub fn floors(&self) -> Vec<bool> {
        self.floors.iter().copied().collect()
    }
    pub fn replace_floors(&mut self, floors: Vec<bool>) {
        self.floors = floors.into();
    }
    pub fn eliminate(
        &mut self,
        species: &str,
        bounty: f64,
        difficulty: i64,
        mode: i64,
        lower: bool,
    ) -> Elimination {
        self.active_rats = (self.active_rats - 1).max(0);
        self.kills += 1;
        let reward = reward_for(species, self.gold_time > 0.0) + bounty;
        if species == "gold" {
            self.gold_time = 30.0;
        }
        let completion = match mode {
            0 => {
                self.respawn_queue += 1;
                self.floors.push_back(lower);
                Completion::None
            }
            1 if self.kills >= target(difficulty, mode) => Completion::Contract,
            2 if self.active_rats == 0 => Completion::Extermination,
            _ => Completion::None,
        };
        Elimination { reward, completion }
    }
    pub fn advance(&mut self, delta: f64, timed_play: bool, difficulty: i64) -> Step {
        self.gold_time = (self.gold_time - delta).max(0.0);
        if !timed_play {
            return Step {
                completion: Completion::None,
                respawn: None,
            };
        }
        self.remaining_time = (self.remaining_time - delta).max(0.0);
        if self.remaining_time <= 0.0 {
            return Step {
                completion: if self.kills >= career_goal(difficulty) {
                    Completion::TimeSuccess
                } else {
                    Completion::TimeFailure
                },
                respawn: None,
            };
        }
        self.spawn_cooldown -= delta;
        if self.respawn_queue > 0 && self.spawn_cooldown <= 0.0 {
            self.respawn_queue -= 1;
            self.spawn_cooldown = 0.15;
            return Step {
                completion: Completion::None,
                respawn: Some(self.floors.pop_front().unwrap_or(false)),
            };
        }
        Step {
            completion: Completion::None,
            respawn: None,
        }
    }
}
impl Completion {
    pub fn code(self) -> i64 {
        match self {
            Self::None => 0,
            Self::Contract => 1,
            Self::Extermination => 2,
            Self::TimeSuccess => 3,
            Self::TimeFailure => 4,
        }
    }
}
#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn timed_queue_and_gold() {
        let mut s = MissionState::default();
        s.reset(180.0);
        s.active_rats = 20;
        let first = s.eliminate("gold", 0.0, 0, 0, true);
        assert_eq!(first.reward, 500.0);
        assert_eq!(s.eliminate("mouse", 0.0, 0, 0, false).reward, 1.0);
        assert_eq!(s.respawn_queue, 2);
        assert_eq!(s.active_rats, 18);
        assert_eq!(s.advance(0.016, true, 0).respawn, Some(true));
        s.spawn();
        assert_eq!(s.advance(0.16, true, 0).respawn, Some(false));
        s.spawn();
        assert_eq!(s.active_rats, 20);
        assert_eq!(s.respawn_queue, 0);
        s.clear_queue();
        s.remaining_time = 0.01;
        assert_eq!(s.advance(0.02, true, 0).completion, Completion::TimeFailure);
        s.kills = 10;
        assert_eq!(s.advance(0.0, true, 0).completion, Completion::TimeSuccess);
    }
    #[test]
    fn contracts_are_not_time_respawns() {
        let mut s = MissionState::default();
        s.reset(180.0);
        s.active_rats = 20;
        s.kills = 14;
        assert_eq!(
            s.eliminate("common", 0.5, 0, 1, false),
            Elimination {
                reward: 1.5,
                completion: Completion::Contract
            }
        );
        assert_eq!(s.respawn_queue, 0);
        s.active_rats = 1;
        assert_eq!(
            s.eliminate("fast", 0.0, 0, 2, false).completion,
            Completion::Extermination
        );
    }
}
