// Render guard for number inputs whose schema combines a lower bound with
// multipleOf. HTML computes stepping from the `min` attribute, while JSON
// Schema anchors multipleOf at 0 — the rendered `min` must therefore be the
// smallest multiple satisfying the bound, or the native stepper would emit
// values the validator (correctly) rejects: minimum 1 + multipleOf 2 must
// step 2, 4, 6…, not 1, 3, 5…
//
// The same concern shapes the `ui:widget: "range"` slider, which has no
// typed input to fall back on: it renders only where the schema bounds the
// field on both ends, and every position it offers is a multiple of its step
// (multipleOf, else 1) from zero, with the bounds rounded inward to it.

import formosh/form/model
import formosh/form/view
import formosh/schema/parser
import formosh/schema/types
import formosh/schema/ui_parser
import gleam/dict
import gleam/list
import gleam/option.{None}
import gleam/string
import gleeunit/should
import lustre/element

fn render_number_schema(prop_json: String) -> String {
  let json =
    "{\"type\": \"object\", \"properties\": {\"n\": " <> prop_json <> "}}"
  let assert Ok(schema) = parser.parse_schema(json)
  model.init(schema)
  |> view.view
  |> element.to_string
}

fn render_ui(
  prop_json: String,
  ui_json: String,
  values: dict.Dict(String, types.Value),
) -> String {
  let json =
    "{\"type\": \"object\", \"properties\": {\"n\": " <> prop_json <> "}}"
  let assert Ok(schema) = parser.parse_schema(json)
  let assert Ok(ui) = ui_parser.parse(ui_json)
  // A `readOnly` field is hidden unless the form opts into showing it.
  model.init_with_full_config(schema, None, True, values, ui)
  |> view.view
  |> element.to_string
}

fn render_range(prop_json: String) -> String {
  render_ui(prop_json, "{\"n\":{\"ui:widget\":\"range\"}}", dict.new())
}

pub fn min_aligned_up_to_first_multiple_test() {
  let html =
    render_number_schema(
      "{\"type\": \"number\", \"minimum\": 1, \"multipleOf\": 2}",
    )
  html |> string.contains("min=\"2.0\"") |> should.be_true
  html |> string.contains("min=\"1.0\"") |> should.be_false
  html |> string.contains("step=\"2.0\"") |> should.be_true
}

pub fn min_kept_when_already_a_multiple_test() {
  let html =
    render_number_schema(
      "{\"type\": \"number\", \"minimum\": 4, \"multipleOf\": 2}",
    )
  html |> string.contains("min=\"4.0\"") |> should.be_true
}

pub fn min_unchanged_without_multiple_of_test() {
  let html = render_number_schema("{\"type\": \"number\", \"minimum\": 1}")
  html |> string.contains("min=\"1.0\"") |> should.be_true
}

pub fn exclusive_min_aligned_to_next_multiple_test() {
  let html =
    render_number_schema(
      "{\"type\": \"number\", \"exclusiveMinimum\": 2, \"multipleOf\": 2}",
    )
  html |> string.contains("min=\"4.0\"") |> should.be_true
}

pub fn fractional_multiple_min_aligned_test() {
  let html =
    render_number_schema(
      "{\"type\": \"number\", \"minimum\": 0.15, \"multipleOf\": 0.1}",
    )
  html |> string.contains("min=\"0.2\"") |> should.be_true
}

pub fn negative_min_aligned_test() {
  let html =
    render_number_schema(
      "{\"type\": \"number\", \"minimum\": -3, \"multipleOf\": 2}",
    )
  html |> string.contains("min=\"-2.0\"") |> should.be_true
}

pub fn range_renders_slider_on_both_bounds_test() {
  let html =
    render_range("{\"type\": \"integer\", \"minimum\": 1, \"maximum\": 5}")
  html |> string.contains("type=\"range\"") |> should.be_true
  html |> string.contains("min=\"1.0\"") |> should.be_true
  html |> string.contains("max=\"5.0\"") |> should.be_true
  html |> string.contains("step=\"1.0\"") |> should.be_true
  html |> string.contains("type=\"number\"") |> should.be_false
  html |> string.contains(" required") |> should.be_false
  // The readout is the input's description: it is the only place an unset
  // slider differs from one set to its first position.
  html
  |> string.contains("aria-describedby=\"n-range-value\"")
  |> should.be_true
  html |> string.contains("id=\"n-range-value\"") |> should.be_true
}

