// Update functions for form MVU

import formosh/ffi/console
import formosh/ffi/image_upload as image_upload_ffi
import formosh/form/defaults
import formosh/form/json_utils
import formosh/form/model.{
  type FormModel, type FormMsg, AddArrayItemPath, ClearFieldPath, CustomSubmit,
  FileUploadError, FileUploading, FormSubmit, FormSubmitted, HttpSubmit,
  MoveArrayItemPath, NoSubmit, RemoveArrayItemPath, ResetForm,
  SelectUnionBranchPath, SubmissionError, SubmissionSuccess, UpdateFieldPath,
  ValidateForm, WidgetEvent, image_msg,
}
import formosh/form/path
import formosh/form/union_resolver
import formosh/form/widget_msg.{
  AnswerZone, ArrayField, DragCancel, DragEnd, DragMove, DragStart, ExitDone,
  ExitLeft, ExitRight, FillRemaining, ImageCompleted, ImageFailed, ImageRemoved,
  ImageRequested, ImageStarted, ImageUpload, SwipeReview,
  ToggleCollapseCompleted, ToggleHideAnswered, ToggleOption, ToggleRowExpanded,
}
import formosh/i18n
import formosh/i18n/key
import formosh/schema/conditional_resolver
import formosh/schema/properties
import formosh/schema/types.{type Value}
import formosh/schema/ui_resolver
import formosh/schema/validator
import formosh/validation/cross_validator
import formosh/validation/error
import gleam/bool
import gleam/dict
import gleam/http/response
import gleam/io
import gleam/json
import gleam/list
import gleam/option.{None, Some}
import gleam/string
import lustre/effect.{type Effect}
import rsvp

