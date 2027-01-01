//! Strict JSON codec for the isolated Rust profile. Numbers are converted to
//! Godot variants only at the engine boundary; serialization is deterministic.
use crate::array_from_variant;
use godot::prelude::*;
use serde_json::{Map, Number, Value};

pub fn parse(bytes: &[u8]) -> Option<VarDictionary> {
    let value: Value = serde_json::from_slice(bytes).ok()?;
    if !value.is_object() {
        return None;
    }
    as_variant(value).try_to::<VarDictionary>().ok()
}
pub(crate) fn as_variant(value: Value) -> Variant {
    match value {
        Value::Null => Variant::nil(),
        Value::Bool(value) => value.to_variant(),
        Value::Number(value) => {
            if let Some(n) = value.as_i64() {
                n.to_variant()
            } else {
                value.as_f64().unwrap_or(f64::NAN).to_variant()
            }
        }
        Value::String(s) => s.to_variant(),
        Value::Array(items) => {
            let mut array = VarArray::new();
            for item in items {
                array.push(&as_variant(item));
            }
            array.to_variant()
        }
        Value::Object(entries) => {
            let mut dict = VarDictionary::new();
            for (key, value) in entries {
                dict.set(key.as_str(), &as_variant(value));
            }
            dict.to_variant()
        }
    }
}
fn as_json(value: &Variant) -> Option<Value> {
    Some(match value.get_type() {
        VariantType::NIL => Value::Null,
        VariantType::BOOL => Value::Bool(value.try_to::<bool>().ok()?),
        VariantType::INT => Value::Number(Number::from(value.try_to::<i64>().ok()?)),
        VariantType::FLOAT => Value::Number(Number::from_f64(value.try_to::<f64>().ok()?)?),
        VariantType::STRING => Value::String(value.try_to::<GString>().ok()?.to_string()),
        VariantType::ARRAY => Value::Array(
            array_from_variant(value)
                .iter_shared()
                .map(|item| as_json(&item))
                .collect::<Option<Vec<_>>>()?,
        ),
        VariantType::DICTIONARY => {
            let mut map = Map::new();
            for (key, value) in value.try_to::<VarDictionary>().ok()?.iter_shared() {
                map.insert(key.try_to::<GString>().ok()?.to_string(), as_json(&value)?);
            }
            Value::Object(map)
        }
        _ => return None,
    })
}
pub fn encode(data: &VarDictionary) -> Option<String> {
    serde_json::to_string(&as_json(&data.to_variant())?).ok()
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn json_roundtrips_valid_numbers_and_rejects_corrupt_json() {
        let input =
            br#"{"coins":10000.5,"count":9007199254740991,"sensitivity":0.90000000000000013}"#;
        let parsed: Value = serde_json::from_slice(input).unwrap();
        assert_eq!(parsed["count"].as_i64(), Some(9007199254740991));
        let encoded = serde_json::to_string(&parsed).unwrap();
        let restored: Value = serde_json::from_str(&encoded).unwrap();
        assert_eq!(parsed, restored);
        assert!(serde_json::from_slice::<Value>(b"{bad-json").is_err());
    }
}
