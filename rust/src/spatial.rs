//! Conservative static broadphase. Exact physical tests remain in the host.
use std::collections::HashMap;
pub const CELL: f32 = 1.75;
pub const FAST_MARGIN: f32 = 0.60;
pub const MARGIN: f32 = 1.5;
#[derive(Copy, Clone, Debug)]
pub struct Rect {
    pub x: f32,
    pub y: f32,
    pub w: f32,
    pub h: f32,
}
pub type Buckets = HashMap<(i32, i32), Vec<i64>>;
#[derive(Default)]
pub struct Index {
    pub all: Vec<i64>,
    pub small: Buckets,
    pub wide: Buckets,
}
fn cell(p: f32) -> i32 {
    (p / CELL).floor() as i32
}
fn insert(buckets: &mut Buckets, r: Rect, margin: f32, id: i64) {
    // Match Rect2.grow(): Godot's vector components are single precision.
    let x = r.x - margin;
    let y = r.y - margin;
    let w = r.w + 2.0 * margin;
    let h = r.h + 2.0 * margin;
    for row in cell(y)..=cell(y + h) {
        for col in cell(x)..=cell(x + w) {
            buckets.entry((col, row)).or_default().push(id);
        }
    }
}
impl Index {
    pub fn rebuild(rects: &[Rect]) -> Self {
        let mut index = Self::default();
        for (i, r) in rects.iter().enumerate() {
            if ![r.x, r.y, r.w, r.h].iter().all(|v| v.is_finite()) {
                continue;
            }
            index.all.push(i as i64);
            insert(&mut index.small, *r, FAST_MARGIN, i as i64);
            insert(&mut index.wide, *r, MARGIN, i as i64);
        }
        index
    }
    pub fn locate(x: f32, y: f32) -> (i32, i32) {
        (cell(x), cell(y))
    }
    pub fn candidates(&self, x: f32, y: f32, radius: f64, optimized: bool) -> &[i64] {
        if !optimized || radius > 1.5 {
            return &self.all;
        }
        let map = if radius <= 0.60 {
            &self.small
        } else {
            &self.wide
        };
        map.get(&Self::locate(x, y)).map_or(&[], Vec::as_slice)
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn exact_intersections_preserved() {
        let rects = [
            Rect {
                x: -2.3,
                y: -0.5,
                w: 1.8,
                h: 0.7,
            },
            Rect {
                x: 0.8,
                y: 1.5,
                w: 0.33,
                h: 4.0,
            },
            Rect {
                x: 4.5,
                y: -3.5,
                w: 2.4,
                h: 2.1,
            },
        ];
        let ix = Index::rebuild(&rects);
        for i in -70..70 {
            for j in -70..70 {
                let (x, y) = (i as f32 * 0.1, j as f32 * 0.1);
                for radius in [0.1_f32, 0.3, 0.6, 1.0, 1.5, 1.8] {
                    for (k, r) in rects.iter().enumerate() {
                        if x >= r.x - radius
                            && x < r.x + r.w + radius
                            && y >= r.y - radius
                            && y < r.y + r.h + radius
                        {
                            assert!(
                                ix.candidates(x, y, radius as f64, true)
                                    .contains(&(k as i64))
                            );
                        }
                    }
                }
            }
        }
    }
}