/// Main update function for the form MVU architecture.
/// 
/// This function handles all form-related messages and updates the form state
/// accordingly. It follows the standard Elm/Lustre update pattern, taking the
/// current model and a message, then returning a new model and optional effects.
/// 
/// ## Parameters
/// - `model`: The current form model state
/// - `msg`: The message representing the user action or system event
/// 
/// ## Returns
/// A tuple containing the new model state and any effects to execute
pub fn update(model: FormModel, msg: FormMsg) -> #(FormModel, Effect(FormMsg)) {
  case msg {
    // Path-based handlers — work directly against the single Value tree.
    UpdateFieldPath(field_path, value) -> {
      // Finding 3 (post-PR review, PR #88): lock in any ancestor union's
      // pre-edit inferred branch before the value changes underneath it —
      // see `model.persist_inferred_branches` doc for why this must run
      // against the CURRENT model, not the recomputed one.
      let selected = model.persist_inferred_branches(model, field_path)
      let new_values = path.set_at_path(model.values, field_path, value)
      let resolved_schema =
        model.recompute_resolved_schema(model.schema, new_values, selected)
      let reconciled_values =
        defaults.ensure_min_items(
          resolved_schema.properties,
          new_values,
          selected,
        )
      let touched_model = model.mark_field_touched(model, field_path)
      let new_model =
        model.FormModel(
          ..touched_model,
          values: reconciled_values,
          resolved_schema: resolved_schema,
          selected_branches: selected,
          is_dirty: True,
        )
      let validated_model = validate_all_fields(new_model)
      #(validated_model, effect.none())
    }

    ClearFieldPath(field_path) -> {
      // Finding 3 — see the matching comment in `UpdateFieldPath`.
      let selected = model.persist_inferred_branches(model, field_path)
      let new_values = path.remove_at_path(model.values, field_path)
      let resolved_schema =
        model.recompute_resolved_schema(model.schema, new_values, selected)
      let reconciled_values =
        defaults.ensure_min_items(
          resolved_schema.properties,
          new_values,
          selected,
        )
      let touched_model = model.mark_field_touched(model, field_path)
      let new_model =
        model.FormModel(
          ..touched_model,
          values: reconciled_values,
          resolved_schema: resolved_schema,
          selected_branches: selected,
          is_dirty: True,
          // Re-opening a zone (swipe-review undo / summary correction) cancels
          // any in-flight fly-off for that path so it can't linger in `exiting`.
          swipe_exiting: list.filter(model.swipe_exiting, fn(p) {
            p.0 != field_path
          }),
        )
      let validated_model = validate_all_fields(new_model)
      #(validated_model, effect.none())
    }

    SelectUnionBranchPath(field_path, index) ->
      case list.key_find(model.selected_branches, field_path) {
        // Finding 1(a) (post-PR review, PR #88): re-clicking the already
        // stored branch is a complete no-op — `on_click` fires even on an
        // already-checked radio, and re-dispatching the same index must not
        // re-run the destructive clear-subtree path.
        Ok(current) if current == index -> #(model, effect.none())
        Error(_) ->
          case is_currently_active_branch(model, field_path, index) {
            // Finding 1(b): no stored selection, but the requested index is
            // the one resolution is already inferring — the user is
            // confirming the branch they're on, not switching away from it.
            True -> confirm_union_branch(model, field_path, index)
            False -> switch_union_branch(model, field_path, index)
          }
        // Finding 1(c) regression guard: a stored selection that genuinely
        // differs from the requested index still runs the full switch.
        Ok(_) -> switch_union_branch(model, field_path, index)
      }

    AddArrayItemPath(field_path) -> {
      // Build the new row from the item schema so manual rows carry the
      // same field defaults as auto-created ones. The value-resolved
      // lookup also finds arrays revealed by per-row conditionals.
      let new_item = case
        model.find_resolved_property_at_path(model, field_path)
      {
        Ok(prop) ->
          case prop.items {
            Some(item_schema) -> defaults.new_array_item(item_schema)
            None -> types.ObjectValue([])
          }
        Error(_) -> types.ObjectValue([])
      }
      // The new row lands at the pre-add length: read it from model.values
      // before add_array_item_at_path appends, not from values recomputed
      // afterward — ensure_min_items below can append further rows of its
      // own to the same array, which would shift a post-hoc length reading
      // off the row the user actually created.
      let new_index = case model.get_value_at_path(model, field_path) {
        Some(types.ArrayValue(items)) -> list.length(items)
        _ -> 0
      }
      let new_row_path = list.append(field_path, [path.ArraySegment(new_index)])
      let new_values =
        path.add_array_item_at_path(model.values, field_path, new_item)
      let reconciled_values =
        defaults.ensure_min_items(
          model.resolved_schema.properties,
          new_values,
          model.selected_branches,
        )
      // A user explicitly creating a row must see it, mirroring the "add"
      // branch of ToggleRowExpanded — otherwise a row that already
      // satisfies is_completed the instant it's built (e.g. an
      // all-optional item schema with defaults) renders collapsed before
      // the user who just clicked "Add" ever sees it.
      let new_rows_expanded = case
        list.contains(model.array_rows_expanded, new_row_path)
      {
        True -> model.array_rows_expanded
        False -> [new_row_path, ..model.array_rows_expanded]
      }
      let new_model =
        model.FormModel(
          ..model,
          values: reconciled_values,
          array_rows_expanded: new_rows_expanded,
          is_dirty: True,
        )
      let validated_model = validate_all_fields(new_model)
      #(validated_model, effect.none())
    }

    RemoveArrayItemPath(field_path, index) -> {
      let new_values =
        path.remove_array_item_at_path(model.values, field_path, index)
      let new_touched =
        list.filter_map(model.touched_fields, fn(p) {
          case path.reindex_after_array_removal(p, field_path, index) {
            Some(new_p) -> Ok(new_p)
            None -> Error(Nil)
          }
        })
      let new_selected =
        list.filter_map(model.selected_branches, fn(entry) {
          case path.reindex_after_array_removal(entry.0, field_path, index) {
            Some(new_p) -> Ok(#(new_p, entry.1))
            None -> Error(Nil)
          }
        })
      let new_collapse_off =
        list.filter_map(model.array_collapse_off, fn(p) {
          case path.reindex_after_array_removal(p, field_path, index) {
            Some(new_p) -> Ok(new_p)
            None -> Error(Nil)
          }
        })
      let new_rows_expanded =
        list.filter_map(model.array_rows_expanded, fn(p) {
          case path.reindex_after_array_removal(p, field_path, index) {
            Some(new_p) -> Ok(new_p)
            None -> Error(Nil)
          }
        })
      let new_model =
        model.FormModel(
          ..model,
          values: new_values,
          touched_fields: new_touched,
          selected_branches: new_selected,
          array_collapse_off: new_collapse_off,
          array_rows_expanded: new_rows_expanded,
          is_dirty: True,
        )
      let validated_model = validate_all_fields(new_model)
      #(validated_model, effect.none())
    }

    MoveArrayItemPath(field_path, from, to) -> {
      let new_values =
        path.move_array_item_at_path(model.values, field_path, from, to)
      // No-op move (same index, out of range, or path is not an array): the
      // values are untouched, so leave touched_fields and the dirty flag alone
      // — reindexing here would desync touched paths from values.
      use <- bool.guard(new_values == model.values, #(model, effect.none()))
      let new_touched =
        list.map(model.touched_fields, fn(p) {
          path.reindex_after_array_move(p, field_path, from, to)
        })
      let new_selected =
        list.map(model.selected_branches, fn(entry) {
          #(
            path.reindex_after_array_move(entry.0, field_path, from, to),
            entry.1,
          )
        })
      let new_collapse_off =
        list.map(model.array_collapse_off, fn(p) {
          path.reindex_after_array_move(p, field_path, from, to)
        })
      let new_rows_expanded =
        list.map(model.array_rows_expanded, fn(p) {
          path.reindex_after_array_move(p, field_path, from, to)
        })
      let new_model =
        model.FormModel(
          ..model,
          values: new_values,
          touched_fields: new_touched,
          selected_branches: new_selected,
          array_collapse_off: new_collapse_off,
          array_rows_expanded: new_rows_expanded,
          is_dirty: True,
        )
      let validated_model = validate_all_fields(new_model)
      #(validated_model, effect.none())
    }

    FormSubmit -> {
      // Validate all fields before submission
      let validated_model = validate_all_fields(model)

      case model.can_submit(validated_model) {
        True -> {
          let submitting_model =
            model.FormModel(..validated_model, is_submitting: True)

          // Create submission effect
          let submit_effect = submit_form_effect(submitting_model)

          #(submitting_model, submit_effect)
        }
        False -> #(
          validated_model,
          warn_only_hidden_blocks_effect(validated_model),
        )
      }
    }

    FormSubmitted(result) -> {
      case result {
        Ok(message) -> {
          let new_model =
            model.FormModel(
              ..model,
              is_submitting: False,
              submission_result: Some(SubmissionSuccess(message)),
            )
          #(new_model, effect.none())
        }
        Error(message) -> {
          let new_model =
            model.FormModel(
              ..model,
              is_submitting: False,
              submission_result: Some(SubmissionError(message)),
            )
          #(new_model, effect.none())
        }
      }
    }

    ValidateForm -> {
      let new_model = validate_all_fields(model)
      #(new_model, effect.none())
    }

    ResetForm -> {
      // Re-validate so the gate matches a freshly initialised form: the
      // reset model starts `is_valid: True`, which would leave Submit
      // enabled on an empty form, and a click would then block silently —
      // its errors sit behind the emptied touch gate.
      let validated_model = validate_all_fields(model.reset(model))
      #(validated_model, warn_only_hidden_blocks_effect(validated_model))
    }

    WidgetEvent(ImageUpload(image_event)) ->
      handle_image_upload_event(model, image_event)

    WidgetEvent(SwipeReview(swipe_event)) ->
      handle_swipe_review_event(model, swipe_event)

    WidgetEvent(ArrayField(array_event)) ->
      handle_array_field_event(model, array_event)
  }
}

