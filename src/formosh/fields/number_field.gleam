/// Number and integer field renderer.
///
/// Renders numeric input fields for both integer and floating-point types
/// with min/max/step constraints from the schema. `ui:widget: "range"` turns
/// a bounded field into a native slider (`render_range`).
import formosh/fields/field_common.{type FieldRenderCtx}
import formosh/form/model.{type FormMsg, UpdateFieldPath}
import formosh/form/path
import formosh/schema/types
import gleam/bool
import gleam/float
import gleam/int
import gleam/list
import gleam/option.{type Option, None, Some}
import lustre/attribute
import lustre/element.{type Element}
import lustre/element/html
import lustre/event

/// Render a number or integer field: the slider where `ui:widget: "range"`
/// finds a grid the schema bounds on both ends, else the number input.
pub fn render(ctx: FieldRenderCtx) -> Element(FormMsg) {
  case range_grid(ctx) {
    Some(grid) -> render_range(ctx, grid)
    None -> render_number_input(ctx)
  }
}

/// Render the number input.
///
/// ## Features
/// - Integer vs decimal input (step="1" vs step="any")
/// - Min/max value constraints from schema
/// - Exclusive min/max handling
/// - Multiple-of (step) constraints
fn render_number_input(ctx: FieldRenderCtx) -> Element(FormMsg) {
  let is_integer = case ctx.property.field_type {
    Some(types.IntegerType) -> True
    _ -> False
  }

  let current_value = field_common.extract_number_value(ctx.value)
  let field_name = path.get_field_name(ctx.path)

  // Build constraint attributes
  let constraint_attrs = get_number_constraints_attributes(ctx.property)

  // Add readonly attribute if needed
  let readonly_attrs = case ctx.is_readonly {
    True -> [attribute.attribute("readonly", "readonly")]
    False -> []
  }

  let placeholder_attrs = case ctx.hints.placeholder {
    Some(p) -> [attribute.attribute("placeholder", p)]
    None -> []
  }
  let autofocus_attrs = case ctx.hints.autofocus {
    Some(True) -> [attribute.attribute("autofocus", "")]
    _ -> []
  }

  html.div(
    [
      attribute.class("formosh-field-wrapper"),
      attribute.attribute("part", "field-wrapper"),
    ],
    [
      field_common.render_label(
        field_name: field_name,
        property: ctx.property,
        is_required: ctx.is_required,
        hints: ctx.hints,
      ),
      html.input(
        list.flatten([
          [
            attribute.id(path.to_string(ctx.path)),
            attribute.name(field_name),
            attribute.type_("number"),
            attribute.value(current_value),
            attribute.class("formosh-input formosh-number"),
            attribute.attribute("part", "input number"),
            attribute.required(ctx.is_required),
            attribute.disabled(ctx.is_disabled),
            case is_integer {
              True -> attribute.step("1")
              False -> attribute.step("any")
            },
            event.on_change(fn(val) {
              handle_number_input(ctx.path, val, is_integer)
            }),
          ],
          constraint_attrs,
          readonly_attrs,
          placeholder_attrs,
          autofocus_attrs,
        ]),
      ),
      field_common.render_help_text(ctx.property, ctx.hints),
    ],
  )
}

/// The positions a slider's thumb can take: every multiple of `step` from
/// `lower` up to `upper`, both included.
type RangeGrid {
  RangeGrid(lower: Float, upper: Float, step: Float)
}

/// One end of the range a schema bounds a field with.
type Bound {
  Inclusive(Float)
  Exclusive(Float)
}

/// The grid the `ui:widget: "range"` slider moves on, or `None` to keep the
/// number input. A slider only earns its place where every position it
/// offers satisfies the schema: the field needs both bounds, and they need
/// to leave at least two multiples of the step between them — a thumb with
/// nowhere to move could never set a value.
///
/// The grid is anchored at 0, where `multipleOf` anchors it. The step is
/// `multipleOf`, or 1 without one — so a slider without `multipleOf` moves
/// in whole numbers whatever the type.
fn range_grid(ctx: FieldRenderCtx) -> Option(RangeGrid) {
  use <- bool.guard(ctx.hints.widget != Some(types.CustomWidget("range")), None)
  case ctx.property.number_constraints {
    Some(constraints) ->
      case grid_step(ctx.property.field_type, constraints.multiple_of) {
        Some(step) -> grid_between(constraints, step)
        None -> None
      }
    None -> None
  }
}

