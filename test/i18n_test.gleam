import formosh/form/update
import formosh/i18n
import formosh/i18n/key
import gleam/dict
import gleam/list
import gleam/option.{None, Some}
import gleeunit
import gleeunit/should

pub fn main() {
  gleeunit.main()
}

// Every catalogue key with its canonical JSON name — the round-trip below
// walks this list, so a new Key variant must be added here too.
fn all_keys() -> List(#(key.Key, String)) {
  [
    #(key.FormSubmit, "form.submit"),
    #(key.FormSubmitting, "form.submitting"),
    #(key.FormReset, "form.reset"),
    #(key.ArrayAdd, "array.add"),
    #(key.ArrayRemove, "array.remove"),
    #(key.BooleanTrue, "boolean.true"),
    #(key.BooleanFalse, "boolean.false"),
    #(key.SelectPlaceholder, "select.placeholder"),
    #(key.ImageAdd, "image.add"),
    #(key.ImageAltUploaded, "image.altUploaded"),
    #(key.ImageAltUploading, "image.altUploading"),
    #(key.CollapseCompleted, "collapse.completed"),
    #(key.SwipeBack, "swipe.back"),
    #(key.SwipeFillRemaining, "swipe.fillRemaining"),
    #(key.SwipeAllReviewed, "swipe.allReviewed"),
    #(key.SwipeAnswerYes, "swipe.answerYes"),
    #(key.SwipeAnswerNo, "swipe.answerNo"),
    #(key.SwipeAnswerSkip, "swipe.answerSkip"),
    #(key.SwipeHideAnswered, "swipe.hideAnswered"),
    #(key.UnionOption, "union.option"),
    #(key.UnionTypeString, "union.type.string"),
    #(key.UnionTypeNumber, "union.type.number"),
    #(key.UnionTypeInteger, "union.type.integer"),
    #(key.UnionTypeBoolean, "union.type.boolean"),
    #(key.UnionTypeObject, "union.type.object"),
    #(key.UnionTypeArray, "union.type.array"),
    #(key.UnionTypeNull, "union.type.null"),
    #(key.ComponentWaitingForSchema, "component.waitingForSchema"),
    #(key.UploadTooLarge, "upload.tooLarge"),
    #(key.UploadFailed, "upload.failed"),
    #(key.UploadMissingUrl, "upload.missingUrl"),
    #(key.SubmitValidated, "submit.validated"),
    #(key.SubmitGetNotSupported, "submit.getNotSupported"),
    #(key.SubmitUnsupportedMethod, "submit.unsupportedMethod"),
    #(key.SubmitServerError, "submit.serverError"),
    #(key.SubmitHttpError, "submit.httpError"),
    #(key.SubmitNetworkError, "submit.networkError"),
    #(key.SubmitInvalidUrl, "submit.invalidUrl"),
    #(key.SubmitInvalidResponse, "submit.invalidResponse"),
    #(key.SubmitBadBody, "submit.badBody"),
    #(key.SubmitUnexpectedResponse, "submit.unexpectedResponse"),
    #(key.ValidationRequired, "validation.required"),
    #(key.ValidationImageRequired, "validation.imageRequired"),
    #(key.ValidationInvalidImageUpload, "validation.invalidImageUpload"),
    #(key.ValidationMinLength, "validation.minLength"),
    #(key.ValidationMaxLength, "validation.maxLength"),
    #(key.ValidationInvalidEmail, "validation.invalidEmail"),
    #(key.ValidationInvalidUrl, "validation.invalidUrl"),
    #(key.ValidationInvalidType, "validation.invalidType"),
    #(key.ValidationInvalidBoolean, "validation.invalidBoolean"),
    #(key.ValidationMinimum, "validation.minimum"),
    #(key.ValidationMaximum, "validation.maximum"),
    #(key.ValidationExclusiveMinimum, "validation.exclusiveMinimum"),
    #(key.ValidationExclusiveMaximum, "validation.exclusiveMaximum"),
    #(key.ValidationMultipleOf, "validation.multipleOf"),
    #(key.ValidationInvalidEnum, "validation.invalidEnum"),
    #(key.ValidationPatternMismatch, "validation.patternMismatch"),
    #(key.ValidationMinItems, "validation.minItems"),
    #(key.ValidationMaxItems, "validation.maxItems"),
    #(key.ValidationUniqueItems, "validation.uniqueItems"),
  ]
}