/// True when `field_path` has no stored selection and `index` is exactly
/// the branch resolution is currently inferring for it (design D8) — i.e.
/// the chooser option the user clicked was already rendered active. Used
/// by `SelectUnionBranchPath`'s finding-1(b) guard. Resolves through
/// `find_resolved_property_at_path` (not the plain, non-per-row lookup) so
/// a union nested inside an array row is handled the same as a top-level
/// one. Defensively `False` when the path doesn't resolve to a property at
/// all — falls back to the pre-existing full-switch behavior.
fn is_currently_active_branch(
  model: FormModel,
  field_path: path.FieldPath,
  index: Int,
) -> Bool {
  case model.find_resolved_property_at_path(model, field_path) {
    Ok(prop) -> {
      let value = model.get_value_at_path(model, field_path)
      union_resolver.active_branch_index(
        prop,
        value,
        field_path,
        model.selected_branches,
      )
      == index
    }
    Error(_) -> False
  }
}

/// Finding 1(b): persist the branch selection without touching values,
/// errors, or touched state — the user is confirming the branch they are
/// already on (by inference), not switching away from it. `resolved_schema`
/// is recomputed so the newly-stored selection is reflected consistently,
/// but since it was already resolving to this same branch by inference, the
/// result is materially identical.
fn confirm_union_branch(
  model: FormModel,
  field_path: path.FieldPath,
  index: Int,
) -> #(FormModel, Effect(FormMsg)) {
  let selected = list.key_set(model.selected_branches, field_path, index)
  let resolved_schema =
    model.recompute_resolved_schema(model.schema, model.values, selected)
  #(
    model.FormModel(
      ..model,
      selected_branches: selected,
      resolved_schema: resolved_schema,
    ),
    effect.none(),
  )
}

/// The pre-existing branch-switch behavior: clear the subtree so no stale
/// values/errors/touched state from the previous branch survive, recompute
/// the schema, apply the newly-active branch's defaults SCOPED to
/// `field_path` only (finding 2, post-PR review PR #88 — a whole-tree
/// defaults walk here would re-hydrate unrelated fields the user had
/// already cleared elsewhere in the form), top up minItems, mark touched,
/// and revalidate.
fn switch_union_branch(
  model: FormModel,
  field_path: path.FieldPath,
  index: Int,
) -> #(FormModel, Effect(FormMsg)) {
  let selected = list.key_set(model.selected_branches, field_path, index)
  // Clear the subtree first so the schema/defaults recompute below never
  // sees the previous branch's stale values, and reuse its result as the
  // values baseline instead of a second `path.remove_at_path` call.
  let cleared = model.clear_subtree(model, field_path)
  let resolved_schema =
    model.recompute_resolved_schema(model.schema, cleared.values, selected)
  let with_defaults =
    defaults.apply_schema_defaults_at_path(
      resolved_schema.properties,
      cleared.values,
      field_path,
    )
  let reconciled_values =
    defaults.ensure_min_items(
      resolved_schema.properties,
      with_defaults,
      selected,
    )
  let touched_model = model.mark_field_touched(cleared, field_path)
  let new_model =
    model.FormModel(
      ..touched_model,
      values: reconciled_values,
      resolved_schema: resolved_schema,
      selected_branches: selected,
      is_dirty: True,
    )
  #(validate_all_fields(new_model), effect.none())
}