pub fn range_needs_both_bounds_test() {
  let unbounded = [
    "{\"type\": \"number\", \"minimum\": 1}",
    "{\"type\": \"number\", \"maximum\": 5}",
    "{\"type\": \"number\"}",
  ]
  list.each(unbounded, fn(prop) {
    let html = render_range(prop)
    html |> string.contains("type=\"number\"") |> should.be_true
    html |> string.contains("type=\"range\"") |> should.be_false
  })
}

pub fn range_steps_by_multiple_of_test() {
  let html =
    render_range(
      "{\"type\": \"number\", \"minimum\": 1, \"maximum\": 9, \"multipleOf\": 2}",
    )
  // 1 is no multiple of 2: the thumb starts at 2 and ends on the last
  // multiple below 9.
  html |> string.contains("min=\"2.0\"") |> should.be_true
  html |> string.contains("max=\"8.0\"") |> should.be_true
  html |> string.contains("step=\"2.0\"") |> should.be_true
}

pub fn range_rounds_exclusive_bounds_inward_test() {
  let html =
    render_range(
      "{\"type\": \"integer\", \"exclusiveMinimum\": 0, \"exclusiveMaximum\": 5}",
    )
  html |> string.contains("min=\"1.0\"") |> should.be_true
  html |> string.contains("max=\"4.0\"") |> should.be_true
}

pub fn range_rounds_off_grid_bounds_inward_test() {
  let html =
    render_range("{\"type\": \"integer\", \"minimum\": 1.5, \"maximum\": 4.5}")
  html |> string.contains("min=\"2.0\"") |> should.be_true
  html |> string.contains("max=\"4.0\"") |> should.be_true
}

pub fn range_keeps_the_tighter_bound_test() {
  let html =
    render_range(
      "{\"type\": \"integer\", \"minimum\": 2, \"exclusiveMinimum\": 4, \"maximum\": 9, \"exclusiveMaximum\": 7}",
    )
  html |> string.contains("min=\"5.0\"") |> should.be_true
  html |> string.contains("max=\"6.0\"") |> should.be_true
}

pub fn range_fewer_than_two_positions_keeps_number_input_test() {
  // No multiple of the step between the bounds — or exactly one: a thumb
  // with nowhere to move could never be set, and a required field behind
  // it never satisfied.
  let stuck = [
    "{\"type\": \"integer\", \"minimum\": 3, \"exclusiveMaximum\": 3}",
    "{\"type\": \"integer\", \"minimum\": 3, \"maximum\": 3}",
    "{\"type\": \"number\", \"minimum\": 0, \"maximum\": 0.5}",
    "{\"type\": \"integer\", \"exclusiveMinimum\": -3, \"exclusiveMaximum\": -1}",
    "{\"type\": \"integer\", \"minimum\": 0, \"maximum\": 3, \"multipleOf\": 5}",
  ]
  list.each(stuck, fn(prop) {
    let html = render_range(prop)
    html |> string.contains("type=\"number\"") |> should.be_true
    html |> string.contains("type=\"range\"") |> should.be_false
  })
}

pub fn range_fractional_multiple_of_test() {
  // Half-steps would put 0.5, 1.5… among the positions, and an integer
  // field rejects those — so the number input stays.
  let html =
    render_range(
      "{\"type\": \"integer\", \"minimum\": 0, \"maximum\": 10, \"multipleOf\": 0.5}",
    )
  html |> string.contains("type=\"number\"") |> should.be_true

  // A multiple that is whole only within the integrality tolerance snaps to
  // the integer it means instead of stepping through the fraction it carries.
  let html =
    render_range(
      "{\"type\": \"integer\", \"minimum\": 0, \"maximum\": 10, \"multipleOf\": 1.99999999999}",
    )
  html |> string.contains("step=\"2.0\"") |> should.be_true

  let html =
    render_range(
      "{\"type\": \"number\", \"minimum\": 0, \"maximum\": 1, \"multipleOf\": 0.5}",
    )
  html |> string.contains("type=\"range\"") |> should.be_true
  html |> string.contains("step=\"0.5\"") |> should.be_true
  html |> string.contains("max=\"1.0\"") |> should.be_true
}

