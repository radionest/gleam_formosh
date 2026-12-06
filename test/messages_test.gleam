import formosh/form/path
import formosh/i18n
import formosh/i18n/key
import formosh/validation/error
import formosh/validation/messages
import gleam/dict
import gleeunit/should

pub fn required_format_test() {
  messages.format(i18n.default(), messages.Required)
  |> should.equal("This field is required")
}

pub fn required_rule_test() {
  messages.rule_of(messages.Required)
  |> should.equal("required")
}

pub fn min_length_format_test() {
  messages.format(i18n.default(), messages.MinLength(3))
  |> should.equal("Must be at least 3 characters")
}

pub fn min_length_rule_test() {
  messages.rule_of(messages.MinLength(3))
  |> should.equal("minLength")
}

pub fn invalid_email_format_test() {
  messages.format(i18n.default(), messages.InvalidEmail)
  |> should.equal("Invalid email address")
}

pub fn invalid_type_string_format_test() {
  messages.format(i18n.default(), messages.InvalidType("string"))
  |> should.equal("Must be a string")
}

pub fn invalid_type_number_format_test() {
  messages.format(i18n.default(), messages.InvalidType("number"))
  |> should.equal("Must be a number")
}

pub fn invalid_type_rule_test() {
  messages.rule_of(messages.InvalidType("string"))
  |> should.equal("type")
}

pub fn minimum_format_test() {
  messages.format(i18n.default(), messages.Minimum(5.0))
  |> should.equal("Must be at least 5.0")
}

pub fn minimum_rule_test() {
  messages.rule_of(messages.Minimum(5.0))
  |> should.equal("minimum")
}

pub fn pattern_mismatch_format_test() {
  messages.format(i18n.default(), messages.PatternMismatch)
  |> should.equal("Does not match the required format")
}

pub fn pattern_mismatch_rule_test() {
  messages.rule_of(messages.PatternMismatch)
  |> should.equal("pattern")
}

pub fn min_items_format_test() {
  messages.format(i18n.default(), messages.MinItems(2))
  |> should.equal("At least 2 item(s) required")
}

pub fn min_items_rule_test() {
  messages.rule_of(messages.MinItems(2))
  |> should.equal("minItems")
}

pub fn max_items_format_test() {
  messages.format(i18n.default(), messages.MaxItems(5))
  |> should.equal("At most 5 item(s) allowed")
}

pub fn max_items_rule_test() {
  messages.rule_of(messages.MaxItems(5))
  |> should.equal("maxItems")
}

pub fn multiple_of_format_test() {
  messages.format(i18n.default(), messages.MultipleOf(5.0))
  |> should.equal("Must be a multiple of 5.0")
}

pub fn multiple_of_rule_test() {
  messages.rule_of(messages.MultipleOf(5.0))
  |> should.equal("multipleOf")
}

// A locale switch re-renders validation text through `error.from_failure`.
pub fn from_failure_ru_test() {
  let catalogue = i18n.for_locale(i18n.Ru)
  let err =
    error.from_failure(
      catalogue,
      path.from_field_name("email"),
      messages.Required,
    )
  err.message |> should.equal("Это обязательное поле")
  err.rule |> should.equal("required")
}

// An override wins over the locale dictionary, placeholders included.
pub fn from_failure_override_test() {
  let catalogue =
    i18n.default()
    |> i18n.with_overrides(
      dict.from_list([
        #(key.ValidationMinLength, "At least {min}!"),
      ]),
    )
  let err =
    error.from_failure(
      catalogue,
      path.from_field_name("bio"),
      messages.MinLength(3),
    )
  err.message |> should.equal("At least 3!")
}