/// Handle swipe-review widget events: bulk-finish, the live drag lifecycle
/// (start / move / end / cancel), a tap commit (`AnswerZone`), and the fly-off
/// completion (`ExitDone`). Drag start/move/cancel only mutate the transient
/// `swipe_drag`; an answer is committed on a tap, a release past threshold, or
/// bulk-finish — committing flies the card off (hide mode) via `commit_zone`.
fn handle_swipe_review_event(
  model: FormModel,
  event: widget_msg.SwipeReviewEvent,
) -> #(FormModel, Effect(FormMsg)) {
  case event {
    FillRemaining(paths, code) -> #(
      apply_answers(model, list.map(paths, fn(p) { #(p, code) })),
      effect.none(),
    )

    DragStart(path, start_x, pos_code, neg_code, threshold) -> {
      let drag =
        model.SwipeDrag(path, start_x, 0.0, pos_code, neg_code, threshold)
      #(model.FormModel(..model, swipe_drag: Some(drag)), effect.none())
    }

    DragMove(x) ->
      case model.swipe_drag {
        Some(d) -> #(
          model.FormModel(
            ..model,
            swipe_drag: Some(model.SwipeDrag(..d, dx: x -. d.start_x)),
          ),
          effect.none(),
        )
        None -> #(model, effect.none())
      }

    DragEnd ->
      case model.swipe_drag {
        Some(d) -> {
          let cleared = model.FormModel(..model, swipe_drag: None)
          case d.dx >=. d.threshold, d.dx <=. 0.0 -. d.threshold {
            True, _ -> commit_zone(model, d.path, d.pos_code, ExitRight)
            _, True -> commit_zone(model, d.path, d.neg_code, ExitLeft)
            _, _ -> #(cleared, effect.none())
          }
        }
        None -> #(model, effect.none())
      }

    DragCancel -> #(model.FormModel(..model, swipe_drag: None), effect.none())

    ToggleHideAnswered -> #(
      model.FormModel(
        ..model,
        swipe_hide_answered: !model.swipe_hide_answered,
        swipe_exiting: [],
      ),
      effect.none(),
    )

    AnswerZone(field_path, code, dir) ->
      commit_zone(model, field_path, code, dir)

    ExitDone(field_path) -> #(
      model.FormModel(
        ..model,
        swipe_exiting: list.filter(model.swipe_exiting, fn(p) {
          p.0 != field_path
        }),
      ),
      effect.none(),
    )
  }
}

/// The collapse toggles are view state only: no revalidation, no
/// `resolved_schema` recompute, no `ensure_min_items` — they never touch
/// `values`. `ToggleOption` does, so it forwards to `UpdateFieldPath` /
/// `ClearFieldPath`, which run all of that.
fn handle_array_field_event(
  model: FormModel,
  event: widget_msg.ArrayFieldEvent,
) -> #(FormModel, Effect(FormMsg)) {
  case event {
    ToggleCollapseCompleted(array_path) ->
      case list.contains(model.array_collapse_off, array_path) {
        // Switching collapsing back on discards every user expansion under
        // this array, so "collapse all" is a real action.
        True -> #(
          model.FormModel(
            ..model,
            array_collapse_off: list.filter(model.array_collapse_off, fn(p) {
              p != array_path
            }),
            array_rows_expanded: list.filter(model.array_rows_expanded, fn(p) {
              !path.is_prefix_of(array_path, p)
            }),
          ),
          effect.none(),
        )
        False -> #(
          model.FormModel(..model, array_collapse_off: [
            array_path,
            ..model.array_collapse_off
          ]),
          effect.none(),
        )
      }

    ToggleRowExpanded(row_path) ->
      case list.contains(model.array_rows_expanded, row_path) {
        True -> #(
          model.FormModel(
            ..model,
            array_rows_expanded: list.filter(model.array_rows_expanded, fn(p) {
              p != row_path
            }),
          ),
          effect.none(),
        )
        False -> #(
          model.FormModel(..model, array_rows_expanded: [
            row_path,
            ..model.array_rows_expanded
          ]),
          effect.none(),
        )
      }

    // Resolved against the current values and schema, not the view that
    // dispatched it: two clicks inside one render frame share a stale view
    // (#137) — which also predates any maxItems disabling, so the cap is
    // re-checked here. A value that is not an option is ignored.
    ToggleOption(field_path, clicked) -> {
      let property = model.find_resolved_property_at_path(model, field_path)
      let options = case property {
        Ok(types.SchemaProperty(items: Some(item), ..)) ->
          list.map(types.options(item), fn(opt) { opt.0 })
        _ -> []
      }
      let selected =
        model.selected_options(
          options,
          model.get_value_at_path(model, field_path),
        )
      case
        property,
        list.find(options, conditional_resolver.compare_values(_, clicked))
      {
        Ok(prop), Ok(target) -> {
          let checking = !list.contains(selected, target)
          use <- bool.guard(checking && model.at_max_items(prop, selected), #(
            model,
            effect.none(),
          ))
          let next =
            list.filter(options, fn(opt) {
              list.contains(selected, opt) != { opt == target }
            })
          case next {
            [] -> update(model, ClearFieldPath(field_path))
            _ ->
              update(model, UpdateFieldPath(field_path, types.ArrayValue(next)))
          }
        }
        _, _ -> #(model, effect.none())
      }
    }
  }
}

