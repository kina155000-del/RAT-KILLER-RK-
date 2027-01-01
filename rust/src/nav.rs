//! Engine-independent path search for actual virtual navigation maps.
//! Physical collision and route reservations are still owned by the host.
use std::cmp::Ordering;
use std::collections::BinaryHeap;

#[derive(Clone, Copy, Debug)]
struct Visit {
    id: usize,
    f: f64,
    g: f64,
}
impl PartialEq for Visit {
    fn eq(&self, o: &Self) -> bool {
        self.id == o.id && self.f == o.f && self.g == o.g
    }
}
impl Eq for Visit {}
impl PartialOrd for Visit {
    fn partial_cmp(&self, o: &Self) -> Option<Ordering> {
        Some(self.cmp(o))
    }
}
impl Ord for Visit {
    fn cmp(&self, o: &Self) -> Ordering {
        // BinaryHeap is max-first. Prefer smaller f, then deeper path,
        // then a stable ID on exact ties. No corner cutting.
        o.f.total_cmp(&self.f)
            .then_with(|| self.g.total_cmp(&o.g))
            .then_with(|| o.id.cmp(&self.id))
    }
}

fn search<F, H>(
    count: usize,
    start: usize,
    end: usize,
    mut neighbors: F,
    mut heuristic: H,
) -> Vec<usize>
where
    F: FnMut(usize, &mut Vec<(usize, f64)>),
    H: FnMut(usize) -> f64,
{
    if start >= count || end >= count {
        return Vec::new();
    }
    let mut g = vec![f64::INFINITY; count];
    let mut from = vec![usize::MAX; count];
    let mut heap = BinaryHeap::new();
    let mut next = Vec::with_capacity(12);
    g[start] = 0.0;
    heap.push(Visit {
        id: start,
        f: heuristic(start),
        g: 0.0,
    });
    while let Some(v) = heap.pop() {
        if v.g > g[v.id] {
            continue;
        }
        if v.id == end {
            let mut path = vec![end];
            let mut cursor = end;
            while cursor != start {
                cursor = from[cursor];
                if cursor == usize::MAX {
                    return Vec::new();
                }
                path.push(cursor);
            }
            path.reverse();
            return path;
        }
        next.clear();
        neighbors(v.id, &mut next);
        for &(id, cost) in &next {
            let n = v.g + cost;
            if n + 1e-12 < g[id] {
                from[id] = v.id;
                g[id] = n;
                heap.push(Visit {
                    id,
                    f: n + heuristic(id),
                    g: n,
                });
            }
        }
    }
    Vec::new()
}