/// The multiples of `step` inside the schema's bounds — `None` when either
/// bound is missing or fewer than two multiples lie between them.
fn grid_between(
  constraints: types.NumberConstraints,
  step: Float,
) -> Option(RangeGrid) {
  case lower_bound(constraints), upper_bound(constraints) {
    Some(lower), Some(upper) -> {
      let lower = first_position(lower, step)
      let upper = last_position(upper, step)
      case lower <. upper {
        True -> Some(RangeGrid(lower:, upper:, step:))
        False -> None
      }
    }
    _, _ -> None
  }
}

/// The tighter of `minimum` and `exclusiveMinimum`; `None` when the schema
/// leaves the field unbounded below.
fn lower_bound(constraints: types.NumberConstraints) -> Option(Bound) {
  case constraints.minimum, constraints.exclusive_minimum {
    Some(min), Some(ex) ->
      case ex >=. min {
        True -> Some(Exclusive(ex))
        False -> Some(Inclusive(min))
      }
    Some(min), None -> Some(Inclusive(min))
    None, Some(ex) -> Some(Exclusive(ex))
    None, None -> None
  }
}

/// The tighter of `maximum` and `exclusiveMaximum`; `None` when the schema
/// leaves the field unbounded above.
fn upper_bound(constraints: types.NumberConstraints) -> Option(Bound) {
  case constraints.maximum, constraints.exclusive_maximum {
    Some(max), Some(ex) ->
      case ex <=. max {
        True -> Some(Exclusive(ex))
        False -> Some(Inclusive(max))
      }
    Some(max), None -> Some(Inclusive(max))
    None, Some(ex) -> Some(Exclusive(ex))
    None, None -> None
  }
}

/// Slider step: `multipleOf`, else 1. A non-positive `multipleOf`
/// constrains nothing (same reading as `get_number_constraints_attributes`).
/// A fractional one on an integer field has no grid to offer: stepping by it
/// from zero puts non-integers among its positions (`1.5` and `4.5` beside
/// `0`, `3`, `6` for `multipleOf: 1.5`), and an integer field rejects those.
fn grid_step(
  field_type: Option(types.FieldType),
  multiple_of: Option(Float),
) -> Option(Float) {
  case multiple_of {
    Some(multiple) if multiple >. 0.0 ->
      case field_type == Some(types.IntegerType), is_whole(multiple) {
        // Snap to the integer it means: inside `is_whole`'s tolerance a
        // multiple may still carry a fraction (1.99999999999), which the
        // thumb would then emit and the field reject.
        True, True -> Some(int.to_float(float.round(multiple)))
        True, False -> None
        False, _ -> Some(multiple)
      }
    _ -> Some(1.0)
  }
}

fn is_whole(value: Float) -> Bool {
  float.loosely_equals(
    value,
    int.to_float(float.round(value)),
    tolerating: 1.0e-8,
  )
}

/// First multiple of `step` the bound admits.
fn first_position(bound: Bound, step: Float) -> Float {
  case bound {
    Inclusive(value) -> align_lower_bound(value, step, exclusive: False)
    Exclusive(value) -> align_lower_bound(value, step, exclusive: True)
  }
}

/// Last multiple of `step` the bound admits — the mirror of
/// `align_lower_bound`. Off the grid, the bound already sits past the last
/// multiple either way; on it, only an exclusive bound has to step back.
fn last_position(bound: Bound, step: Float) -> Float {
  let value = case bound {
    Inclusive(value) -> value
    Exclusive(value) -> value
  }
  let ratio = value /. step
  let nearest = int.to_float(float.round(ratio))
  case bound, float.loosely_equals(ratio, nearest, tolerating: 1.0e-8) {
    Inclusive(_), True -> value
    Exclusive(_), True -> { nearest -. 1.0 } *. step
    _, False -> float.floor(ratio) *. step
  }
}