// English is the default locale.
pub fn default_is_english_test() {
  let messages = i18n.default()
  i18n.t(messages, key.FormSubmit) |> should.equal("Submit")
  i18n.t(messages, key.ValidationMinLength)
  |> should.equal("Must be at least {min} characters")
  i18n.t(messages, key.ArrayAdd) |> should.equal("Add item")
}

// A locale switch swaps the fallback dictionary.
pub fn ru_locale_test() {
  let messages = i18n.for_locale(i18n.Ru)
  i18n.t(messages, key.FormSubmit) |> should.equal("Отправить")
  i18n.t(messages, key.ValidationMinLength)
  |> should.equal("Длина должна быть не менее {min} символов")
}

// Overrides win over the locale dictionary; sibling keys stay localized.
pub fn override_beats_locale_test() {
  let messages =
    i18n.for_locale(i18n.Ru)
    |> i18n.with_overrides(dict.from_list([#(key.FormSubmit, "Send it")]))
  i18n.t(messages, key.FormSubmit) |> should.equal("Send it")
  i18n.t(messages, key.FormReset) |> should.equal("Сбросить")
}

// Placeholders are substituted at render time; unknown ones render as-is.
pub fn tf_substitution_test() {
  let messages = i18n.default()
  i18n.tf(messages, key.ValidationMinLength, [#("min", "3")])
  |> should.equal("Must be at least 3 characters")
  i18n.tf(messages, key.UploadTooLarge, [#("size", "5"), #("max", "2")])
  |> should.equal("File too large: 5MB (max 2MB)")
  i18n.tf(messages, key.UnionOption, []) |> should.equal("Option {n}")
}

// An override keeps its placeholders verbatim and tf still substitutes them.
pub fn tf_with_override_test() {
  let messages =
    i18n.default()
    |> i18n.with_overrides(
      dict.from_list([
        #(key.ValidationMinLength, "Min {min}!"),
      ]),
    )
  i18n.tf(messages, key.ValidationMinLength, [#("min", "8")])
  |> should.equal("Min 8!")
  i18n.tf(messages, key.ValidationMinLength, [])
  |> should.equal("Min {min}!")
}

// `from_string(to_string(k)) == Ok(k)` for the whole catalogue.
pub fn key_round_trip_test() {
  list.each(all_keys(), fn(pair) {
    let #(variant, name) = pair
    key.to_string(variant) |> should.equal(name)
    key.from_string(name) |> should.equal(Ok(variant))
  })
}

// The exact default English text for every key, in `all_keys()` order —
// a copy of `i18n/en.gleam`, not an import, so a future edit to default
// output cannot pass silently.
fn all_en_texts() -> List(String) {
  [
    "Submit",
    "Submitting...",
    "Reset",
    "Add item",
    "Remove",
    "Yes",
    "No",
    "Select an option...",
    "Add photo",
    "Uploaded image",
    "Uploading...",
    "Collapse completed",
    "← Back",
    "Mark remaining as \"{label}\"",
    "All zones reviewed",
    "Yes",
    "No",
    "Skip",
    "Hide answered",
    "Option {n}",
    "String",
    "Number",
    "Integer",
    "Boolean",
    "Object",
    "Array",
    "Null",
    "Waiting for schema...",
    "File too large: {size}MB (max {max}MB)",
    "Upload failed: {status}",
    "Server response missing 'url' field",
    "Form validated successfully",
    "GET method not yet supported",
    "Unsupported HTTP method: {method}",
    "Server error: {body}",
    "HTTP error: {body}",
    "Network connection failed",
    "Invalid URL: {url}",
    "Invalid response format",
    "Invalid request body format",
    "Unexpected response: {body}",
    "This field is required",
    "At least one image is required",
    "Invalid image upload value",
    "Must be at least {min} characters",
    "Must be at most {max} characters",
    "Invalid email address",
    "Invalid URL",
    "Must be a {expected}",
    "Must be true or false",
    "Must be at least {min}",
    "Must be at most {max}",
    "Must be greater than {min}",
    "Must be less than {max}",
    "Must be a multiple of {multiple}",
    "Value is not one of the allowed options",
    "Does not match the required format",
    "At least {min} item(s) required",
    "At most {max} item(s) allowed",
    "Items must be unique",
  ]
}

// Every key's default English text is pinned byte-for-byte.
pub fn en_texts_pinned_test() {
  let keys = all_keys()
  let texts = all_en_texts()
  list.length(keys) |> should.equal(list.length(texts))
  let messages = i18n.default()
  list.zip(keys, texts)
  |> list.each(fn(pair) {
    let #(key_pair, text) = pair
    let #(variant, _) = key_pair
    i18n.t(messages, variant) |> should.equal(text)
  })
}

pub fn from_string_unknown_test() {
  key.from_string("nope.nothing") |> should.equal(Error(Nil))
}

// Empty string and null mean "no overrides".
pub fn parse_empty_test() {
  let #(result, warning) = i18n.parse_with_warning("")
  result |> should.equal(Ok(dict.new()))
  warning |> should.equal(None)

  let #(result, warning) = i18n.parse_with_warning("null")
  result |> should.equal(Ok(dict.new()))
  warning |> should.equal(None)
}

// Bad JSON is a hard error; the attribute is ignored by the caller.
pub fn parse_bad_json_test() {
  let #(result, warning) = i18n.parse_with_warning("{not json")
  let assert Error(_) = result
  warning |> should.equal(None)
}

// Unknown keys and non-string values are skipped and reported in the
// warning; valid entries still parse.
pub fn parse_skips_unknown_and_non_string_test() {
  let #(result, warning) =
    i18n.parse_with_warning(
      "{\"form.submit\": \"Go\", \"unknown.key\": \"x\", \"array.add\": 5}",
    )
  result
  |> should.equal(Ok(dict.from_list([#(key.FormSubmit, "Go")])))
  let assert Some(w) = warning
  w
  |> should.equal(
    "formosh: messages: skipped unknown keys and non-string values: "
    <> "unknown.key, array.add",
  )
}

// A clean object parses fully and silently.
pub fn parse_clean_object_test() {
  let #(result, warning) =
    i18n.parse_with_warning(
      "{\"form.submit\": \"Go\", \"form.reset\": \"Clear\"}",
    )
  result
  |> should.equal(
    Ok(dict.from_list([#(key.FormSubmit, "Go"), #(key.FormReset, "Clear")])),
  )
  warning |> should.equal(None)
}

// Upload FFI codes map to catalogue keys; the English output is identical
// to the text the JS FFI used to build inline.
pub fn format_upload_error_english_test() {
  update.format_upload_error(i18n.default(), "tooLarge", ["5", "2"])
  |> should.equal("File too large: 5MB (max 2MB)")
  update.format_upload_error(i18n.default(), "failed", ["500"])
  |> should.equal("Upload failed: 500")
  update.format_upload_error(i18n.default(), "missingUrl", [])
  |> should.equal("Server response missing 'url' field")
}

// `other` — and any unknown code — passes the raw message through.
pub fn format_upload_error_other_passthrough_test() {
  update.format_upload_error(i18n.default(), "other", ["Network failure"])
  |> should.equal("Network failure")
  update.format_upload_error(i18n.default(), "whatever", ["mystery"])
  |> should.equal("mystery")
}

// A missing detail renders as "" — the formatter is total.
pub fn format_upload_error_missing_details_test() {
  update.format_upload_error(i18n.default(), "other", []) |> should.equal("")
  update.format_upload_error(i18n.default(), "tooLarge", ["5"])
  |> should.equal("File too large: 5MB (max MB)")
  update.format_upload_error(i18n.default(), "failed", [])
  |> should.equal("Upload failed: ")
}

// The ru locale renders the same codes from its own dictionary.
pub fn format_upload_error_ru_test() {
  let messages = i18n.for_locale(i18n.Ru)
  update.format_upload_error(messages, "tooLarge", ["5", "2"])
  |> should.equal("Файл слишком большой: 5 МБ (макс. 2 МБ)")
  update.format_upload_error(messages, "missingUrl", [])
  |> should.equal("В ответе сервера отсутствует поле 'url'")
}
