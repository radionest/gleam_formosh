import formosh/component
import formosh/form/model.{FormSubmitted, UpdateFieldPath}
import formosh/form/path.{PropertySegment, get_at_path}
import formosh/i18n
import formosh/i18n/key
import formosh/internal/component_core as core
import formosh/schema/parser
import formosh/schema/serializer
import formosh/schema/types.{ArrayValue, StringValue}
import formosh/schema/ui_parser
import gleam/dict
import gleam/dynamic
import gleam/dynamic/decode
import gleam/json
import gleam/list
import gleam/option.{None, Some}
import gleam/string
import gleeunit/should
import lustre/element

fn parse(json: String) {
  let assert Ok(schema) = parser.parse_schema(json)
  schema
}

fn name_schema() {
  parse(
    "{\"type\":\"object\",\"properties\":{\"name\":{\"type\":\"string\"}},\"required\":[\"name\"]}",
  )
}

fn loaded() {
  let #(model, _) = core.init(Nil)
  let #(model, _) = core.update(model, core.SchemaChanged(name_schema()))
  model
}

fn edited() {
  let #(model, _) =
    core.update(
      loaded(),
      core.FormMessage(UpdateFieldPath(
        [PropertySegment("name")],
        StringValue("Ada"),
      )),
    )
  model
}

fn form_values(model: core.Model) {
  let assert Some(form_model) = model.form_model
  form_model.values
}

/// Materialised text of the required-"name" error the initial
/// `validate_all_fields` pass stored on the form model.
fn required_error_message(model: core.Model) -> String {
  let assert Some(form_model) = model.form_model
  let assert Ok([error]) = dict.get(form_model.errors, "name")
  error.message
}

pub fn schema_changed_initializes_and_validates_test() {
  let assert Some(form_model) = loaded().form_model
  // required "name" is empty → validation ran and found it
  form_model.is_valid |> should.be_false()
}

pub fn reinit_tops_arrays_to_min_items_test() {
  let schema =
    parse(
      "{\"type\":\"object\",\"properties\":{\"tags\":{\"type\":\"array\",\"minItems\":2,\"items\":{\"type\":\"string\"}}}}",
    )
  let #(model, _) = core.init(Nil)
  let #(model, _) = core.update(model, core.SchemaChanged(schema))
  let assert Some(ArrayValue(items)) =
    get_at_path(form_values(model), [PropertySegment("tags")])
  list.length(items) |> should.equal(2)
}