/// The slider for a `ui:widget: "range"` field, with its value read out
/// beside it.
///
/// A range input is never empty — left without a value, the browser parks
/// the thumb in the middle of the track — so an unset field is drawn at the
/// first position and stays unset in the model until the user moves the
/// thumb; the readout is what tells the two apart, which is why the input
/// carries it as its description. `required` is set as on any input, for
/// `[required]` CSS — it can never fail natively. The browser ignores
/// `readonly` on a range input, so a read-only field is disabled instead.
fn render_range(ctx: FieldRenderCtx, grid: RangeGrid) -> Element(FormMsg) {
  let value = field_common.extract_number_value(ctx.value)
  let drawn = case value {
    "" -> float.to_string(grid.lower)
    _ -> value
  }
  let autofocus_attrs = case ctx.hints.autofocus {
    Some(True) -> [attribute.attribute("autofocus", "")]
    _ -> []
  }
  let is_integer = ctx.property.field_type == Some(types.IntegerType)
  let readout = case value {
    "" -> "—"
    _ -> value
  }
  let readout_id = path.to_string(ctx.path) <> "-range-value"

  field_common.field_wrapper(
    ctx,
    html.div(
      [
        attribute.class("formosh-range"),
        attribute.attribute("part", "range"),
      ],
      [
        html.input(list.append(
          [
            attribute.id(path.to_string(ctx.path)),
            attribute.name(path.get_field_name(ctx.path)),
            attribute.type_("range"),
            attribute.value(drawn),
            attribute.min(float.to_string(grid.lower)),
            attribute.max(float.to_string(grid.upper)),
            attribute.step(float.to_string(grid.step)),
            attribute.class("formosh-range-input"),
            attribute.attribute("part", "range-input"),
            attribute.attribute("aria-describedby", readout_id),
            attribute.required(ctx.is_required),
            attribute.disabled(ctx.is_disabled || ctx.is_readonly),
            // Live on every move: the readout beside the thumb has to
            // track it, and a thumb has no half-typed state to protect.
            event.on_input(fn(val) {
              handle_number_input(ctx.path, val, is_integer)
            }),
          ],
          autofocus_attrs,
        )),
        html.span(
          [
            attribute.id(readout_id),
            attribute.class("formosh-range-value"),
            attribute.attribute("part", "range-value"),
          ],
          [html.text(readout)],
        ),
      ],
    ),
  )
}

/// Handle numeric input parsing and conversion to appropriate field value.
/// 
/// Parses user input and converts it to the appropriate Value type
/// (IntegerValue or NumberValue) based on the field type. Invalid input
/// is temporarily stored as StringValue for validation to handle.
/// 
/// ## Parameters
/// - `field_name`: The field name for the resulting message
/// - `value`: The raw string input from the user
/// - `is_integer`: Whether this should be parsed as integer or float
/// 
/// ## Returns
/// A FieldChanged message with the appropriate Value
/// 
/// ## Parsing Logic
/// - Empty string → NullValue
/// - Integer fields: parse as int → IntegerValue or StringValue if invalid
/// - Number fields: parse as float, fallback to int, then StringValue if invalid
fn handle_number_input(
  field_path: path.FieldPath,
  value: String,
  is_integer: Bool,
) -> FormMsg {
  case value {
    "" -> UpdateFieldPath(field_path, types.NullValue)
    str -> {
      case is_integer {
        True -> {
          case int.parse(str) {
            Ok(i) -> UpdateFieldPath(field_path, types.IntegerValue(i))
            Error(_) -> UpdateFieldPath(field_path, types.StringValue(str))
          }
        }
        False -> {
          case float.parse(str) {
            Ok(f) -> UpdateFieldPath(field_path, types.NumberValue(f))
            Error(_) -> {
              // Try parsing as integer and convert
              case int.parse(str) {
                Ok(i) ->
                  UpdateFieldPath(
                    field_path,
                    types.NumberValue(int.to_float(i)),
                  )
                Error(_) -> UpdateFieldPath(field_path, types.StringValue(str))
              }
            }
          }
        }
      }
    }
  }
}

