//! Stable Rat Killer v51.1 balance data. Pure, engine-independent Rust.
pub const POPULATIONS: [i64; 5] = [20, 40, 70, 120, 200];
pub const DIFFICULTY_NAMES: [&str; 5] = ["Fácil", "Medio", "Difícil", "Extremo", "Infestación"];
pub const MUTANTS: [f64; 5] = [0.0, 0.05, 0.15, 0.30, 0.50];
pub const CAREER_REQUIRED: [i64; 5] = [2, 3, 3, 4, 0];
pub const CONTRACT_PAY: [i64; 5] = [15, 35, 80, 180, 400];
pub const RANK_NAMES: [&str; 6] = [
    "Novato",
    "Ayudante",
    "Exterminador",
    "Cazador experto",
    "Jefe de plagas",
    "Leyenda RK",
];
pub const RANK_KILLS: [i64; 6] = [0, 50, 150, 400, 1000, 2500];
pub const RANK_REWARDS: [i64; 6] = [0, 40, 100, 250, 600, 1500];
pub const HELPER_ROLES: [&str; 3] = ["collector", "assistant", "combat_assistant"];
pub const SLOT_PRICE: [i64; 3] = [100, 160, 240];
pub const MAX_WEAPON_LEVEL: i64 = 10;
pub const MAX_COUNTER: i64 = 9_007_199_254_740_991;
pub const MAX_FIELD_MASK: i64 = (1 << 15) - 1;
pub const WEAPON_ORDER: [&str; 13] = [
    "broom",
    "bat",
    "shock_baton",
    "pistol",
    "hammer",
    "shotgun",
    "net_launcher",
    "precision",
    "burst_repeater",
    "carbine",
    "cryo_projector",
    "pulse_launcher",
    "nova_launcher",
];
pub const SUIT_ORDER: [&str; 3] = ["basic", "reinforced", "elite"];
pub const TRAP_ORDER: [&str; 7] = [
    "snap",
    "glue",
    "cage",
    "shock",
    "arcade_bomb",
    "toxic_bait",
    "toxic_cloud",
];
#[derive(Debug, Clone, Copy)]
pub struct Item {
    pub id: &'static str,
    pub price: i64,
    pub rank: i64,
    pub license: i64,
}
pub const WEAPONS: &[Item] = &[
    Item {
        id: "broom",
        price: 0,
        rank: 0,
        license: 0,
    },
    Item {
        id: "bat",
        price: 60,
        rank: 0,
        license: 0,
    },
    Item {
        id: "pistol",
        price: 200,
        rank: 1,
        license: 0,
    },
    Item {
        id: "hammer",
        price: 400,
        rank: 1,
        license: 0,
    },
    Item {
        id: "shotgun",
        price: 700,
        rank: 2,
        license: 1,
    },
    Item {
        id: "carbine",
        price: 3000,
        rank: 3,
        license: 2,
    },
    Item {
        id: "precision",
        price: 1500,
        rank: 3,
        license: 2,
    },
    Item {
        id: "shock_baton",
        price: 130,
        rank: 0,
        license: 0,
    },
    Item {
        id: "net_launcher",
        price: 1100,
        rank: 2,
        license: 1,
    },
    Item {
        id: "burst_repeater",
        price: 2200,
        rank: 3,
        license: 2,
    },
    Item {
        id: "cryo_projector",
        price: 4500,
        rank: 3,
        license: 3,
    },
    Item {
        id: "nova_launcher",
        price: 9500,
        rank: 5,
        license: 4,
    },
    Item {
        id: "pulse_launcher",
        price: 6000,
        rank: 4,
        license: 3,
    },
];
pub const SUITS: &[Item] = &[
    Item {
        id: "basic",
        price: 0,
        rank: 0,
        license: 0,
    },
    Item {
        id: "reinforced",
        price: 600,
        rank: 2,
        license: 0,
    },
    Item {
        id: "elite",
        price: 3500,
        rank: 3,
        license: 0,
    },
];
pub const TRAPS: &[Item] = &[
    Item {
        id: "snap",
        price: 0,
        rank: 0,
        license: 0,
    },
    Item {
        id: "glue",
        price: 90,
        rank: 0,
        license: 0,
    },
    Item {
        id: "cage",
        price: 260,
        rank: 0,
        license: 0,
    },
    Item {
        id: "shock",
        price: 520,
        rank: 0,
        license: 0,
    },
    Item {
        id: "arcade_bomb",
        price: 880,
        rank: 0,
        license: 0,
    },
    Item {
        id: "toxic_bait",
        price: 390,
        rank: 0,
        license: 0,
    },
    Item {
        id: "toxic_cloud",
        price: 740,
        rank: 0,
        license: 0,
    },
];
#[derive(Debug, Clone, Copy)]
pub struct Equipment {
    pub id: &'static str,
    pub values: &'static [f64],
    pub costs: &'static [i64],
    pub licenses: &'static [i64],
    pub stars: &'static [i64],
}
pub const EQUIPMENT: &[Equipment] = &[
    Equipment {
        id: "bounty",
        values: &[0.0, 0.5, 1.0, 1.5, 2.0, 3.0],
        costs: &[100, 250, 500, 900, 1600],
        licenses: &[],
        stars: &[],
    },
    Equipment {
        id: "contract",
        values: &[0.0, 10.0, 25.0, 50.0, 90.0, 150.0],
        costs: &[80, 200, 450, 900, 1700],
        licenses: &[],
        stars: &[],
    },
    Equipment {
        id: "trap_slots",
        values: &[3.0, 4.0, 5.0, 6.0, 7.0, 8.0, 9.0, 10.0],
        costs: &[5, 10, 10, 10, 15, 20, 25],
        licenses: &[],
        stars: &[],
    },
    Equipment {
        id: "trap_power",
        values: &[0.0, 1.0, 2.0, 3.0],
        costs: &[120, 300, 700],
        licenses: &[],
        stars: &[],
    },
    Equipment {
        id: "bag",
        values: &[12.0, 16.0, 20.0, 26.0, 32.0, 40.0, 48.0],
        costs: &[40, 90, 190, 400, 850, 1700],
        licenses: &[],
        stars: &[],
    },
    Equipment {
        id: "carry",
        values: &[1.0, 2.0, 3.0, 4.0, 5.0],
        costs: &[75, 180, 450, 950],
        licenses: &[],
        stars: &[],
    },
    Equipment {
        id: "collector",
        values: &[0.0, 1.0, 2.0, 3.0],
        costs: &[850, 1850, 4100],
        licenses: &[],
        stars: &[],
    },
    Equipment {
        id: "assistant",
        values: &[0.0, 1.0, 2.0, 3.0],
        costs: &[350, 1100, 3200],
        licenses: &[],
        stars: &[],
    },
    Equipment {
        id: "truck",
        values: &[8.0, 12.0, 18.0, 26.0, 38.0, 55.0],
        costs: &[150, 420, 1050, 2500, 5400],
        licenses: &[0, 1, 2, 3, 4],
        stars: &[],
    },
    Equipment {
        id: "combat_assistant",
        values: &[0.0, 1.0, 2.0, 3.0],
        costs: &[450, 1600, 5400],
        licenses: &[1, 2, 3],
        stars: &[],
    },
    Equipment {
        id: "handling",
        values: &[0.07, 0.055, 0.04, 0.025, 0.01],
        costs: &[100, 250, 550, 1200],
        licenses: &[],
        stars: &[],
    },
    Equipment {
        id: "reach",
        values: &[2.5, 2.75, 3.0, 3.25, 3.5],
        costs: &[85, 210, 480, 1000],
        licenses: &[],
        stars: &[],
    },
    Equipment {
        id: "throw",
        values: &[6.8, 7.6, 8.5, 9.4, 10.2],
        costs: &[60, 140, 320, 750],
        licenses: &[],
        stars: &[],
    },
    Equipment {
        id: "mobility",
        values: &[1.0, 1.035, 1.07, 1.11, 1.15],
        costs: &[80, 180, 400, 900],
        licenses: &[],
        stars: &[],
    },
    Equipment {
        id: "armor_padding",
        values: &[0.0, 8.0, 16.0, 26.0, 40.0],
        costs: &[180, 420, 950, 2200],
        licenses: &[0, 1, 2, 3],
        stars: &[1, 5, 12, 24],
    },
    Equipment {
        id: "bite_resistance",
        values: &[0.0, 0.08, 0.15, 0.23, 0.32],
        costs: &[280, 650, 1500, 3500],
        licenses: &[0, 1, 3, 4],
        stars: &[3, 9, 18, 33],
    },
    Equipment {
        id: "reload_training",
        values: &[1.0, 0.94, 0.87, 0.8, 0.72],
        costs: &[220, 520, 1250, 2900],
        licenses: &[0, 1, 2, 3],
        stars: &[1, 5, 12, 24],
    },
    Equipment {
        id: "melee_training",
        values: &[1.0, 0.95, 0.9, 0.84, 0.78],
        costs: &[200, 480, 1100, 2700],
        licenses: &[0, 1, 2, 4],
        stars: &[2, 6, 14, 30],
    },
    Equipment {
        id: "crouch_training",
        values: &[1.0, 1.08, 1.16, 1.25, 1.32],
        costs: &[150, 360, 850, 1900],
        licenses: &[0, 1, 2, 3],
        stars: &[1, 5, 12, 24],
    },
    Equipment {
        id: "lure_training",
        values: &[1.0, 1.08, 1.16, 1.24, 1.35],
        costs: &[200, 480, 1100, 2500],
        licenses: &[0, 1, 2, 4],
        stars: &[2, 6, 14, 30],
    },
];
pub fn item(items: &'static [Item], id: &str) -> Option<&'static Item> {
    items.iter().find(|item| item.id == id)
}
pub fn equipment(id: &str) -> Option<&'static Equipment> {
    EQUIPMENT.iter().find(|item| item.id == id)
}
pub fn species_reward(id: &str) -> Option<f64> {
    match id {
        "mouse" => Some(0.5),
        "common" => Some(1.0),
        "fast" => Some(2.0),
        "mutant" => Some(5.0),
        "radio" => Some(10.0),
        "tank" => Some(20.0),
        "gold" => Some(500.0),
        _ => None,
    }
}