/// Set each `#(path, code)` zone answer, re-resolve unions and conditionals,
/// mark the paths touched, and re-validate — the shared commit path for
/// bulk-finish and a past-threshold swipe release.
fn apply_answers(
  model: FormModel,
  answers: List(#(path.FieldPath, String)),
) -> FormModel {
  let new_values =
    list.fold(answers, model.values, fn(acc, pair) {
      path.set_at_path(acc, pair.0, types.StringValue(pair.1))
    })
  let resolved_schema =
    model.recompute_resolved_schema(
      model.schema,
      new_values,
      model.selected_branches,
    )
  let reconciled_values =
    defaults.ensure_min_items(
      resolved_schema.properties,
      new_values,
      model.selected_branches,
    )
  let touched_model =
    list.fold(answers, model, fn(m, pair) {
      model.mark_field_touched(m, pair.0)
    })
  let new_model =
    model.FormModel(
      ..touched_model,
      values: reconciled_values,
      resolved_schema: resolved_schema,
      is_dirty: True,
    )
  validate_all_fields(new_model)
}

/// Commit a single zone answer (shared by tap `AnswerZone` and a past-threshold
/// swipe release) and, in hide-answered mode only, mark the card as exiting so
/// the renderer keeps it on-screen flying off until its `transitionend`.
fn commit_zone(
  model: FormModel,
  field_path: path.FieldPath,
  code: String,
  dir: widget_msg.ExitDir,
) -> #(FormModel, Effect(FormMsg)) {
  let committed = apply_answers(model, [#(field_path, code)])
  let exiting = case model.swipe_hide_answered {
    True -> list.key_set(committed.swipe_exiting, field_path, dir)
    False -> committed.swipe_exiting
  }
  #(
    model.FormModel(..committed, swipe_drag: None, swipe_exiting: exiting),
    effect.none(),
  )
}

/// Handle the image-upload widget lifecycle events.
fn handle_image_upload_event(
  model: FormModel,
  event: widget_msg.ImageUploadEvent,
) -> #(FormModel, Effect(FormMsg)) {
  case event {
    ImageRequested(field_path) -> {
      let upload_effect = create_upload_effect(model, field_path)
      #(model, upload_effect)
    }

    ImageStarted(field_path, temp_id, preview_url) -> {
      let path_key = path.to_string(field_path)
      let current =
        dict.get(model.upload_states, path_key)
        |> option.from_result()
        |> option.unwrap([])
      let new_states =
        dict.insert(
          model.upload_states,
          path_key,
          list.append(current, [FileUploading(temp_id, preview_url)]),
        )
      #(model.FormModel(..model, upload_states: new_states), effect.none())
    }

    ImageCompleted(field_path, temp_id, server_url) -> {
      // Remove from upload_states
      let path_key = path.to_string(field_path)
      let new_states =
        remove_upload_state(model.upload_states, path_key, temp_id)

      // Revoke the blob preview URL
      let preview_url = get_preview_url(model.upload_states, path_key, temp_id)
      let _ = case preview_url {
        Some(url) -> image_upload_ffi.revoke_object_url(url)
        None -> Nil
      }

      // Append server_url to the array value
      let current_array = case path.get_at_path(model.values, field_path) {
        Some(types.ArrayValue(items)) -> items
        _ -> []
      }
      let updated_array =
        list.append(current_array, [types.StringValue(server_url)])
      let new_values =
        path.set_at_path(
          model.values,
          field_path,
          types.ArrayValue(updated_array),
        )

      let new_model =
        model.FormModel(
          ..model,
          values: new_values,
          upload_states: new_states,
          is_dirty: True,
        )
      let validated_model = validate_all_fields(new_model)
      #(validated_model, effect.none())
    }

    ImageFailed(field_path, temp_id, error) -> {
      let path_key = path.to_string(field_path)

      // Revoke the blob preview URL if it exists
      let preview_url = get_preview_url(model.upload_states, path_key, temp_id)
      let _ = case preview_url {
        Some(url) -> image_upload_ffi.revoke_object_url(url)
        None -> Nil
      }

      // Replace FileUploading with FileUploadError
      let current =
        dict.get(model.upload_states, path_key)
        |> option.from_result()
        |> option.unwrap([])
      let updated =
        list.map(current, fn(state) {
          case state {
            FileUploading(id, _) if id == temp_id ->
              FileUploadError(temp_id, error)
            other -> other
          }
        })
      let new_states = dict.insert(model.upload_states, path_key, updated)
      #(model.FormModel(..model, upload_states: new_states), effect.none())
    }

    ImageRemoved(field_path, server_url) -> {
      // Remove URL from array value
      let current_array = case path.get_at_path(model.values, field_path) {
        Some(types.ArrayValue(items)) -> items
        _ -> []
      }
      let updated_array =
        list.filter(current_array, fn(item) {
          item != types.StringValue(server_url)
        })
      let new_values =
        path.set_at_path(
          model.values,
          field_path,
          types.ArrayValue(updated_array),
        )

      // Send DELETE request via FFI
      let delete_effect = case model.upload_base_url {
        Some(base_url) -> {
          let filename = extract_filename(server_url)
          effect.from(fn(_dispatch) {
            image_upload_ffi.delete_file(base_url, filename)
          })
        }
        None -> effect.none()
      }

      let new_model =
        model.FormModel(..model, values: new_values, is_dirty: True)
      let validated_model = validate_all_fields(new_model)
      #(validated_model, delete_effect)
    }
  }
}

