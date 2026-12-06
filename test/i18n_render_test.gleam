// Render-level i18n checks: a model carrying `for_locale(Ru)` messages must
// render the Russian catalogue texts for every chrome string this PR covers,
// and `model.reset` must keep the locale. The English defaults are pinned by
// the pre-existing render tests, so only the Russian path is asserted here.

import formosh/fields/field_common
import formosh/fields/swipe_review_field
import formosh/form/model.{type FormModel, FormModel, UpdateFieldPath}
import formosh/form/path.{PropertySegment}
import formosh/form/update
import formosh/form/view
import formosh/i18n
import formosh/i18n/key
import formosh/schema/parser
import formosh/schema/properties
import formosh/schema/types
import formosh/schema/ui_parser
import gleam/dict
import gleam/option.{None, Some}
import gleam/string
import gleeunit/should
import lustre/element

fn parse(json: String) -> types.JsonSchema {
  let assert Ok(schema) = parser.parse_schema(json)
  schema
}

fn ru_model(schema: types.JsonSchema, ui_json: String) -> FormModel {
  let assert Ok(ui) = ui_parser.parse(ui_json)
  let m = model.init_with_full_config(schema, None, False, dict.new(), ui)
  FormModel(..m, messages: i18n.for_locale(i18n.Ru))
}

fn render_form(m: FormModel) -> String {
  view.view(m) |> element.to_string
}

// --- Footer buttons -------------------------------------------------------

const footer_schema_json = "{\"type\":\"object\",\"properties\":{\"name\":{\"type\":\"string\"}}}"

pub fn footer_buttons_render_russian_test() {
  let html = render_form(ru_model(parse(footer_schema_json), "{}"))
  html |> string.contains("Отправить") |> should.be_true
  html |> string.contains("Сбросить") |> should.be_true
  // And the English default is untouched for a default-messages model.
  let en = model.init(parse(footer_schema_json))
  render_form(en) |> string.contains("Submit") |> should.be_true
}

pub fn reset_preserves_messages_test() {
  let m = ru_model(parse(footer_schema_json), "{}")
  let reset_model = model.reset(m)
  i18n.t(reset_model.messages, key.FormSubmit)
  |> should.equal("Отправить")
}

// --- Array add/remove + collapse label ------------------------------------

const array_schema_json = "{\"type\":\"object\",\"properties\":{\"zones\":{\"type\":\"array\",\"items\":{\"type\":\"object\",\"properties\":{\"label\":{\"type\":\"string\"}}}}}}"

const collapse_ui_json = "{\"zones\":{\"ui:options\":{\"collapseCompleted\":true}}}"

fn array_model_with_one_row() -> FormModel {
  let m = ru_model(parse(array_schema_json), collapse_ui_json)
  FormModel(
    ..m,
    values: types.ObjectValue([
      #(
        "zones",
        types.ArrayValue([
          types.ObjectValue([#("label", types.StringValue("Лёгкое"))]),
        ]),
      ),
    ]),
  )
}

pub fn array_buttons_render_russian_test() {
  let html = render_form(array_model_with_one_row())
  html |> string.contains("Добавить элемент") |> should.be_true
  html |> string.contains("Удалить") |> should.be_true
}

pub fn collapse_label_renders_russian_default_test() {
  // No explicit `collapseCompletedLabel` — the catalogue default must be used.
  let html = render_form(array_model_with_one_row())
  html |> string.contains("Сворачивать заполненные") |> should.be_true
}

// --- Boolean radio labels ---------------------------------------------------

const boolean_schema_json = "{\"type\":\"object\",\"properties\":{\"active\":{\"type\":\"boolean\"}}}"

pub fn boolean_radios_render_russian_test() {
  let html = render_form(ru_model(parse(boolean_schema_json), "{}"))
  html |> string.contains(">Да<") |> should.be_true
  html |> string.contains(">Нет<") |> should.be_true
}

// --- Select placeholder -----------------------------------------------------

const select_schema_json = "{\"type\":\"object\",\"properties\":{\"state\":{\"type\":\"string\",\"enum\":[\"present\",\"absent\"]}}}"

pub fn select_placeholder_renders_russian_test() {
  // `ui:widget: "select"` — a ≤5-value enum would render as a radio group,
  // which has no placeholder option.
  let html =
    render_form(ru_model(
      parse(select_schema_json),
      "{\"state\":{\"ui:widget\":\"select\"}}",
    ))
  html |> string.contains("Выберите вариант...") |> should.be_true
}

// --- Swipe-review controls --------------------------------------------------

const swipe_schema_json = "{\"type\":\"object\",\"properties\":{\"zones\":{\"type\":\"object\",\"properties\":{\"r\":{\"type\":\"object\",\"title\":\"Region\",\"properties\":{\"a\":{\"type\":\"string\",\"title\":\"Zone A\",\"enum\":[\"positive\",\"negative\",\"inaccessible\"]},\"b\":{\"type\":\"string\",\"title\":\"Zone B\",\"enum\":[\"positive\",\"negative\",\"inaccessible\"]}}}}}}}"

fn render_swipe(m: FormModel) -> String {
  let zones_path = [PropertySegment("zones")]
  let assert Some(prop) = properties.get(m.schema.properties, "zones")
  let ctx =
    field_common.make_field_ctx(
      model: m,
      path: zones_path,
      property: prop,
      is_required: False,
      is_disabled: False,
      is_readonly: False,
    )
  swipe_review_field.render(ctx, m) |> element.to_string
}

pub fn swipe_controls_render_russian_test() {
  // Default `ui:options` — the Да/Нет/Пропустить labels come from the
  // catalogue, not from a per-branch override.
  let m = ru_model(parse(swipe_schema_json), "{}")
  let path_a = [
    PropertySegment("zones"),
    PropertySegment("r"),
    PropertySegment("a"),
  ]
  // Answer one of the two zones: the sheet keeps the other row (with the
  // choice buttons) plus the foot controls with the undo button.
  let #(m2, _) =
    update.update(m, UpdateFieldPath(path_a, types.StringValue("positive")))
  let html = render_swipe(m2)
  html |> string.contains("← Назад") |> should.be_true
  html |> string.contains(">Да<") |> should.be_true
  html |> string.contains(">Нет<") |> should.be_true
}