pub fn range_without_multiple_of_steps_by_one_whatever_the_type_test() {
  // Whole numbers from zero: a fractional lower bound rounds up to the next
  // one, 2.5 included.
  let html =
    render_range("{\"type\": \"number\", \"minimum\": 2.5, \"maximum\": 5}")
  html |> string.contains("step=\"1.0\"") |> should.be_true
  html |> string.contains("min=\"3.0\"") |> should.be_true
  html |> string.contains("max=\"5.0\"") |> should.be_true
}

pub fn range_rounds_negative_bounds_inward_test() {
  let html =
    render_range(
      "{\"type\": \"number\", \"minimum\": -5, \"maximum\": -1.5, \"multipleOf\": 0.5}",
    )
  html |> string.contains("min=\"-5.0\"") |> should.be_true
  html |> string.contains("max=\"-1.5\"") |> should.be_true

  let html =
    render_range(
      "{\"type\": \"integer\", \"minimum\": -4.5, \"maximum\": -0.5}",
    )
  html |> string.contains("min=\"-4.0\"") |> should.be_true
  html |> string.contains("max=\"-1.0\"") |> should.be_true
}

pub fn range_empty_value_drawn_at_first_position_test() {
  let html =
    render_range("{\"type\": \"integer\", \"minimum\": 2, \"maximum\": 6}")
  html |> string.contains("value=\"2.0\"") |> should.be_true
  html |> string.contains("range-value\">—</span>") |> should.be_true

  let html =
    render_ui(
      "{\"type\": \"integer\", \"minimum\": 2, \"maximum\": 6}",
      "{\"n\":{\"ui:widget\":\"range\"}}",
      dict.from_list([#("n", types.IntegerValue(4))]),
    )
  html |> string.contains("value=\"4\"") |> should.be_true
  html |> string.contains("range-value\">4</span>") |> should.be_true
}

pub fn range_readonly_field_is_disabled_test() {
  let html =
    render_range(
      "{\"type\": \"integer\", \"minimum\": 1, \"maximum\": 5, \"readOnly\": true}",
    )
  html |> string.contains("type=\"range\"") |> should.be_true
  html |> string.contains(" disabled") |> should.be_true
  html |> string.contains("readonly=\"readonly\"") |> should.be_false
}

pub fn range_marks_a_required_field_test() {
  let assert Ok(schema) =
    parser.parse_schema(
      "{\"type\": \"object\", \"properties\": {\"n\": {\"type\": \"integer\", \"minimum\": 1, \"maximum\": 5}}, \"required\": [\"n\"]}",
    )
  let assert Ok(ui) = ui_parser.parse("{\"n\":{\"ui:widget\":\"range\"}}")
  model.init_with_full_config(schema, None, True, dict.new(), ui)
  |> view.view
  |> element.to_string
  |> string.contains(" required")
  |> should.be_true
}

pub fn range_yields_to_enum_options_test() {
  let html =
    render_range(
      "{\"type\": \"integer\", \"minimum\": 1, \"maximum\": 3, \"enum\": [1, 2, 3]}",
    )
  html |> string.contains("type=\"radio\"") |> should.be_true
  html |> string.contains("type=\"range\"") |> should.be_false
}

pub fn range_in_review_mode_is_plain_text_test() {
  let assert Ok(schema) =
    parser.parse_schema(
      "{\"type\": \"object\", \"properties\": {\"n\": {\"type\": \"integer\", \"minimum\": 1, \"maximum\": 5}}}",
    )
  let assert Ok(ui) = ui_parser.parse("{\"n\":{\"ui:widget\":\"range\"}}")
  let values = dict.from_list([#("n", types.IntegerValue(4))])
  let m = model.init_with_full_config(schema, None, True, values, ui)
  let html =
    model.FormModel(..m, read_only: True)
    |> view.view
    |> element.to_string
  html |> string.contains("type=\"range\"") |> should.be_false
  html |> string.contains("part=\"readonly-value\">4</span>") |> should.be_true
}
