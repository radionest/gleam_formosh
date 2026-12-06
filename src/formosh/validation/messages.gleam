// Validation message catalog. Single source of truth for the rule key of
// every validation failure; the human-readable text lives in the `i18n`
// dictionaries and is looked up through the form's `Messages` catalogue.

import formosh/i18n
import formosh/i18n/key
import gleam/float
import gleam/int

pub type ValidationFailure {
  Required
  ImageRequired
  InvalidImageUpload
  MinLength(min: Int)
  MaxLength(max: Int)
  InvalidEmail
  InvalidUrl
  InvalidType(expected: String)
  InvalidBoolean
  Minimum(min: Float)
  Maximum(max: Float)
  ExclusiveMinimum(min: Float)
  ExclusiveMaximum(max: Float)
  MultipleOf(multiple: Float)
  InvalidEnum
  PatternMismatch
  MinItems(min: Int)
  MaxItems(max: Int)
  UniqueItems
}

/// Render the message text for a validation failure through the catalogue
/// (override first, then the locale dictionary). Number formatting stays
/// `int.to_string` / `float.to_string` (i.e. `5.0`).
pub fn format(catalogue: i18n.Messages, failure: ValidationFailure) -> String {
  case failure {
    Required -> i18n.t(catalogue, key.ValidationRequired)
    ImageRequired -> i18n.t(catalogue, key.ValidationImageRequired)
    InvalidImageUpload -> i18n.t(catalogue, key.ValidationInvalidImageUpload)
    MinLength(min) ->
      i18n.tf(catalogue, key.ValidationMinLength, [
        #("min", int.to_string(min)),
      ])
    MaxLength(max) ->
      i18n.tf(catalogue, key.ValidationMaxLength, [
        #("max", int.to_string(max)),
      ])
    InvalidEmail -> i18n.t(catalogue, key.ValidationInvalidEmail)
    InvalidUrl -> i18n.t(catalogue, key.ValidationInvalidUrl)
    InvalidType(expected) ->
      i18n.tf(catalogue, key.ValidationInvalidType, [#("expected", expected)])
    InvalidBoolean -> i18n.t(catalogue, key.ValidationInvalidBoolean)
    Minimum(min) ->
      i18n.tf(catalogue, key.ValidationMinimum, [#("min", float.to_string(min))])
    Maximum(max) ->
      i18n.tf(catalogue, key.ValidationMaximum, [#("max", float.to_string(max))])
    ExclusiveMinimum(min) ->
      i18n.tf(catalogue, key.ValidationExclusiveMinimum, [
        #("min", float.to_string(min)),
      ])
    ExclusiveMaximum(max) ->
      i18n.tf(catalogue, key.ValidationExclusiveMaximum, [
        #("max", float.to_string(max)),
      ])
    MultipleOf(multiple) ->
      i18n.tf(catalogue, key.ValidationMultipleOf, [
        #("multiple", float.to_string(multiple)),
      ])
    InvalidEnum -> i18n.t(catalogue, key.ValidationInvalidEnum)
    PatternMismatch -> i18n.t(catalogue, key.ValidationPatternMismatch)
    MinItems(min) ->
      i18n.tf(catalogue, key.ValidationMinItems, [#("min", int.to_string(min))])
    MaxItems(max) ->
      i18n.tf(catalogue, key.ValidationMaxItems, [#("max", int.to_string(max))])
    UniqueItems -> i18n.t(catalogue, key.ValidationUniqueItems)
  }
}

/// JSON Schema keyword (rule name) for the given failure variant.
pub fn rule_of(failure: ValidationFailure) -> String {
  case failure {
    Required -> "required"
    ImageRequired -> "required"
    InvalidImageUpload -> "type"
    MinLength(_) -> "minLength"
    MaxLength(_) -> "maxLength"
    InvalidEmail -> "format"
    InvalidUrl -> "format"
    InvalidType(_) -> "type"
    InvalidBoolean -> "type"
    Minimum(_) -> "minimum"
    Maximum(_) -> "maximum"
    ExclusiveMinimum(_) -> "exclusiveMinimum"
    ExclusiveMaximum(_) -> "exclusiveMaximum"
    MultipleOf(_) -> "multipleOf"
    InvalidEnum -> "enum"
    PatternMismatch -> "pattern"
    MinItems(_) -> "minItems"
    MaxItems(_) -> "maxItems"
    UniqueItems -> "uniqueItems"
  }
}
