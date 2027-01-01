//! Player locomotion and camera posture; collision sweeps remain engine-owned.
pub const STANDING_HEIGHT: f64 = 1.68;
pub const CROUCH_HEIGHT: f64 = 1.05;
pub const STANDING_EYE: f64 = 1.56;
pub const CROUCH_EYE: f64 = 0.94;
pub const POSTURE_SPEED: f64 = 2.9;
pub const JUMP_SPEED: f64 = 4.5;
pub const GRAVITY: f64 = 12.0;
pub const JUMP_BUFFER: f64 = 0.12;
#[derive(Debug)]
pub struct Locomotion {
    pub crouch_requested: bool,
    pub crouch_height: f64,
    pub pending_jump: f64,
    pub jump_count: i64,
}
impl Default for Locomotion {
    fn default() -> Self {
        Self {
            crouch_requested: false,
            crouch_height: STANDING_HEIGHT,
            pending_jump: 0.0,
            jump_count: 0,
        }
    }
}
impl Locomotion {
    pub fn is_crouching(&self) -> bool {
        self.crouch_height < STANDING_HEIGHT - 0.005
    }
    pub fn toggle(&mut self, enabled: bool) {
        if enabled {
            self.crouch_requested = !self.crouch_requested;
        }
    }
    pub fn queue_jump(&mut self, enabled: bool) {
        if enabled && !self.crouch_requested && !self.is_crouching() {
            self.pending_jump = JUMP_BUFFER;
        }
    }
    pub fn posture(&mut self, delta: f64, clearance: bool) -> f64 {
        let target = if self.crouch_requested || (self.is_crouching() && !clearance) {
            CROUCH_HEIGHT
        } else {
            STANDING_HEIGHT
        };
        let step = (POSTURE_SPEED * delta).max(0.0);
        let next = self.crouch_height + (target - self.crouch_height).clamp(-step, step);
        // Godot approximate equality for nonzero height, preserve unchanged state.
        if (next - self.crouch_height).abs()
            >= f64::max(0.00001 * self.crouch_height.abs(), 0.00001)
        {
            self.crouch_height = next;
        }
        self.crouch_height
    }
    pub fn eye(&self) -> f64 {
        CROUCH_EYE
            + (STANDING_EYE - CROUCH_EYE) * (self.crouch_height - CROUCH_HEIGHT)
                / (STANDING_HEIGHT - CROUCH_HEIGHT)
    }
    pub fn pace(&self, sprint: bool, mobility: f64, cargo: f64, crouch_training: f64) -> f64 {
        let crouched = self.crouch_requested || self.is_crouching();
        let mut pace = if crouched {
            2.15
        } else if sprint {
            5.0
        } else {
            3.5
        };
        pace *= mobility * cargo;
        if crouched {
            pace *= crouch_training;
        }
        pace
    }
    pub fn vertical(&mut self, grounded: bool, velocity: f64, delta: f64) -> f64 {
        let mut result = if grounded {
            -0.1
        } else {
            (velocity - GRAVITY * delta).max(-24.0)
        };
        if grounded && self.pending_jump > 0.0 && !self.is_crouching() && !self.crouch_requested {
            result = JUMP_SPEED;
            self.pending_jump = 0.0;
            self.jump_count += 1;
        }
        self.pending_jump = (self.pending_jump - delta).max(0.0);
        result
    }
}
pub fn health_after(hp: i64, virtual_damage: i64, mitigation: f64) -> i64 {
    if virtual_damage <= 0 {
        return hp;
    }
    (hp - ((virtual_damage as f64 * (1.0 - mitigation)).round() as i64).max(1)).max(0)
}
#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn crouch_jump_and_load() {
        let mut p = Locomotion::default();
        p.queue_jump(true);
        assert_eq!(p.vertical(true, 0.0, 0.016), JUMP_SPEED);
        assert_eq!(p.jump_count, 1);
        assert!(p.vertical(false, JUMP_SPEED, 0.016) < JUMP_SPEED);
        p.toggle(true);
        for _ in 0..60 {
            p.posture(1.0 / 60.0, true);
        }
        assert!(p.is_crouching());
        assert!((p.eye() - CROUCH_EYE).abs() < 1e-9);
        p.queue_jump(true);
        assert_eq!(p.pending_jump, 0.0);
        p.toggle(true);
        p.posture(1.0, false);
        assert!(p.is_crouching());
        p.posture(1.0, true);
        assert!(!p.is_crouching());
        assert!((p.pace(true, 1.15, 0.8, 1.0) - 4.6).abs() < 1e-9);
        assert_eq!(health_after(100, 10, 0.32), 93);
    }
}