/// Validate a single field against its schema definition.
/// 
/// This function looks up the field's schema property and runs validation
/// against the current field value, updating the model with any errors found.
/// 
/// ## Parameters
/// - `model`: The current form model
/// - `field_name`: The name of the field to validate
/// 
/// ## Returns
/// A new FormModel with updated validation errors for the field
fn validate_field(model: FormModel, field_name: String) -> FormModel {
  case properties.get(model.resolved_schema.properties, field_name) {
    Some(property) -> {
      let field_path = path.from_field_name(field_name)
      let value = model.get_value_at_path(model, field_path)
      let hints = ui_resolver.resolve_hints(model.ui_schema, field_path)
      let errors =
        validator.validate_field(
          field_path,
          value,
          property,
          model.is_required_at_path(model, field_path),
          hints.widget,
          model.messages,
        )

      case errors {
        [] -> model.clear_errors_at_path(model, field_path)
        _ -> {
          list.fold(
            errors,
            model.clear_errors_at_path(model, field_path),
            fn(acc, error) { model.add_error_at_path(acc, field_path, error) },
          )
        }
      }
    }
    None -> model
  }
}

/// Validate all fields in the form against their schema definitions.
///
/// Runs validation in three passes:
///   1. Top-level fields against `resolved_schema.properties`.
///   2. For every top-level field, recursively validate nested object/array
///      structures via `validator.validate_nested`. Item-level conditionals
///      (`if/then/else`, `allOf`) are re-evaluated per row/per object.
///   3. If a cross-field custom validator is configured, run it against the
///      now-fully-populated model and merge its errors via
///      `add_error_at_path`. This is where rules like "sum ≤ total" or
///      "endDate > startDate" plug in.
///
/// Errors for nested fields are keyed under a path-style name matching
/// `path.to_string` (`<parent>.[<index>].<field>` for array items,
/// `<parent>.<field>` for object properties) so they don't collide with
/// top-level keys.
///
/// ## Parameters
/// - `model`: The current form model
///
/// ## Returns
/// A new FormModel with validation errors for all invalid fields
pub fn validate_all_fields(model: FormModel) -> FormModel {
  let after_top =
    model.resolved_schema.properties
    |> list.map(fn(entry) { entry.0 })
    |> list.fold(model.clear_all_errors(model), validate_field)

  let after_nested =
    list.fold(after_top.resolved_schema.properties, after_top, fn(acc, entry) {
      let #(field_name, property) = entry
      let field_path = path.from_field_name(field_name)
      let field_value = path.get_at_path(acc.values, field_path)
      let nested_errors =
        validator.validate_nested(
          field_path,
          property,
          field_value,
          acc.selected_branches,
          model.messages,
        )
      list.fold(nested_errors, acc, fn(m, err) {
        model.add_error_at_path(m, err.field, err)
      })
    })

  case after_nested.validator, after_nested.touched_fields {
    None, _ -> after_nested
    // Skip the custom validator until the user has touched something. This
    // prevents pre-touch errors from invisibly blocking submit (UI hides
    // them via touched-gate, but `is_valid` already flipped to False).
    Some(_), [] -> after_nested
    Some(v), _ -> {
      let cross_errors =
        cross_validator.run(v, after_nested, serialize_values)
        |> list.filter(filter_cross_error(_, after_nested))
      list.fold(cross_errors, after_nested, fn(m, err) {
        model.add_error_at_path(m, err.field, err)
      })
    }
  }
}

/// Filter pass for a single cross-validator error.
///
/// Drops:
///   - empty paths (would land under key "" and silently block submit)
///   - paths that don't resolve to any field in the resolved schema (typos,
///     ghost errors that the UI can never render)
///   - paths where the schema already produced an error (avoid stacking
///     "required" + "sum exceeds" on the same field — schema error wins
///     until the user fixes it)
fn filter_cross_error(err: error.ValidationError, m: FormModel) -> Bool {
  case err.field {
    [] -> False
    _ ->
      // The resolved lookup, not the raw-template one: a conditional- or
      // union-revealed row path is only findable against the row's actual
      // values, and dropping it would silently lift a submit-blocking error
      // the row visibly renders (#98).
      case model.find_resolved_property_at_path(m, err.field) {
        Error(_) -> {
          io.println_error(
            "formosh: dropping validator error for unknown path: "
            <> path.to_string(err.field),
          )
          False
        }
        Ok(_) -> !model.has_errors_at_path(m, err.field)
      }
  }
}

/// Serialise a form model's values to a JSON string for FFI consumption.
fn serialize_values(m: FormModel) -> String {
  m.values
  |> json_utils.value_to_json
  |> json.to_string
}