/// Convert numeric constraints to HTML input attributes.
/// 
/// Takes numeric validation constraints from the JSON Schema and converts
/// them to appropriate HTML5 number input attributes for client-side validation.
/// 
/// ## Parameters
/// - `property`: Schema property containing numeric constraints
/// 
/// ## Returns
/// List of HTML attributes representing the numeric constraints
/// 
/// ## Generated Attributes
/// - `min`/`max`: From minimum/maximum constraints
/// - `min`/`max`: From exclusive constraints (adjusted by small epsilon)
/// - `step`: From multipleOf constraint
/// 
/// ## Exclusive Constraints
/// Since HTML doesn't support exclusive min/max directly, we adjust
/// the values by a small epsilon (0.000001) to approximate the constraint.
///
/// ## Step Base Alignment
/// HTML steps from `min` while multipleOf anchors at 0 — with a positive
/// multipleOf the rendered lower bound is raised to the smallest satisfying
/// multiple so the native stepper only produces schema-valid values.
fn get_number_constraints_attributes(
  property: types.SchemaProperty,
) -> List(attribute.Attribute(FormMsg)) {
  case property.number_constraints {
    Some(constraints) -> {
      let attrs = []

      let step_base = case constraints.multiple_of {
        Some(multiple) if multiple >. 0.0 -> Some(multiple)
        _ -> None
      }

      let attrs = case constraints.minimum {
        Some(min) -> {
          let rendered = case step_base {
            Some(multiple) -> align_lower_bound(min, multiple, exclusive: False)
            None -> min
          }
          list.append(attrs, [attribute.min(float.to_string(rendered))])
        }
        None -> attrs
      }

      let attrs = case constraints.maximum {
        Some(max) -> list.append(attrs, [attribute.max(float.to_string(max))])
        None -> attrs
      }

      // For exclusive constraints, we adjust the min/max slightly
      let attrs = case constraints.exclusive_minimum {
        Some(min) -> {
          let rendered = case step_base {
            Some(multiple) -> align_lower_bound(min, multiple, exclusive: True)
            // Use slightly higher value for HTML min attribute
            None -> min +. 0.000001
          }
          list.append(attrs, [attribute.min(float.to_string(rendered))])
        }
        None -> attrs
      }

      let attrs = case constraints.exclusive_maximum {
        Some(max) -> {
          // Use slightly lower value for HTML max attribute
          let adjusted = max -. 0.000001
          list.append(attrs, [attribute.max(float.to_string(adjusted))])
        }
        None -> attrs
      }

      let attrs = case constraints.multiple_of {
        Some(step) ->
          list.append(attrs, [attribute.step(float.to_string(step))])
        None -> attrs
      }

      attrs
    }
    None -> []
  }
}

// HTML computes stepping from the `min` attribute (the step base), while
// JSON Schema anchors multipleOf at 0 — rendering the raw bound as `min`
// makes the native stepper produce values that are never multiples
// (minimum 1 + multipleOf 2 would step 1, 3, 5…). Raise `min` to the
// smallest multiple satisfying the bound; no valid value is lost because
// values between the bound and that multiple violate multipleOf anyway.
// The integrality check shares the validator's 1e-8 tolerance.
fn align_lower_bound(
  bound: Float,
  multiple: Float,
  exclusive exclusive: Bool,
) -> Float {
  let ratio = bound /. multiple
  let nearest = int.to_float(float.round(ratio))
  case float.loosely_equals(ratio, nearest, tolerating: 1.0e-8), exclusive {
    True, False -> bound
    True, True -> { nearest +. 1.0 } *. multiple
    False, _ -> float.ceiling(ratio) *. multiple
  }
}
