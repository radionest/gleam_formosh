---
paths:
  - "src/formosh/form/**/*.gleam"
  - "src/formosh/fields/**/*.gleam"
  - "src/formosh/validation/**/*.gleam"
---

# Error rendering pipeline

```
validator (src/formosh/validation/**)
   │   produces ValidationError values per field
   ▼
model.errors : Dict(String, List(ValidationError))
   │   key = path.to_string(field_path)  (canonical, see path_format.gleam)
   │   mutated only via model.{add_error_at_path, clear_errors_at_path}
   ▼
model.touched_fields : List(FieldPath)
   │   gate: errors stay hidden until the field is touched.
   │   exception: array-level errors (minItems/maxItems/uniqueItems) always
   │   render — see docs/guides/configuration.md#error-visibility for why.
   │   set by model.mark_field_touched/2 — called from update.gleam on
   │   field change/blur and on swipe-review answer commits.
   ▼
field_dispatcher.gleam : applies the gate
   │   touched fields render all their errors; untouched fields render
   │   only those passing `error.is_array_level` (see render_visible)
   ▼
field_common.render_field_errors(errors: List(ValidationError))
   pure formatter — receives a pre-filtered error list, no gating logic
```

## Rules

- Key into `model.errors` only via `path.to_string(field_path)` — never
  hand-build the dot-notation string. Canonical format lives in
  `formosh/path_format.gleam`.
- The touched-gate lives in `field_dispatcher.gleam`, not in
  `field_common.render_field_errors`. The latter is a pure formatter that
  trusts its caller. Never call it with an unfiltered error list — gate on
  `model.is_field_touched(field_path)` (the dispatcher's array-level
  bypass is the one sanctioned exception), otherwise errors leak on
  untouched fields.
- Add/clear errors via `model.{add_error_at_path, clear_errors_at_path}`,
  not by rebuilding the Dict manually — `is_valid` is derived from dict size.
- `mark_field_touched` lives in `update.gleam`, not in field renderers —
  views are pure and must not mutate touched state.
- Error text is materialised when the `ValidationError` is built:
  `error.from_failure` renders the message through the i18n catalogue and
  renderers only format the stored string. Any locale/override change
  must therefore re-run validation — the web component's
  `LocaleChanged` / `MessagesChanged` handlers call `validate_all_fields`
  for this reason.

## Docs

- Error-visibility semantics (touch gate, array-level exception):
  `docs/guides/configuration.md`
- Error text vs locale (materialisation rule, key catalogue):
  `docs/guides/localization.md`
- What is validated vs parse-only: `docs/reference/schema-keywords.md`