/// Diagnostic effect for the strict submit gate: when the only blocking
/// errors are on UI-suppressed paths, the user sees a disabled submit
/// button with no associated message anywhere on the page. Emit a single
/// `console.warn` listing the offending paths so the developer can locate
/// the schema bug (typically a hidden / readOnly-suppressed field that is
/// `required` but has no `default` and no programmatic value).
///
/// Called from three sites. The primary one is `component`'s form
/// (re)initialisation: the submit button is rendered `disabled` whenever
/// `!can_submit`, so a hidden-only block disables it from the first render
/// and `FormSubmit` is never dispatched. The warn therefore has to fire when
/// the blocked state is *entered* (init / re-init), not on a click that can
/// never happen. `ResetForm` re-validates the reset model into that same
/// disabled-button state and emits it for the same reason. It is also emitted
/// from the `FormSubmit` handler for headless embeddings that dispatch
/// `FormSubmit` directly against `model.init` (no disabled-button gate in
/// front of it).
///
/// Fires only when `is_valid_for_submit` holds (every visible error clear)
/// and the hidden-error slice is non-empty, so a `default` that satisfies
/// the required field — applied before `validate_all_fields` — keeps the
/// warn silent on the happy path.
///
/// Polymorphic in the message type (`Effect(a)`): the effect never
/// dispatches, so it slots into both the component's `Effect(Msg)` and the
/// form's `Effect(FormMsg)`. Wrapping `console.warn` in an `Effect` keeps the
/// update function pure. The visibility walker runs at most once — its result
/// is shared between the permissive-gate check and the hidden-error slice via
/// the `_with` model helpers.
pub fn warn_only_hidden_blocks_effect(model: FormModel) -> Effect(a) {
  let invisible = model.invisible_paths(model)
  case model.is_valid_for_submit_with(model, invisible) {
    False -> effect.none()
    True -> {
      let hidden = model.hidden_errors_with(model, invisible)
      case dict.is_empty(hidden) {
        True -> effect.none()
        False -> {
          let message = format_hidden_errors_warning(hidden)
          effect.from(fn(_dispatch) { console.warn(message) })
        }
      }
    }
  }
}

fn format_hidden_errors_warning(
  hidden: dict.Dict(String, List(error.ValidationError)),
) -> String {
  let lines =
    hidden
    |> dict.to_list
    |> list.flat_map(fn(entry) {
      let #(path_key, errors) = entry
      list.map(errors, fn(err) { "  - " <> path_key <> ": " <> err.message })
    })
  "[formosh] Submit blocked by errors on UI-suppressed fields:\n"
  <> string.join(lines, "\n")
  <> "\nThese paths are hidden (`ui:widget: \"hidden\"`) or"
  <> " readOnly with `show_readonly_fields: false`. Supply a JSON Schema"
  <> " `default`, set the value programmatically, or drop `required`."
}

/// Create an effect for form submission.
/// 
/// This function creates an effect that simulates form submission.
/// In a real application, this would typically make an HTTP request
/// to submit the form data to a server.
/// 
/// ## Parameters
/// - `_model`: The form model (currently unused but available for real implementations)
/// 
/// ## Returns
/// An Effect that will dispatch a FormSubmitted message with the result
/// 
/// ## Note
/// This is currently a simulation that always succeeds. In a real application,
/// you would:
/// 1. Serialize the form data
/// 2. Make an HTTP request
/// 3. Handle success/error responses
/// 4. Dispatch appropriate FormSubmitted messages
fn submit_form_effect(model: FormModel) -> Effect(FormMsg) {
  case model.submit_config {
    Some(HttpSubmit(url, method, _headers)) -> {
      // Convert form values to JSON, writing `null` for empty nullable
      // fields (schema-aware — walks nested objects and array rows) before
      // serializing.
      let json_data =
        values_to_json(defaults.inject_nullable_nulls(
          model.resolved_schema.properties,
          model.get_resolved_values(model),
          model.selected_branches,
        ))
      // Make HTTP request based on method
      case method {
        "POST" ->
          rsvp.post(
            url,
            json_data,
            rsvp.expect_any_response(fn(resp) {
              handle_http_response(resp, model.messages)
            }),
          )
        "PUT" ->
          rsvp.put(
            url,
            json_data,
            rsvp.expect_any_response(fn(resp) {
              handle_http_response(resp, model.messages)
            }),
          )
        "PATCH" ->
          rsvp.patch(
            url,
            json_data,
            rsvp.expect_any_response(fn(resp) {
              handle_http_response(resp, model.messages)
            }),
          )
        "GET" ->
          // For GET, we would need to add query params - not implemented yet
          effect.from(fn(dispatch) {
            dispatch(
              FormSubmitted(
                Error(i18n.t(model.messages, key.SubmitGetNotSupported)),
              ),
            )
            Nil
          })
        _ ->
          effect.from(fn(dispatch) {
            dispatch(
              FormSubmitted(
                Error(
                  i18n.tf(model.messages, key.SubmitUnsupportedMethod, [
                    #("method", method),
                  ]),
                ),
              ),
            )
            Nil
          })
      }
    }

    Some(CustomSubmit(handler)) -> {
      // Use custom handler function
      effect.from(fn(dispatch) {
        case handler(model) {
          Ok(message) -> dispatch(FormSubmitted(Ok(message)))
          Error(error) -> dispatch(FormSubmitted(Error(error)))
        }
        Nil
      })
    }

    Some(NoSubmit) | None -> {
      // No submission configured - just mark as successful
      effect.from(fn(dispatch) {
        dispatch(FormSubmitted(Ok(i18n.t(model.messages, key.SubmitValidated))))
        Nil
      })
    }
  }
}