pub fn initial_values_change_replaces_user_edits_test() {
  let #(model, _) =
    core.update(
      edited(),
      core.InitialValuesChanged(dict.from_list([#("name", StringValue("Bob"))])),
    )
  get_at_path(form_values(model), [PropertySegment("name")])
  |> should.equal(Some(StringValue("Bob")))
}

pub fn read_only_toggle_preserves_values_test() {
  let before = edited()
  let #(after, _) = core.update(before, core.ReadOnlyChanged(True))
  form_values(after) |> should.equal(form_values(before))
  let assert Some(form_model) = after.form_model
  form_model.read_only |> should.be_true()
}

pub fn ui_schema_patch_preserves_values_test() {
  let before = edited()
  let #(after, _) = core.update(before, core.UiSchemaChanged(before.ui_schema))
  form_values(after) |> should.equal(form_values(before))
}

/// Locale change patches the form in place and re-translates the already
/// materialised error texts (English → Russian).
pub fn locale_change_retranslates_stored_errors_test() {
  let before = loaded()
  required_error_message(before) |> should.equal("This field is required")

  let #(after, _) = core.update(before, core.LocaleChanged(i18n.Ru))
  form_values(after) |> should.equal(form_values(before))
  let assert Some(ru_form) = after.form_model
  ru_form.messages
  |> i18n.t(key.ValidationRequired)
  |> should.equal("Это обязательное поле")
  required_error_message(after) |> should.equal("Это обязательное поле")
}

/// The `messages` attribute replaces the whole override set — an override of
/// `validation.required` re-translates the stored error to the host's text.
pub fn messages_override_retranslates_stored_errors_test() {
  let before = loaded()
  let #(after, _) =
    core.update(
      before,
      core.MessagesChanged(
        dict.from_list([
          #(key.ValidationRequired, "Fill it in"),
        ]),
      ),
    )
  form_values(after) |> should.equal(form_values(before))
  required_error_message(after) |> should.equal("Fill it in")
}

/// The waiting text renders from the component model before any form exists,
/// so it follows the locale without a schema.
pub fn waiting_for_schema_follows_locale_test() {
  let #(model, _) = core.init(Nil)
  core.view(model)
  |> element.to_string
  |> string.contains("Waiting for schema...")
  |> should.be_true

  let #(model, _) = core.update(model, core.LocaleChanged(i18n.Ru))
  core.view(model)
  |> element.to_string
  |> string.contains("Ожидание схемы...")
  |> should.be_true
}

pub fn submit_method_without_url_does_not_reinit_test() {
  let before = edited()
  let #(after, _) = core.update(before, core.SubmitMethodChanged("PUT"))
  form_values(after) |> should.equal(form_values(before))
}

pub fn form_submitted_clears_submission_result_test() {
  let #(model, _) =
    core.update(edited(), core.FormMessage(FormSubmitted(Ok("saved"))))
  let assert Some(form_model) = model.form_model
  form_model.submission_result |> should.equal(None)
}

pub fn show_readonly_fields_change_reinitializes_test() {
  let before = edited()
  let #(after, _) = core.update(before, core.ShowReadonlyFieldsChanged(False))
  // reinit path: the user edit is rebuilt away (characterizes current semantics)
  get_at_path(form_values(after), [PropertySegment("name")])
  |> should.not_equal(Some(StringValue("Ada")))
}

pub fn submit_result_payload_shapes_test() {
  core.submit_result_payload(Ok("body"))
  |> json.to_string
  |> should.equal("{\"status\":\"success\",\"data\":\"body\"}")
  core.submit_result_payload(Error("boom"))
  |> json.to_string
  |> should.equal("{\"status\":\"error\",\"error\":\"boom\"}")
}

pub fn change_event_payload_carries_values_and_flags_test() {
  let assert Some(form_model) = edited().form_model
  let payload = json.to_string(core.change_event_payload(form_model))
  string.contains(payload, "\"name\":\"Ada\"") |> should.be_true()
  string.contains(payload, "\"isValid\":") |> should.be_true()
  string.contains(payload, "\"isDirty\":") |> should.be_true()
}

pub fn parse_schema_attr_test() {
  core.parse_schema_attr("{\"type\":\"object\",\"properties\":{}}")
  |> should.be_ok()
  core.parse_schema_attr("nope") |> should.be_error()
}

pub fn parse_initial_values_attr_test() {
  core.parse_initial_values_attr("{\"name\":\"Ada\"}") |> should.be_ok()
  core.parse_initial_values_attr("[1,2]") |> should.be_error()
}

pub fn parse_ui_schema_attr_test() {
  core.parse_ui_schema_attr("{\"ui:placeholder\":\"x\"}") |> should.be_ok()
  core.parse_ui_schema_attr("{") |> should.be_error()
}

pub fn parse_bool_attr_is_strict_test() {
  core.parse_bool_attr("true") |> should.be_true()
  core.parse_bool_attr("TRUE") |> should.be_false()
  core.parse_bool_attr("") |> should.be_false()
}

pub fn parse_locale_attr_test() {
  core.parse_locale_attr("ru") |> should.equal(Ok(core.LocaleChanged(i18n.Ru)))
  core.parse_locale_attr("en") |> should.equal(Ok(core.LocaleChanged(i18n.En)))
  // Unknown values warn but still resolve to English…
  core.parse_locale_attr("de") |> should.equal(Ok(core.LocaleChanged(i18n.En)))
  // …as does the removed attribute ("").
  core.parse_locale_attr("") |> should.equal(Ok(core.LocaleChanged(i18n.En)))
}

pub fn parse_messages_attr_test() {
  core.parse_messages_attr("{\"form.submit\": \"Go\"}")
  |> should.equal(
    Ok(core.MessagesChanged(dict.from_list([#(key.FormSubmit, "Go")]))),
  )
  // Unknown keys are skipped into the warning, not rejected.
  core.parse_messages_attr("{\"unknown.key\": \"x\"}")
  |> should.equal(Ok(core.MessagesChanged(dict.new())))
  // Removed attribute and `null` mean "no overrides".
  core.parse_messages_attr("")
  |> should.equal(Ok(core.MessagesChanged(dict.new())))
  core.parse_messages_attr("null")
  |> should.equal(Ok(core.MessagesChanged(dict.new())))
  // Bad JSON is a hard error (attribute ignored).
  core.parse_messages_attr("{") |> should.equal(Error(Nil))
}

pub fn change_values_decoder_test() {
  let payload =
    dynamic.properties([
      #(
        dynamic.string("detail"),
        dynamic.properties([
          #(
            dynamic.string("values"),
            dynamic.properties([
              #(dynamic.string("name"), dynamic.string("Ada")),
            ]),
          ),
        ]),
      ),
    ])
  decode.run(payload, core.change_values_decoder())
  |> should.equal(Ok(dict.from_list([#("name", StringValue("Ada"))])))
}

fn submit_detail(fields: List(#(String, String))) {
  dynamic.properties([
    #(
      dynamic.string("detail"),
      dynamic.properties(
        list.map(fields, fn(pair) {
          #(dynamic.string(pair.0), dynamic.string(pair.1))
        }),
      ),
    ),
  ])
}

pub fn submit_result_decoder_test() {
  decode.run(
    submit_detail([#("status", "success"), #("data", "saved")]),
    core.submit_result_decoder(),
  )
  |> should.equal(Ok(Ok("saved")))
  decode.run(
    submit_detail([#("status", "error"), #("error", "boom")]),
    core.submit_result_decoder(),
  )
  |> should.equal(Ok(Error("boom")))
  decode.run(
    submit_detail([#("status", "weird")]),
    core.submit_result_decoder(),
  )
  |> should.be_error()
}

pub fn typed_ui_schema_reaches_component_core_test() {
  let assert Ok(ui) = ui_parser.parse("{\"secret\":{\"ui:widget\":\"hidden\"}}")
  core.parse_ui_schema_attr(json.to_string(serializer.ui_schema_to_json(ui)))
  |> should.equal(Ok(core.UiSchemaChanged(ui)))
}

pub fn typed_ui_schema_attribute_matches_string_form_test() {
  let assert Ok(ui) = ui_parser.parse("{\"secret\":{\"ui:widget\":\"hidden\"}}")
  component.ui_schema(ui)
  |> should.equal(
    component.ui_schema_string(json.to_string(serializer.ui_schema_to_json(ui))),
  )
}

pub fn typed_messages_attribute_matches_string_form_test() {
  let overrides = dict.from_list([#(key.ValidationRequired, "Fill it in")])
  component.messages(overrides)
  |> should.equal(component.messages_string(
    json.object([#("validation.required", json.string("Fill it in"))])
    |> json.to_string,
  ))
}

/// Removing the `initial-values` attribute reaches the parser as `""` —
/// that means "no initial values" (the documented `{}` default), not a
/// parse error (#158). `null` behaves the same, mirroring `ui_parser`.
pub fn initial_values_empty_string_resets_test() {
  core.parse_initial_values_attr("")
  |> should.equal(Ok(core.InitialValuesChanged(dict.new())))
}

pub fn initial_values_null_string_resets_test() {
  core.parse_initial_values_attr("null")
  |> should.equal(Ok(core.InitialValuesChanged(dict.new())))
}
