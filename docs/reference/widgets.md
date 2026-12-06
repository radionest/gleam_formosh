---
type: reference
title: "Widget Selection"
description: "How Formosh picks a concrete widget (text, textarea, radio, select, table, swipe-review...) for a given schema node, and how to override it."
---

# Widget Selection

Formosh does not ask you to declare a widget per field. It picks one
automatically from the schema node's `type`, `enum` / `oneOf`, `format`,
and constraints. This page documents the decision tree and the
`ui:widget` override.

> **Source of truth.** The dispatcher is `render_widget` in
> `src/formosh/fields/field_dispatcher.gleam`; per-type logic is in
> `src/formosh/fields/string_field.gleam` and siblings. `ui:widget` is
> resolved into the `RenderHints` record in
> `src/formosh/schema/ui_resolver.gleam`.

## Selection priority

Hidden fields are filtered out *before* the dispatcher runs (the
suppression walker in `form/visibility` — the field still validates and
gates submit). For everything visible, `render_widget` decides:

```mermaid
flowchart TD
    F["visible field"] --> U{"any_of has<br/>2+ members?"}
    U -- "yes" --> UC["union chooser<br/>(radio ≤5 / select >5)<br/>+ active branch's own widget"]
    U -- "no" --> W{"hints.widget"}
    W -- "ImageUploadWidget" --> IU["image upload"]
    W -- "SwipeReviewWidget" --> SR["swipe-review"]
    W -- "CustomWidget / none" --> T{"field_type"}
    T -- "StringType" --> S["string field renderer<br/>(reads CustomWidget names)"]
    T -- "NumberType / IntegerType" --> NO{"enum_values / oneOf<br/>const+title options?"}
    NO -- "yes" --> EN
    NO -- "no" --> RG{"ui:widget range,<br/>both bounds, 2+ positions?"}
    RG -- "yes" --> RANGE["slider (native range input)"]
    RG -- "no" --> NUM["number input (step from multipleOf)"]
    T -- "BooleanType" --> B["Yes/No radio group"]
    T -- "ArrayType" --> AU{"uniqueItems + scalar items<br/>with enum / oneOf options?"}
    AU -- "yes" --> CB["checkbox group"]
    AU -- "no" --> A["add/remove list container"]
    T -- "ObjectType" --> O["nested fieldset"]
    T -- "none" --> E{"enum_values / one_of?"}
    E -- "yes" --> EN["enum (radio or select)"]
    E -- "no" --> NONE["element.none()"]
```

Five consequences of this order:

- A 2+-member `any_of` **wins over everything else**, including
  `ImageUploadWidget` / `SwipeReviewWidget` hints on the same node — the
  `any_of` check runs before `hints.widget` is even inspected. See
  [Union chooser](#union-chooser-anyof-2-branches) below.
- `ImageUploadWidget` and `SwipeReviewWidget` overrides **always win** over
  the type-derived widget.
- `CustomWidget` names do **not** short-circuit dispatch — they ride along
  into the type-based renderer. The **string** renderer reads all of
  `"textarea"`, `"select"`, `"radio"`, `"password"` and the **number**
  renderer reads `"range"`; the enum widget reads `"select"` / `"radio"` on
  any field type, `oneOf` included. `ui:widget: "textarea"` on a number
  field is silently ignored.
- If a property has no `type` but does have `enum` / `oneOf`, it still
  renders as the enum widget, radio or select (the fallback branch is how
  typeless enums work).
- A `number` / `integer` field with `enum` or `oneOf` const+title options
  renders the same radio/select enum widget; a bare `const` (one allowed
  value, nothing to choose) keeps the number input. Every enum widget stores
  the option's typed const (`1`, not `"1"`); picking the select's
  placeholder removes the key from the values, so the field submits as
  absent.

## String field rendering

Strings have the richest sub-decision, because `format`, `enum`, `oneOf`,
and `maxLength` all compete. From `string_field.render` →
`render_string_or_enum`:

```mermaid
flowchart TD
    S["string field"] --> OO{"oneOf with<br/>const+title options?"}
    OO -- "yes" --> OOW["oneOf radio group (≤5)<br/>or oneOf select (>5);<br/>ui:widget select / radio forces one"]
    OO -- "no" --> UW{"ui:widget?"}
    UW -- "textarea" --> TA["textarea"]
    UW -- "select" --> SEL["enum as select<br/>(forces dropdown even for ≤5)"]
    UW -- "radio" --> RAD["enum as radio<br/>(forces radios even for >5)"]
    UW -- "password" --> PW["password input<br/>(type=password; wins over format<br/>and skips the maxLength textarea check)"]
    UW -- "none" --> EV{"enum_values present?"}
    EV -- "yes, ≤5 options" --> R5["radio group"]
    EV -- "yes, >5 options" --> S5["select dropdown"]
    EV -- "no" --> PWF{"format is<br/>password?"}
    PWF -- "yes" --> PW2["password input<br/>(skips the maxLength textarea check)"]
    PWF -- "no" --> ML{"maxLength > 100?"}
    ML -- "yes" --> TA2["textarea"]
    ML -- "no" --> TXT["text input<br/>(type from format, see below)"]
```

### HTML input type from `format`

When a string renders as a plain `<input>`, its `type` attribute comes from
`StringFormat` (`string_field.get_input_type`):

| `format` | `<input type=...>` |
|----------|---------------------|
| `email` | `email` |
| `url` or `uri` | `url` |
| `date` | `date` — native picker |
| `time` | `time` — native picker |
| `password` | `password` — masked |
| `date-time` | `text` — **deliberately not wired**, see below |
| `uuid`, custom, none | `text` |

The typed inputs are what get you the mobile-optimised keyboard and, for
`date` / `time`, the browser's native picker. `password` only masks the
on-screen input — see [UiSchema § Password
masking](ui-schema.md#password-masking) for why that isn't a security
boundary.

`format: "date-time"` stays a text input on purpose. RFC 3339 `date-time`
requires a UTC offset (e.g. `2024-03-15T09:30:00Z`); HTML `datetime-local`
forbids one. A browser given a non-conforming value renders the input
**blank** rather than raising, so wiring it would silently empty the field
for every backend that emits correct RFC 3339 — which is most of them.
`DateTimeFormat` and its `get_input_type` mapping therefore remain
unreachable from a parsed schema. See `ROADMAP.md`.

> **Data contract.** `<input type="date">` accepts only `YYYY-MM-DD` and
> `<input type="time">` only `HH:mm[:ss[.SSS]]` (seconds and fractional
> seconds are both optional). A value outside that shape renders as an
> empty input with no console error. If your backend sends a
> full timestamp for a `format: "date"` field, normalise it before passing
> it as `initial-values`.
>
> **On a required field the value is silently dropped.**
> `input_attributes` (`field_common.gleam`) sets `required` on every input
> regardless of format, so an empty `<input type="date" required>` — which
> is what you get here — is what the user sees, while formosh's validator
> still reads the original non-conforming string from `model.values`,
> considers the field satisfied, and leaves **Submit enabled**. Submitting
> sends the unnormalised value the user never saw and had no way to
> correct. Remedy: normalise to `YYYY-MM-DD` (`time`:
> `HH:mm[:ss[.SSS]]`) before passing the value as `initial-values`.
>
> The browser does not intervene: the `<form>` carries `novalidate`
> (`form/view.gleam`), so formosh's verdict is the only one that gates
> submission. Before that attribute existed, this case also tripped native
> constraint validation and the submit was refused with nothing on screen
> to explain it.

**String-constraint attributes still apply, even though HTML ignores them
on `date`/`time`.** `get_string_constraints_attributes`
(`string_field.gleam`) emits `minlength` / `maxlength` / `pattern`
unconditionally — but the `date` and `time` input types ignore all three
per the HTML spec. Nothing is blocked by this: the form sets `novalidate`,
so no input type gates submission natively. What a `pattern`-constrained
`format: "date"` field loses against `type="text"` is the browser's own
inline signal — it never matches `:invalid` on that constraint, and
`checkValidity()` reports it satisfied. Formosh's validator still enforces
all three (see
[Schema Keywords](schema-keywords.md#string-constraints)), so nothing goes
unvalidated — only the native echo of it.

#### Known limitation when editing a typed date

Clearing a single segment of an already-typed date (e.g. the day, to fix a
typo) can silently stop the field from accepting further digits, leaving
it empty with no visible cause. Typing a date from scratch, and clearing
the field entirely, both work fine — only an in-place edit of one segment
triggers it.

This is inherent to the controlled-input pattern, not a Formosh bug:
verified against a bare, framework-free `<input type="date">` with no
library involved. After a segment is cleared, the composed value is
momentarily `""`; writing that `""` back into the element — which a
controlled input does on every render — resets the browser's internal
per-segment edit state, so the next keystrokes are silently dropped.
Formosh's `input_attributes` (`field_common.gleam:196-216`) sets
`attribute.value(value)` on every render like any other controlled field,
so it inherits the same behavior.

**Workaround:** clear the whole field and retype it, rather than editing a
single segment in place.

## Number fields

A single number input — unless the field has `enum` or `oneOf` const+title
options, which render the enum widget (see above), or asks for
`ui:widget: "range"` with both bounds
([slider](#slider-uiwidget-range), below). If `multipleOf` is set,
it becomes the input `step` attribute (with the tolerant `1e-8` comparison
applied during validation —
see [Schema Keywords](schema-keywords.md#number-constraints)). `minimum` /
`maximum` / `exclusiveMinimum` / `exclusiveMaximum` are also projected onto
the input as `min` / `max` attributes (`get_number_constraints_attributes`
in `number_field.gleam`: exclusive bounds are epsilon-adjusted by
`±0.000001`, and with `multipleOf` the lower bound is raised to the nearest
satisfying multiple so the native stepper only produces schema-valid
values). Authoritative validation still runs in the update loop, not in
the browser.

### Slider (`ui:widget: "range"`)

`"range"` on a `number` / `integer` field renders a native
`<input type="range">` with the current value read out beside it. An enum
field keeps its radio or select — options win. A slider only shows
positions the schema admits, which takes more than the hint:

- **Both bounds.** `minimum` and `maximum`, inclusive or exclusive. A field
  missing either keeps the number input — the hint is silently ignored, no
  native 0–100 default is assumed. Where an inclusive and an exclusive
  bound are both present, the tighter one counts.
- **Step.** `multipleOf`, else 1 — anchored at 0 like `multipleOf` itself,
  so a slider without `multipleOf` moves in whole numbers whatever the
  type: to let fractions in, set `multipleOf`. An integer field with a
  fractional `multipleOf` keeps the number input: stepping by it would put
  non-integers among the positions (`1.5`, `4.5` beside `0`, `3`, `6` for
  `multipleOf: 1.5`).
- **Bounds round inward.** The thumb's first position is the first multiple
  of the step that satisfies the lower bound, its last the last multiple
  that satisfies the upper one. `{integer, exclusiveMinimum: 0,
  exclusiveMaximum: 5}` slides over 1–4, `{integer, minimum: 1.5, maximum:
  4.5}` over 2–4, `{number, minimum: 1, maximum: 9, multipleOf: 2}` over
  2–8. Fewer than two multiples of the step between the bounds and the
  field keeps the number input — none, as in `{integer, minimum: 3,
  exclusiveMaximum: 3}`, or exactly one, as in `{integer, minimum: 3,
  maximum: 3}`: a thumb with nowhere to move could never be set.
- **An unset field is drawn at the first position and reads `—`.** A range
  input is never empty, so the thumb has to sit somewhere; the model stays
  empty until it is moved, and a required slider blocks Submit exactly like
  an empty required field. Nothing clears a slider back to empty except
  Reset. The input carries the readout as its `aria-describedby`, so the
  readout — `—` included — is exposed to assistive tech as its description.
- **A stored value off the grid is read out as stored.** A thumb can only
  sit on a grid position, so `2.5` sent in `initial-values` for a
  whole-number slider shows `2.5` in the readout while the browser parks the
  thumb on the nearest position; the first move replaces the value.
- **The model updates on every move** (the `input` event), so validation
  and `formosh-change` fire as the thumb travels, the way they do per
  keystroke in a text field.
- **A read-only slider is disabled**: the browser ignores `readonly` on a
  range input. `ui:placeholder` has no effect.
- **`required` is set as on any input**, so `[required]` CSS reaches it. It
  never fails natively — a range input is never empty.

In [review mode](#read-only-review-mode) the value renders as plain text
like any number. Parts: `range`, `range-input`, `range-value` — see
[Styling](../guides/styling.md#slider-uiwidget-range). Every case above —
the sliders and the fields that keep their number input — is collected in
`demo/schemas/range_slider.json`, selectable in the `make demo` catalogue.

## Boolean fields

Rendered as a Yes/No radio group, not a checkbox — the explicit No matters
for tri-state clarity. The Yes/No labels come from the message catalogue
(English by default; `locale="ru"` renders Да/Нет) — see
[Localization](../guides/localization.md). (A toggle renderer exists in
`boolean_field.gleam` but is not yet reachable via `ui:widget` — see
`ROADMAP.md`.)

## Array fields

A list container with three optional controls, each gated by constraints
and UiSchema flags:

| Control | Shown when |
|---------|-----------|
| **Add** | `ui:addable` (default true) **and** below `maxItems` (if set) |
| **Remove** | `ui:removable` (default true) **and** above `minItems` (if set) |
| **Move up/down** | `ui:orderable` (default true) **and** more than one row |

Rows auto-create up to `minItems` (with item-field defaults applied; not
for checkbox groups, below). Array items can themselves be objects or
arrays — nesting to any depth — so the container recurses through the
same dispatcher. (Collapsing completed rows, below, is narrower: only
object-shaped rows ever qualify.)

Rows whose `items` is a bare scalar — `{"type": "string"}` (plain or with
`enum`), `"number"`, `"integer"`, `"boolean"` — render one editable input
per row, addressed at the row itself (`tags.[0]`) (#129). The per-row
label falls back to the item's `title` / the template's `ui:title`, and to
the generic name "field" when neither is set. Union items still render no
per-row field (tracked as
[#86](https://github.com/radionest/gleam_formosh/issues/86)).

### Checkbox group (multi-select)

An array with `uniqueItems: true` whose `items` is a scalar schema with
options — `oneOf` const+title members, or an `enum` of two or more values —
renders as one checkbox per option instead of the row editor:

```json
{
  "type": "array",
  "uniqueItems": true,
  "items": {
    "type": "integer",
    "oneOf": [
      { "const": 1, "title": "Liver" },
      { "const": 2, "title": "Lung" }
    ]
  }
}
```

- The value is the checked options' typed consts in **schema order**, not
  click order (`[1, 2]`, never `["1", "2"]`).
- Unchecking the last box **removes the key**, like the select placeholder —
  so `required` means "pick at least one". An initial `[]` (e.g. from
  `initial-values`) counts as unanswered too, same as the removed key — for
  both validation and the submitted payload: a non-nullable group's `[]` is
  dropped from the payload, a nullable group's submits `null`, same as any
  other absent/empty field. `minItems` / `maxItems` apply once something is
  picked.
- Once `maxItems` options are checked, the remaining boxes are disabled
  (stored values that aren't options don't count), and a toggle past the
  cap is ignored even when it was dispatched before the boxes re-rendered
  disabled (e.g. two scripted clicks in one frame).
- No rows are auto-created for `minItems`; an under-`minItems` selection is
  reported as an error instead.
- A stored value that is not one of the options (e.g. from
  `initial-values`) is dropped on the first click. Stored values match
  options by the same typed equality `enum` validation uses, so a seeded
  `2.0` checks the integer option `2`, while a seeded string `"2"` does not
  (it counts as a non-option), same as the single-value enum widgets.
- Labels are the `oneOf` member `title`, else the value's string form.
- Row-editor hints (`ui:addable`, `ui:removable`, `ui:orderable`,
  `ui:options.collapseCompleted`) have no effect on a checkbox group.
- Without `uniqueItems` the same array keeps the row editor, since
  duplicates are allowed there. No `ui:widget` value switches the
  checkbox group to another enum widget (`"select"` / `"radio"`) or back
  to the row editor; `"hidden"` still hides it.
- Parts: `checkbox-list`, `checkbox-item` — see
  [Styling](../guides/styling.md).
- In [review mode](../guides/web-component.md#read-only-review-mode), the
  selected options' labels render as one comma-joined row (`"Two, Three"`),
  not one numbered row per selection.

### Collapsing completed rows

Opt in per array via `ui:options` on that array node —
[`collapseCompleted` / `collapseCompletedLabel` /
`summaryFields`](ui-schema.md#collapse-completed-array-rows) — **and** the
array must not be read-only; the two together gate the *entire* feature,
not just the header below. With either one missing, an array renders
exactly as described above: no toggle, no progress, no summary, nothing in
this section applies.

When both hold, a header renders above the rows: a toggle checkbox plus a
`"{completed} / {total}"` progress count. The header renders even while
the user has switched collapsing off — it's the only control that can
switch it back on — but switching it back on discards every row the user
had individually reopened, so re-enabling is a real "collapse everything
again" action, not a no-op.

A row collapses only when all three hold:

- it has at least one non-empty own field,
- array-item validation reports no error at its index, and
- no recorded error in the form's error map falls under its path.

While collapsing is switched on, a completed row always renders its
summary as a real `<button>`, in **both** the collapsed and expanded
state — clicking it toggles between them (`aria-expanded` reflects which),
and only the row's field container actually folds. It folds rather than
disappears: the fields stay in the DOM at zero height so the transition has
something to animate, marked `inert` so a collapsed row is not reachable by
keyboard or assistive tech. See
[`array-item-body`](../guides/styling.md#array-item-body--the-fold) for the
animation, how to retime it, and how it behaves under
`prefers-reduced-motion`. Switching collapsing off removes every summary
button outright, regardless of completion — but
the header's progress count keeps counting completed rows either way,
since it depends only on `collapseCompleted`/read-only, not on the toggle.

Three consequences follow directly from the predicate above:

- **Only object-shaped rows can ever collapse.** The first condition's
  "non-empty own field" check only understands an object row — it walks
  the row's own fields to look for one. An array whose `items` is a bare
  scalar, or itself another array, never collapses, no matter how the
  option is configured.
- **A row whose fields are all optional stays expanded until something is
  filled in.** An empty row has no non-empty field, so it can't collapse no
  matter how loosely its schema constrains it — by design, not a bug: fill
  something in to see it collapse. Marking a row field `required` does not
  help, at either stage: a still-empty row already fails the first condition,
  and once the row is partly filled the unsatisfied required field contributes
  a `required` validation error that fails the second — pinning the row open
  either way.
- **A freshly added row always renders expanded**, even one whose item
  schema is all-optional-with-defaults and so satisfies "completed" the
  instant `AddArrayItemPath` builds it — without this, clicking "Add" would
  immediately collapse the row the user just asked to fill in. Rows a
  `minItems` top-up auto-creates are **not** force-expanded this way; they
  render collapsed or expanded purely from the predicate above, same as any
  other row.

Expansion the user asks for is sticky; the automatic kind is not. Clicking a
row's summary records that row's path, and the row stays open from then on
even while it goes on satisfying the predicate — the record survives edits,
and reindexes with the array on remove/move the way `touched_fields` does. A
row that merely *stops* satisfying the predicate opens without recording
anything, so it re-collapses on its own once its error clears. Resetting the
form drops both pieces of collapse state outright: every array back to
collapsing-on, no row individually reopened. Switching an `anyOf` branch is
narrower — it prunes only the entries sitting under the subtree it clears,
so a row reset by the switch stops counting as user-expanded while the rest
of the form keeps its collapse state.

A completed row whose `summaryFields` resolve to nothing to show (every
named field blank, or a lone boolean that's `false`) falls back to
rendering its 1-based row number instead of an empty button — an empty
button would have no visible text and no accessible name, a dead end back
into the row.

A field the expanded row itself would hide — `ui:widget: "hidden"`, or
`readOnly` while `show_readonly_fields` is off — contributes nothing to the
summary either, named explicitly or picked up by the default: collapsing a
row never shows a value its expanded state would not.

**Known gap.** The third condition trusts `model.errors` as the complete
record of "something's wrong in this row" — it isn't, always. A
cross-field validator's error keyed on a path that only a per-row
conditional reveals (e.g. `zones.[3].lesions.[0].length_mm`, where
`lesions` exists only once *that* row's own `affected` is true) is dropped
by `filter_cross_error` before it ever reaches `model.errors`: that check
resolves the path against the array's raw, unresolved item schema — one
shared template for every row — not against that row's own resolved
conditionals. Such an error neither blocks submit nor holds the row open.
Schema-level validation (the second condition above) doesn't have this
gap — it resolves each row's own conditionals before checking — so this
only affects a custom `with_validator` cross-validator's own error paths.

## Object fields

A nested `<fieldset>` with one labelled child per property. Child order is
preserved from the schema (`properties` is a `List`, not a `Dict`) but can
be overridden via `ui:order`, or restructured into rows and groups via a
`ui:layout` on the object's ui-property — see [Layout with
`ui:layout`](ui-schema.md#layout-with-uilayout). `readOnly` fields inside
the object are hidden unless `show_readonly_fields` is on.

## Union chooser (`anyOf`, 2+ branches)

A node whose `anyOf` survives composer normalization with 2+ non-null
members (see [Schema Keywords](schema-keywords.md#composition)) renders a
branch chooser (`union_field.render`) ahead of everything else in the
selection priority above. The chooser follows the same ≤5-radio / >5-select
threshold as `enum`, and takes the same override: `ui:widget: "select"` or
`"radio"` on the union's own path forces the style. Each option's label is
the branch's `title` — a `$ref` member without its own title inherits the
referenced `$defs` title — falling back to the capitalized JSON type name,
then `"Option N"` (1-based).

Picking a branch dispatches `SelectUnionBranchPath`. Switching to a
**different** branch clears the field's previous value, applies the new
branch's own defaults (scoped to that field's subtree only — other fields
elsewhere in the form are never re-hydrated), and re-renders that branch's
widget beneath the chooser through the same `field_type` dispatch as any
other field — so a branch can itself be an object, array, or nested union.
Inside an array row, switching a row's union resets only that row's value
(in place, not by removing the row) so sibling rows keep their index.
Re-selecting the branch that is **already active** — whether explicitly
chosen before or only active by inference — is a no-op: values, errors, and
touched state are left exactly as they were (a checked radio's `on_click`
fires even without a change, so this guards against silently wiping the
field on every redundant click).

With no explicit selection, the active branch is inferred from the current
value: first branch whose type matches (scalars), first branch whose
declared properties overlap the value's keys (objects), else branch 0. On
initial load, `apply_answers` (swipe-review), and component
re-initialization this inference is recomputed fresh every time and never
stored. A user edit (`UpdateFieldPath`/`ClearFieldPath`) inside an inferred
branch persists that inference the first time it fires, so clearing the
field that drove the inference doesn't snap the chooser back to branch 0.

A single non-null member alongside `{"type": "null"}` never reaches this
widget: composer normalization already collapsed it into a plain nullable
field before `field_dispatcher` sees it (see
[Web Component](../guides/web-component.md#nullable-fields) for what that
means for submission). A **bare** `anyOf` directly as an array's `items`
schema (no object wrapper) does not render a chooser — wrap the union in an
object property instead.

## Read-only (review) mode

When the whole form is in review mode (`read-only="true"` on the web
component — there is no library-side builder for it), rendering switches wholesale to
`readonly_field`: enums show their label, booleans show Yes/No (locale-driven
like everywhere else — see [Localization](../guides/localization.md)), nested
objects render as groups, arrays of flat objects render as **tables**, and
`password`-format or `ui:widget: "password"` fields show a fixed
`••••••••` mask instead of the stored value (an empty or unset password
still falls through to the usual `—`, like any other blank field) —
presentational only, same caveat as the edit-mode masking above.
Submit/Reset are hidden. See [Styling](../guides/styling.md) for the
`readonly-*` part names.

## Override mechanisms

Set `ui:widget` in the [UiSchema](ui-schema.md) parallel tree to force a
widget other than the auto-selected one. It produces a `Widget` value that
the dispatcher checks first, and keeps presentation out of the data schema:

```json
{
  "ui:widget": "textarea",
  "ui:placeholder": "Describe the issue…",
  "ui:help": "Be specific."
}
```

Recognised values: `"image-upload"`, `"swipe-review"`, `"hidden"`,
`"textarea"`, `"select"`, `"radio"`, `"password"`, `"range"`. Unknown values
fall through as `CustomWidget(raw)` so you can prototype without a parser
change.

`ui:widget` is the only override: the schema-node extensions were removed
in v0.11 — see [Removed `x-*` extensions](ui-schema.md#removed-x--extensions-v011).

## Custom names and prototyping

`CustomWidget(String)` is the escape hatch. Anything you put in `ui:widget`
that isn't a recognised first-class variant becomes a `CustomWidget("…")`
and reaches the renderer as a plain string. The string renderers already
dispatch on four of these (`"textarea"`, `"select"`, `"radio"`,
`"password"`) and the number renderer on `"range"`; a custom renderer can
read `ctx.hints.widget` and do its own dispatch from there.

## Where to look in source

| Concern | File |
|---------|------|
| Top-level dispatch (widget → type → enum fallback) | `src/formosh/fields/field_dispatcher.gleam` |
| String sub-decision (oneOf / enum / textarea / input) | `src/formosh/fields/string_field.gleam` |
| Number input and `ui:widget: "range"` slider (grid from the bounds) | `src/formosh/fields/number_field.gleam` |
| HTML `type` from `format` | `string_field.get_input_type` |
| Array container + add/remove gating | `src/formosh/fields/array_field.gleam` |
| Checkbox group (`uniqueItems` option arrays) | `string_field.render_checkboxes`; trigger `types.is_multi_select` |
| Collapse-completed logic (options, predicate, summaries) | `src/formosh/fields/array_collapse.gleam` |
| Object fieldset | `src/formosh/fields/object_field.gleam` |
| Union chooser (`anyOf`, 2+ branches) | `src/formosh/fields/union_field.gleam` |
| Branch resolution / materialization (`selected_branches`) | `src/formosh/form/union_resolver.gleam` |
| Image upload | `src/formosh/fields/image_field.gleam` |
| Swipe review | `src/formosh/fields/swipe_review_field.gleam` |
| Read-only rendering | `src/formosh/fields/readonly_field.gleam` |
| `ui:widget` → `RenderHints` resolution | `src/formosh/schema/ui_resolver.gleam` |
| Suppression decision (hidden / readonly) | `ui_resolver.is_suppressed` (shared with `form/visibility`) |