/// Handle HTTP response from form submission.
fn handle_http_response(
  result: Result(response.Response(String), rsvp.Error),
  messages: i18n.Messages,
) -> FormMsg {
  case result {
    Ok(resp) -> {
      // Check status code for success
      case resp.status >= 200 && resp.status < 300 {
        True -> FormSubmitted(Ok(resp.body))
        False ->
          FormSubmitted(
            Error(
              i18n.tf(messages, key.SubmitServerError, [
                #("body", resp.body),
              ]),
            ),
          )
      }
    }
    Error(error) -> {
      let error_message = case error {
        rsvp.NetworkError -> i18n.t(messages, key.SubmitNetworkError)
        rsvp.HttpError(resp) ->
          i18n.tf(messages, key.SubmitHttpError, [#("body", resp.body)])
        rsvp.BadUrl(url) ->
          i18n.tf(messages, key.SubmitInvalidUrl, [#("url", url)])
        rsvp.JsonError(_) -> i18n.t(messages, key.SubmitInvalidResponse)
        rsvp.BadBody -> i18n.t(messages, key.SubmitBadBody)
        rsvp.UnhandledResponse(resp) ->
          i18n.tf(messages, key.SubmitUnexpectedResponse, [
            #("body", resp.body),
          ])
      }
      FormSubmitted(Error(error_message))
    }
  }
}

/// Map an upload FFI error code to user-facing text from the catalogue.
///
/// The JS FFI reports `tooLarge` / `failed` / `missingUrl` / `other` codes
/// with a details list; formatting happens here, never in JS. `other` and
/// unknown codes pass their first detail (the raw error message) through
/// verbatim; a missing detail renders as `""` — the formatter is total.
pub fn format_upload_error(
  catalogue: i18n.Messages,
  code: String,
  details: List(String),
) -> String {
  case code {
    "tooLarge" ->
      i18n.tf(catalogue, key.UploadTooLarge, [
        #("size", detail_at(details, 0)),
        #("max", detail_at(details, 1)),
      ])
    "failed" ->
      i18n.tf(catalogue, key.UploadFailed, [
        #("status", detail_at(details, 0)),
      ])
    "missingUrl" -> i18n.t(catalogue, key.UploadMissingUrl)
    _ -> detail_at(details, 0)
  }
}

/// The `index`th detail, or `""` when the list is shorter.
fn detail_at(details: List(String), index: Int) -> String {
  case list.drop(details, index) {
    [detail, ..] -> detail
    [] -> ""
  }
}

/// Create an effect that opens the file picker and dispatches upload lifecycle messages.
fn create_upload_effect(
  model: FormModel,
  field_path: path.FieldPath,
) -> Effect(FormMsg) {
  case model.upload_base_url {
    None -> effect.none()
    Some(upload_url) -> {
      let config = case model.find_property_at_path(model, field_path) {
        Ok(_) ->
          ui_resolver.resolve_hints(model.ui_schema, field_path).upload_config
        Error(_) -> None
      }
      let accept = case config {
        Some(c) -> c.accept
        None -> "image/*"
      }
      let max_file_size = case config {
        Some(types.UploadConfig(_, Some(size))) -> size
        _ -> 0
      }
      effect.from(fn(dispatch) {
        image_upload_ffi.open_file_picker(
          accept,
          max_file_size,
          upload_url,
          fn(temp_id, preview_url) {
            dispatch(image_msg(ImageStarted(field_path, temp_id, preview_url)))
            Nil
          },
          fn(temp_id, server_url) {
            dispatch(image_msg(ImageCompleted(field_path, temp_id, server_url)))
            Nil
          },
          fn(temp_id, code, details) {
            dispatch(
              image_msg(ImageFailed(
                field_path,
                temp_id,
                format_upload_error(model.messages, code, details),
              )),
            )
            Nil
          },
        )
      })
    }
  }
}

/// Remove an upload state entry by temp_id.
fn remove_upload_state(
  states: dict.Dict(String, List(model.FileUploadState)),
  path_key: String,
  temp_id: String,
) -> dict.Dict(String, List(model.FileUploadState)) {
  case dict.get(states, path_key) {
    Ok(current) -> {
      let filtered =
        list.filter(current, fn(state) {
          case state {
            FileUploading(id, _) | FileUploadError(id, _) -> id != temp_id
          }
        })
      dict.insert(states, path_key, filtered)
    }
    Error(_) -> states
  }
}

/// Get the preview URL for a given temp_id from upload states.
fn get_preview_url(
  states: dict.Dict(String, List(model.FileUploadState)),
  path_key: String,
  temp_id: String,
) -> option.Option(String) {
  case dict.get(states, path_key) {
    Ok(current) ->
      list.find_map(current, fn(state) {
        case state {
          FileUploading(id, url) if id == temp_id -> Ok(url)
          _ -> Error(Nil)
        }
      })
      |> option.from_result()
    Error(_) -> None
  }
}

/// Extract filename from a URL path (last segment after "/").
fn extract_filename(url: String) -> String {
  url
  |> string.split("/")
  |> list.last()
  |> option.from_result()
  |> option.unwrap(url)
}

/// Convert the form values tree to JSON.
fn values_to_json(values: Value) -> json.Json {
  json_utils.value_to_json(values)
}
