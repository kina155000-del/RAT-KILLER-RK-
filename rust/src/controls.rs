//! Engine-neutral identity and validation for the user's input bindings.
use std::collections::HashSet;
#[derive(Debug, Clone, PartialEq, Eq, Hash)]
pub enum Kind {
    Key,
    Mouse,
    Pad,
    Axis,
}
impl Kind {
    pub fn parse(s: &str) -> Option<Self> {
        match s {
            "key" => Some(Self::Key),
            "mouse" => Some(Self::Mouse),
            "pad" => Some(Self::Pad),
            "axis" => Some(Self::Axis),
            _ => None,
        }
    }
    pub fn name(&self) -> &'static str {
        match self {
            Self::Key => "key",
            Self::Mouse => "mouse",
            Self::Pad => "pad",
            Self::Axis => "axis",
        }
    }
}
#[derive(Debug, Clone, PartialEq, Eq, Hash)]
pub struct Spec {
    pub kind: Kind,
    pub code: i64,
    pub direction: i64,
}
impl Spec {
    pub fn valid(
        &self,
        family: &str,
        button_max: i64,
        axis_max: i64,
        key_valid: impl FnOnce(i64) -> bool,
    ) -> bool {
        match self.kind {
            Kind::Key => {
                family == "keyboard"
                    && self.code > 0
                    && self.code <= 0x7fff_ffff
                    && key_valid(self.code)
            }
            Kind::Mouse => family == "keyboard" && [1, 2, 3, 8, 9].contains(&self.code),
            Kind::Pad => family == "gamepad" && (0..button_max).contains(&self.code),
            Kind::Axis => {
                family == "gamepad"
                    && (0..axis_max).contains(&self.code)
                    && [-1, 1].contains(&self.direction)
            }
        }
    }
    pub fn normalized(&self) -> Self {
        Self {
            kind: self.kind.clone(),
            code: self.code,
            direction: if self.kind == Kind::Axis {
                self.direction
            } else {
                0
            },
        }
    }
    pub fn identity(&self) -> String {
        format!("{}:{}:{}", self.kind.name(), self.code, self.direction)
    }
}
pub fn clean(
    specs: impl IntoIterator<Item = Option<Spec>>,
    family: &str,
    button_max: i64,
    axis_max: i64,
    mut key_valid: impl FnMut(i64) -> bool,
) -> Vec<Spec> {
    let mut seen = HashSet::new();
    let mut result = Vec::new();
    for s in specs.into_iter().take(4).flatten() {
        if s.valid(family, button_max, axis_max, &mut key_valid) {
            let n = s.normalized();
            if seen.insert(n.clone()) {
                result.push(n);
            }
        }
    }
    result
}
#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn filters_duplicates_and_invalid_devices() {
        let key = Spec {
            kind: Kind::Key,
            code: 65,
            direction: 77,
        };
        let mouse = Spec {
            kind: Kind::Mouse,
            code: 1,
            direction: 0,
        };
        let pad = Spec {
            kind: Kind::Pad,
            code: 0,
            direction: 0,
        };
        let items = vec![
            Some(key.clone()),
            Some(key.clone()),
            Some(pad),
            Some(mouse.clone()),
            Some(Spec {
                kind: Kind::Key,
                code: 66,
                direction: 0,
            }),
        ];
        assert_eq!(
            clean(items, "keyboard", 23, 10, |_| true),
            vec![key.normalized(), mouse]
        );
    }
}