#[derive(Default)]
pub struct Grid {
    origin: (i32, i32),
    width: usize,
    height: usize,
    solid: Vec<bool>,
}
impl Grid {
    pub fn configure(&mut self, x: i32, y: i32, w: i32, h: i32) {
        self.origin = (x, y);
        self.width = w.max(0) as usize;
        self.height = h.max(0) as usize;
        self.solid = vec![false; self.width.saturating_mul(self.height)];
    }
    fn index(&self, at: (i32, i32)) -> Option<usize> {
        let x = at.0 - self.origin.0;
        let y = at.1 - self.origin.1;
        if x < 0 || y < 0 || x >= self.width as i32 || y >= self.height as i32 {
            None
        } else {
            Some(y as usize * self.width + x as usize)
        }
    }
    fn coord(&self, id: usize) -> (i32, i32) {
        (
            (id % self.width) as i32 + self.origin.0,
            (id / self.width) as i32 + self.origin.1,
        )
    }
    pub fn set(&mut self, at: (i32, i32), solid: bool) {
        if let Some(i) = self.index(at) {
            self.solid[i] = solid;
        }
    }
    pub fn solid(&self, at: (i32, i32)) -> bool {
        self.index(at).is_none_or(|i| self.solid[i])
    }
    pub fn mark(&mut self, lo: (i32, i32), hi: (i32, i32)) {
        let x0 = lo.0.max(self.origin.0);
        let y0 = lo.1.max(self.origin.1);
        let x1 = hi.0.min(self.origin.0 + self.width as i32 - 1);
        let y1 = hi.1.min(self.origin.1 + self.height as i32 - 1);
        for y in y0..=y1 {
            for x in x0..=x1 {
                self.set((x, y), true);
            }
        }
    }
    pub fn path(&self, start: (i32, i32), end: (i32, i32)) -> Vec<(i32, i32)> {
        let (Some(a), Some(b)) = (self.index(start), self.index(end)) else {
            return Vec::new();
        };
        if a == b {
            return vec![start];
        }
        if self.solid(end) {
            return Vec::new();
        }
        let path = search(
            self.solid.len(),
            a,
            b,
            |id, next| {
                let (x, y) = self.coord(id);
                for (dx, dy) in [
                    (1, 0),
                    (0, 1),
                    (-1, 0),
                    (0, -1),
                    (1, 1),
                    (-1, 1),
                    (-1, -1),
                    (1, -1),
                ] {
                    let at = (x + dx, y + dy);
                    if self.solid(at) {
                        continue;
                    }
                    let diagonal = dx != 0 && dy != 0;
                    if diagonal && (self.solid((x + dx, y)) || self.solid((x, y + dy))) {
                        continue;
                    }
                    next.push((
                        self.index(at).unwrap(),
                        if diagonal {
                            std::f64::consts::SQRT_2
                        } else {
                            1.0
                        },
                    ));
                }
            },
            |id| {
                let (x, y) = self.coord(id);
                let dx = (x - end.0).abs() as f64;
                let dy = (y - end.1).abs() as f64;
                let diag = dx.min(dy);
                dx.max(dy) - diag + diag * std::f64::consts::SQRT_2
            },
        );
        path.into_iter().map(|id| self.coord(id)).collect()
    }
}
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Point {
    pub x: f32,
    pub y: f32,
    pub z: f32,
}
impl Point {
    fn distance(self, to: Self) -> f64 {
        let dx = (self.x - to.x) as f64;
        let dy = (self.y - to.y) as f64;
        let dz = (self.z - to.z) as f64;
        (dx * dx + dy * dy + dz * dz).sqrt()
    }
}
#[derive(Default)]
struct Vertex {
    p: Point,
    disabled: bool,
    neighbors: Vec<(usize, f64)>,
}
#[derive(Default)]
pub struct Graph {
    points: Vec<Option<Vertex>>,
    next_available: usize,
}
impl Graph {
    pub fn available(&self) -> i64 {
        self.next_available as i64
    }
    pub fn add(&mut self, id: i64, p: Point) {
        if id < 0 || id > 100_000 {
            return;
        }
        let id = id as usize;
        if id >= self.points.len() {
            self.points.resize_with(id + 1, || None);
        }
        if let Some(v) = self.points[id].as_mut() {
            v.p = p;
        } else {
            self.points[id] = Some(Vertex {
                p,
                ..Default::default()
            });
        }
        while self
            .points
            .get(self.next_available)
            .is_some_and(Option::is_some)
        {
            self.next_available += 1;
        }
    }
    fn get(&self, id: i64) -> Option<&Vertex> {
        self.points.get(id as usize).and_then(Option::as_ref)
    }
    pub fn ids(&self) -> Vec<i64> {
        self.points
            .iter()
            .enumerate()
            .filter_map(|(i, p)| p.as_ref().map(|_| i as i64))
            .collect()
    }
    pub fn connections(&self, id: i64) -> Vec<i64> {
        self.get(id).map_or(Vec::new(), |p| {
            p.neighbors.iter().map(|(i, _)| *i as i64).collect()
        })
    }
    pub fn position(&self, id: i64) -> Point {
        self.get(id).map_or(Point::default(), |v| v.p)
    }
    pub fn disabled(&self, id: i64) -> bool {
        self.get(id).is_none_or(|v| v.disabled)
    }
    pub fn set_disabled(&mut self, id: i64, disabled: bool) {
        if let Some(Some(v)) = self.points.get_mut(id as usize) {
            v.disabled = disabled;
        }
    }
    pub fn connect(&mut self, a: i64, b: i64) {
        if a == b || self.get(a).is_none() || self.get(b).is_none() {
            return;
        }
        let cost = self.position(a).distance(self.position(b));
        for (source, dest) in [(a, b), (b, a)] {
            let v = self.points[source as usize].as_mut().unwrap();
            if !v.neighbors.iter().any(|(id, _)| *id == dest as usize) {
                v.neighbors.push((dest as usize, cost));
            }
        }
    }
    pub fn path(&self, a: i64, b: i64) -> Vec<Point> {
        if self.disabled(a) || self.disabled(b) {
            return Vec::new();
        }
        let target = self.position(b);
        search(
            self.points.len(),
            a as usize,
            b as usize,
            |id, next| {
                if let Some(v) = self.points[id].as_ref() {
                    next.extend(
                        v.neighbors
                            .iter()
                            .copied()
                            .filter(|(id, _)| !self.disabled(*id as i64)),
                    );
                }
            },
            |id| self.position(id as i64).distance(target),
        )
        .into_iter()
        .map(|i| self.position(i as i64))
        .collect()
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn grid_keeps_corner_and_wall_rules() {
        let mut grid = Grid::default();
        grid.configure(-2, -2, 5, 5);
        grid.set((1, 0), true);
        grid.set((0, 1), true);
        let path = grid.path((0, 0), (1, 1));
        assert!(path.len() > 2);
        assert_eq!(path.first(), Some(&(0, 0)));
        assert_eq!(path.last(), Some(&(1, 1)));
        grid.mark((-2, -2), (2, 2));
        assert!(grid.path((0, 0), (1, 1)).is_empty());
    }
    #[test]
    fn graph_replans_disabled_nodes() {
        let mut graph = Graph::default();
        for (i, p) in [
            (
                0,
                Point {
                    x: 0.0,
                    y: 0.0,
                    z: 0.0,
                },
            ),
            (
                1,
                Point {
                    x: 1.0,
                    y: 0.0,
                    z: 0.0,
                },
            ),
            (
                2,
                Point {
                    x: 2.0,
                    y: 0.0,
                    z: 0.0,
                },
            ),
            (
                3,
                Point {
                    x: 1.0,
                    y: 0.0,
                    z: 1.0,
                },
            ),
        ] {
            graph.add(i, p);
        }
        graph.connect(0, 1);
        graph.connect(1, 2);
        graph.connect(0, 3);
        graph.connect(3, 2);
        assert_eq!(graph.path(0, 2)[1], graph.position(1));
        graph.set_disabled(1, true);
        assert_eq!(graph.path(0, 2)[1], graph.position(3));
        assert!(graph.path(0, 1).is_empty());
    }
}
