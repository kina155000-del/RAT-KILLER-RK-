//! Contract pickup lifecycle; transforms, camera and actual physics remain host-side.
pub const ARRIVE_SECONDS: f64 = 3.4;
pub const BOARD_SECONDS: f64 = 0.72;
pub const DEPART_SECONDS: f64 = 3.8;
#[derive(Debug, Clone, Copy, PartialEq, Eq, Default)]
pub enum State {
    #[default]
    Idle,
    Arrival,
    Parked,
    Driver,
    Departure,
    Departed,
}
impl State {
    pub fn name(self) -> &'static str {
        match self {
            Self::Idle => "idle",
            Self::Arrival => "arrival",
            Self::Parked => "parked",
            Self::Driver => "driver",
            Self::Departure => "departure",
            Self::Departed => "departed",
        }
    }
}
#[derive(Debug)]
pub struct Vehicle {
    pub state: State,
    pub loaded: i64,
    pub capacity: i64,
    pub progress: f64,
    pub boarding: f64,
    pub depart_queued: bool,
    pub arrived_emitted: bool,
    pub departed_emitted: bool,
}
impl Default for Vehicle {
    fn default() -> Self {
        Self {
            state: State::Idle,
            loaded: 0,
            capacity: 8,
            progress: 0.0,
            boarding: 0.0,
            depart_queued: false,
            arrived_emitted: false,
            departed_emitted: false,
        }
    }
}
impl Vehicle {
    pub fn begin_arrival(&mut self) -> bool {
        if self.state != State::Idle {
            return false;
        }
        self.state = State::Arrival;
        self.progress = 0.0;
        true
    }
    pub fn begin_board(&mut self) -> bool {
        if self.state != State::Parked {
            return false;
        }
        self.state = State::Driver;
        self.boarding = 0.0;
        true
    }
    fn start_departure(&mut self) {
        self.state = State::Departure;
        self.progress = 0.0;
    }
    /// 0 reject, 1 queued, 2 begin now.
    pub fn request_departure(&mut self) -> i64 {
        if self.state != State::Driver || self.depart_queued || self.departed_emitted {
            return 0;
        }
        self.depart_queued = true;
        if self.boarding >= BOARD_SECONDS {
            self.start_departure();
            2
        } else {
            1
        }
    }
    /// 1 arrival, 2 boarding, 3 boarding+queued departure, 4 departed.
    pub fn tick(&mut self, delta: f64) -> i64 {
        match self.state {
            State::Arrival => {
                self.progress = (self.progress + delta / ARRIVE_SECONDS).min(1.0);
                if self.progress >= 1.0 {
                    self.state = State::Parked;
                    if !self.arrived_emitted {
                        self.arrived_emitted = true;
                        return 1;
                    }
                }
            }
            State::Driver => {
                self.boarding = (self.boarding + delta).min(BOARD_SECONDS);
                if self.boarding >= BOARD_SECONDS {
                    if self.depart_queued {
                        self.start_departure();
                        return 3;
                    }
                    return 2;
                }
            }
            State::Departure => {
                self.progress = (self.progress + delta / DEPART_SECONDS).min(1.0);
                if self.progress >= 1.0 {
                    self.state = State::Departed;
                    if !self.departed_emitted {
                        self.departed_emitted = true;
                        return 4;
                    }
                }
            }
            _ => {}
        }
        0
    }
    pub fn free_bags(&self) -> i64 {
        (self.capacity - self.loaded).max(0)
    }
    pub fn add_cargo(&mut self, count: i64) -> bool {
        if count <= 0 || self.state != State::Parked || count > self.free_bags() {
            return false;
        }
        self.loaded += count;
        true
    }
}
pub fn accepts_bag_point(x: f64, y: f64, z: f64) -> bool {
    x.abs() < 0.69 && z > 0.63 && z < 2.30 && (1.23..=1.60).contains(&y)
}
#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn lifecycle_cargo_and_exact_signals() {
        let mut v = Vehicle::default();
        assert!(v.begin_arrival());
        assert!(!v.begin_arrival());
        assert_eq!(v.tick(4.0), 1);
        assert_eq!(v.tick(1.0), 0);
        assert!(v.add_cargo(8));
        assert!(!v.add_cargo(1));
        assert!(v.begin_board());
        assert!(!v.add_cargo(1));
        assert_eq!(v.request_departure(), 1);
        assert_eq!(v.tick(0.8), 3);
        assert_eq!(v.state, State::Departure);
        assert_eq!(v.tick(4.0), 4);
        assert_eq!(v.tick(1.0), 0);
        assert_eq!(v.request_departure(), 0);
        assert!(v.arrived_emitted && v.departed_emitted);
        assert_eq!(v.loaded, 8);
    }
    #[test]
    fn cargo_bed_and_manual_departure() {
        let mut v = Vehicle::default();
        v.begin_arrival();
        v.tick(4.0);
        v.begin_board();
        assert_eq!(v.tick(0.8), 2);
        assert_eq!(v.request_departure(), 2);
        assert_eq!(v.state, State::Departure);
        assert!(accepts_bag_point(0.0, 1.38, 1.5));
        assert!(!accepts_bag_point(0.8, 1.38, 1.5));
    }
}
