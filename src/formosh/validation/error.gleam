// Validation error type.
//
// Lives in its own module so the field is typed as `FieldPath` without
// creating a cycle with `formosh/schema/types` (which is imported by
// `formosh/form/path`).

import formosh/form/path.{type FieldPath}
import formosh/i18n
import formosh/validation/messages.{type ValidationFailure}

/// A validation error for a specific field.
///
/// `field` is the canonical path to the failing field, including array
/// indices for items inside arrays. Use `path.to_string(error.field)` when
/// a path-string is needed for keying or display.
pub type ValidationError {
  ValidationError(field: FieldPath, message: String, rule: String)
}

/// Build a `ValidationError` from a `ValidationFailure`.
///
/// Derives both `message` and `rule` from the failure variant, keeping the
/// rendered text and JSON Schema keyword in sync by construction. The text
/// is materialised here — later locale/override changes only reach text that
/// has not been built yet.
pub fn from_failure(
  catalogue: i18n.Messages,
  field_path: FieldPath,
  failure: ValidationFailure,
) -> ValidationError {
  ValidationError(
    field: field_path,
    message: messages.format(catalogue, failure),
    rule: messages.rule_of(failure),
  )
}

/// True for array-level constraint errors (`minItems`/`maxItems`/
/// `uniqueItems`), keyed at the array's own path. The rule strings mirror
/// `messages.rule_of` by construction.
pub fn is_array_level(error: ValidationError) -> Bool {
  error.rule == "minItems"
  || error.rule == "maxItems"
  || error.rule == "uniqueItems"
}
