---
type: guide
title: "Styling"
description: "Customize Formosh appearance: --formosh-* tokens, ::part() selectors, data-* state attributes, and auto-adopted parent stylesheets."
---

# Styling

Formosh renders inside an **open Shadow DOM** when used as the
`<formosh-form>` web component. The form arrives essentially unstyled — you
bring your own CSS. The only defaults it ships are the ones a feature cannot
work without: a `ui:layout` `Row`'s grid ([Overriding the `ui:layout`
grid](#overriding-the-uilayout-grid)), a collapsing array row's fold
([`array-item-body` — the fold](#array-item-body--the-fold)), and the swipe
row's `touch-action: pan-y`, so swipe-to-answer works on touch devices
without any demo CSS (#162). They live in a
`<style>` element — the first child of `part="container"` — inside a cascade
layer named `formosh`, the lowest-priority layer in the component, so **any
rule you write overrides them without `!important`**, whatever its
specificity (edge cases aside: see [Cascade and limitations](#cascade-and-limitations)). The swipe
widget's per-frame drag and fly-off styles stay inline, because the
widget's own logic depends on them.

## Order of use

Reach for the surfaces in this order:

1. **Tokens** — `--formosh-*` custom properties ([Tokens](#tokens)). Set them
   on `formosh-form` or any ancestor; custom properties inherit across the
   shadow boundary, so no selector has to reach inside.
2. **Host `::part()` rules** ([§1](#1-part-selectors--preferred)) — one
   element's look and its interactive states (`:hover`, `:focus-visible`,
   `:disabled`).
3. **Adopted selectors** ([§2](#2-data--attributes-for-state),
   [§3](#3-parent-stylesheets-are-auto-adopted)) — `[part=…][data-…]` and
   `.formosh-*` rules, for anything that needs context `::part()` cannot
   express (`:has()` — e.g. a checked choice,
   `[part=radio-item]:has(input:checked)` — descendants, `:last-child`).

`::part()` only exists in web-component mode (Shadow DOM); tokens, `data-*`
attributes and classes work everywhere.

> **Plain Lustre app (no web component)?** Skip section 1 — without the
> shadow root there are no `::part()` hooks. The `data-*` state attributes
> (section 2) still work everywhere: they are plain HTML attributes, so
> combine them with class selectors (`.formosh-field[data-error]`). If
> your CSS declares cascade layers, declare `formosh` first — see
> [Plain Lustre app](#plain-lustre-app-no-shadow-root).

## 1. `::part()` selectors — preferred

Every styled element inside the shadow root exposes a `part` name — the
class suffix without the `formosh-` prefix. Target them from the host
document's stylesheet:

```css
formosh-form { display: block; max-width: 32rem; }

formosh-form::part(input)  { border: 1px solid #d33; padding: .5rem; }
formosh-form::part(label)  { font-weight: 600; }
formosh-form::part(error)  { color: #d33; font-size: .85rem; }
formosh-form::part(submit) { background: #08a; color: white; }
```

`::part()` is the recommended selector surface because it's the contract: the part
names are stable even if the internal class names or DOM structure change.

Interactive states ride on the part, and formosh gives the buttons no look of
its own — so a Submit it has `disabled` (the form is invalid, or a submission
is in flight) looks exactly like an enabled one until the page styles that
state:

```css
formosh-form::part(submit):disabled { opacity: 0.5; cursor: not-allowed; }
```

## 2. `data-*` attributes for state

Some elements carry `data-*` attributes that mirror their interaction
state, so you can style by state without writing class toggles yourself:

```css
/* A field that currently has a validation error */
[part=field][data-error] { border-color: red; }

/* A readOnly field rendered as disabled */
[part=field][data-readonly] { opacity: 0.6; }

/* A completed array row currently collapsed to its summary */
[part=array-item][data-collapsed] { padding-block: 0.25rem; }
```

Note the `[part=…]` form rather than `::part(…)`. State selectors **cannot**
be written as `formosh-form::part(field)[data-error]` — an attribute selector
cannot follow a pseudo-element, so the browser drops the whole rule at parse
time and the style silently never applies. The `[part=…][data-…]` form above
works instead because parent stylesheets are auto-adopted into the shadow root
(§3) — an ordinary page `<style>` or `<link>` is adopted, so in the usual case
this simply works. Adoption is still the dependency it rests on, and does not
reach a `<style>` or `<link>` inside an *enclosing* shadow root (that root's
constructed `adoptedStyleSheets` are inherited), or a stylesheet added to the
document after the component made its one-time copy (§3). One further trap:
because adopted sheets count as inner context, a *normal* host
`::part(field)` declaration beats `[part=field][data-error]` regardless of
specificity (§ Cascade order).

`data-collapsed` is presence-only: it appears (value `"true"`) only on a
row that is actually collapsed, and is absent — not `"false"` — on every
other row, matching `data-error` and `data-readonly` above. A collapsed row
keeps its fields in the DOM — see `array-item-body` in the catalog below —
so style the fold, don't assume the content is gone.

`data-name` and `data-path` on `part="field"` are **identity, not
state** — unlike the attributes above, they don't toggle with interaction,
they name which field the wrapper is: `data-name` is the field's final
path segment (e.g. `ascites_thickness`) and `data-path` its full
dot-notation path (e.g. `zones.[0].affected`). The same restriction noted
above applies: write `[part=field][data-name="…"]`, never
`formosh-form::part(field)[data-name="…"]` — the pseudo-element can't be
followed by an attribute selector.

## 3. Parent stylesheets are auto-adopted

Lustre copies the host document's CSS into the shadow root, so plain class
selectors against the internal `formosh-*` classes also apply:

```css
.formosh-input { padding: 0.5rem; }
.formosh-error { color: red; }
```

Lustre makes that copy once, right after the element is created: it waits
for page stylesheets that are still loading, copies them only if the element
is in the document by then, and does not copy again when the element
connects. So a stylesheet added to the page later never reaches the
component, and an element created in script but attached only after an
`await`, or in a later task, can miss the copy entirely. Put your
stylesheets in the page first, and attach a scripted `<formosh-form>` in the
same task that creates it.

Adopted rules sit inside the component's own cascade context: they beat
formosh's `formosh`-layer defaults whatever their specificity, and lose to
any host `::part()` rule for normal declarations ([Cascade
order](#cascade-order)).

## Tokens

| Custom property | Default | Controls |
|---|---|---|
| `--formosh-row-gap` | `1rem` | Gap between a `Row`'s cells, across columns and between wrapped lines |
| `--formosh-row-column-min` | `12rem` | Narrowest a `Row` column gets before the `Row` drops to fewer columns |
| `--formosh-collapse-duration` | `180ms` | Duration of a collapsing array row's fold |

```css
formosh-form { --formosh-row-column-min: 8rem; --formosh-collapse-duration: 250ms; }
```

The defaults live in `var()` fallbacks, so a value set on the host or any
ancestor wins. Names follow `--formosh-<feature>-<property>`. formosh does
not register them with `@property` — engines ignore it inside shadow roots.

## Full part-name catalog

Every styled element exposes a part. Grouped by area:

**Core / layout:**
`container`, `header`, `title`, `description`, `form`, `footer`, `submit`,
`reset`, `success`, `error-message`, `loading`, `row`, `group`,
`group-label`, `group-body` — the last four appear only where a
`ui:layout` actually places a `Row` or `Group` node (a layout of bare
leaves emits none of them), and `group-label` only when that `Group` has
a `label`.

**Field scaffolding:**
`field`, `field-wrapper`, `label`, `required`, `help`, `errors`, `error`.

**Inputs (by widget):**
`input`, `number`, `textarea`, `select`, `radio-group`, `radio-item`,
`boolean`, `checkbox-wrapper`, `checkbox-group`, `checkbox-list`,
`checkbox-item` (the multi-select checkbox group — one `checkbox-item` per
option). (`checkbox-wrapper` and `checkbox-group` are assigned only by a
single-checkbox renderer that is not yet reachable — booleans always render
as a Yes/No radio group.)

**Arrays:**
`array-field` (outer container), `array-items` (the row list), `array-item`
(one row's wrapper), `array-item-fields` (that row's child fields),
`array-item-header` (per-row move/remove controls — rendered regardless of
collapse state, but nothing at all in read-only mode or when neither control
applies, as in the demo's own `ui:removable`/`ui:orderable: false` zones),
`array-add`.

**Collapse-completed arrays** (`ui:options.collapseCompleted`) — adds:
`array-collapse-header` (wraps the toggle and progress element),
`array-toggle` (the `<label>` wrapping the header's checkbox and caption —
the part sits on the label, not the `<input>`), `array-progress` (the
counter), `array-item-summary` (a completed row's own summary button —
while the per-array toggle is switched on, renders in **both** the
expanded and collapsed state; switched off, it doesn't render at all, for
any row), `array-item-summary-value`, `array-item-summary-sep`, and
`array-item-body` (see below).

The progress text is bare `"{completed} / {total}"` — no prefix word. Add
one yourself, e.g. `formosh-form::part(array-progress)::before { content:
"Done: "; }`. `array-item-summary-value` has no descendant combinator to
lean on (see below), so every value in a row's summary — whichever field
produced it — styles identically; there's no way to single out, say, just
the first one through `::part()` alone.

**Union (`anyOf`, 2+ branches):**
`union` (outer wrapper), `union-radio` (radio-group chooser, ≤5 branches by
default), `union-select` (select chooser, >5 branches by default or
`ui:widget: "select"`). Individual radio options reuse the `radio-item` part
above — there is no separate `union-radio-item`.

(The source also assigns `toggle`, `toggle-wrapper`, `toggle-slider`,
`toggle-text` and a `data-state` attribute in a toggle renderer that is not
yet reachable through `ui:widget` — see `ROADMAP.md`.)

**Image upload:**
`image-upload`, `image-grid`, `image-card`, `image-preview`, `image-add`,
`image-remove`, `image-uploading`, `image-spinner`, `image-error`,
`image-error-text`.

**Slider** (`ui:widget: "range"`) — adds:
`range` (the wrapper holding the input and its readout), `range-input` (the
native `<input type="range">`), `range-value` (the readout beside it — the
current value, or `—` while the field is unset). See
[Slider](#slider-uiwidget-range) below.

**Read-only (review) mode** — adds:
`readonly-field`, `readonly-label`, `readonly-value`, `readonly-group`,
`readonly-group-label`, `readonly-group-body`, `readonly-table`,
`readonly-th`, `readonly-td`.

**Swipe-review widget** — adds:
`swipe-review`, `swipe-sheet`, `swipe-regions`, `swipe-region-group`,
`swipe-region`, `swipe-zones`, `swipe-row`, `swipe-zone-title`,
`swipe-choices`, `swipe-choice`, `swipe-progress`, `swipe-controls`,
`swipe-toggle`, `swipe-undo`, `swipe-fill`, `swipe-review-summary`,
`swipe-review-title`, `swipe-review-list`, `swipe-review-row`,
`swipe-review-zone`, `swipe-review-answer`.

### Slider (`ui:widget: "range"`)

The slider is a native `<input type="range">` (`range-input`) with its value
read out beside it (`range-value`), inside a `range` wrapper. Formosh ships
no slider styling of its own — the browser's native look is what you get.

To recolour the native slider, one host rule is enough: `accent-color`
applies to the input itself, which `::part()` does reach (web-component
mode only, like every `::part()` rule).

```css
formosh-form::part(range)       { display: flex; align-items: center; gap: 12px; }
formosh-form::part(range-input) { flex: 1; accent-color: #d6298e; }
formosh-form::part(range-value) { min-width: 3ch; text-align: right; font-variant-numeric: tabular-nums; }
```

The thumb and the track are another matter. They are vendor pseudo-
elements, and a host rule cannot follow `::part()` into one:
`formosh-form::part(range-input)::-webkit-slider-thumb` and its
`::-webkit-slider-runnable-track` sibling match nothing (pinned, by pixel
comparison, in `e2e/range.e2e.test.mjs`). Write those rules against the
class in a page stylesheet instead: parent sheets are auto-adopted into the
shadow root ([§3](#3-parent-stylesheets-are-auto-adopted)), and the same
rules serve a plain Lustre app unchanged.

```css
/* Page stylesheet — adopted into the shadow root. */
.formosh-range-input { appearance: none; width: 100%; height: 1rem; }
.formosh-range-input::-webkit-slider-runnable-track {
  height: 4px;
  background: #d9d6e3;
  border-radius: 2px;
}
.formosh-range-input::-webkit-slider-thumb {
  appearance: none;
  width: 1rem;
  height: 1rem;
  border-radius: 50%;
  background: #d6298e;
}
/* Firefox names the same two parts differently. */
.formosh-range-input::-moz-range-track { height: 4px; background: #d9d6e3; border-radius: 2px; }
.formosh-range-input::-moz-range-thumb {
  width: 1rem;
  height: 1rem;
  border: none;
  border-radius: 50%;
  background: #d6298e;
}
```

The e2e suite runs Chromium only: the `::-webkit-` rules above are verified
there, the `::-moz-` ones are not exercised.

### `array-item-body` — the fold

`array-item-body` wraps `array-item-fields` and is what actually folds. The
fold comes from the `formosh` layer ([Cascade order](#cascade-order));
shown here without the layer block and the `:where(.formosh-container …)`
wrapper each selector sits in, which keeps its specificity at zero:

```css
[part~=array-item-body] {
  display: grid;
  grid-template-rows: 1fr;
  overflow: hidden;
  transition: grid-template-rows var(--formosh-collapse-duration, 180ms) ease;
}
[part~=array-item][data-collapsed] > [part~=array-item-body] { grid-template-rows: 0fr; }
[part~=array-item-body] > [part~=array-item-fields] { min-height: 0; }
```

The fold depends on exactly these declarations — `display`,
`grid-template-rows` and `overflow` on the body, `min-height` on the fields;
override them only to replace the fold. Four consequences:

- **It renders for every row of a collapse-enabled array**, collapsed or
  not — a wrapper that only appeared once the row was shut would have
  nothing to animate from. Arrays without `collapseCompleted` don't get one
  at all, and render exactly as they did before the feature existed.
- **A collapsed row keeps its fields in the DOM**, folded to zero height and
  marked `inert`, so they stay out of the tab order and off assistive tech.
  (`min-height: 0` on `array-item-fields` matters: a grid item's automatic
  minimum size would otherwise hold the `0fr` track open at its content
  height.)
- **`overflow: hidden` applies in both states**, so it clips whatever
  overflows a row's fields even while the row is open — a focus ring or
  `box-shadow` drawn outside the input's border box is cut off unless
  something inside the wrapper reserves room for it. Pad the `field` parts
  inside `array-item-fields` (or draw the ring inset) rather than
  `array-item-fields` itself — its own padding counts toward the folded
  track's minimum, so a collapsed row would stay twice that padding tall —
  and don't switch `overflow` off, which would break the fold. (The demo's
  own 3px focus ring shows the clipping.)
- **Host and adopted rules override the fold's defaults** — a host
  `::part(array-item-body)` rule or an adopted `.array-item-body` rule
  alike, no `!important`. Under `prefers-reduced-motion: reduce` formosh
  drops the fold's duration to `0s`; retime it through the token rather
  than a `transition` rule of your own, which would outrank that
  reduced-motion rule too:

```css
formosh-form { --formosh-collapse-duration: 300ms; }
```

Appearance of the collapse controls is yours. A starting point matching the
demo (`demo/form-theme.css`) — note the `[part=…]` form for `array-toggle`,
`array-progress` and the summary spans, which carry a part but no class:

```css
.array-collapse-header {
  display: flex; align-items: center; justify-content: space-between;
}
[part="array-toggle"] { display: inline-flex; align-items: center; gap: 8px; }
[part="array-progress"] { padding: 3px 9px; border-radius: 999px; }

/* summary and row controls on one line, the folding body below them */
.array-item:has(> .array-item-body) { display: flex; flex-wrap: wrap; gap: 8px; }
.array-item-body { flex: 1 1 100%; }

.array-item-summary {
  flex: 1 1 auto; min-width: 0; overflow: hidden;
  display: flex; align-items: center; gap: 6px;
  text-align: left; white-space: nowrap; cursor: pointer;
  background: transparent; border: 1.5px solid transparent;
}
.array-item-summary::before { content: "▸"; transition: transform 0.18s ease; }
.array-item-summary[aria-expanded="true"]::before { transform: rotate(90deg); }
```

### Overriding the `ui:layout` grid

`row` and `group` exist only where a container's `ui:layout` places a `Row`
or `Group` node — a form with no `ui:layout` never emits them (see
[Layout with `ui:layout`](../reference/ui-schema.md#layout-with-uilayout)).
Override the grid, tune it through its tokens, and target one field by its
stable name:

```css
formosh-form::part(row) { grid-template-columns: 2fr 1fr; }
formosh-form { --formosh-row-gap: 0.75rem; --formosh-row-column-min: 8rem; }
[part="field"][data-name="length_mm"] { grid-column: span 2; }
```

The default arrangement is `repeat(auto-fit, minmax(min(100%,
var(--formosh-row-column-min, 12rem)), 1fr))` with `gap: var(--formosh-row-gap,
1rem)`: columns never narrower than `--formosh-row-column-min` (or than the row
itself, when the row is narrower), dropping to fewer columns as the row
narrows, with no media query. `::part(row)` and the
tokens reach the component from the host document, the same as any other
`::part()` override (§1). The `[part="field"][data-name=…]` rule is the
same `[part=…][data-…]` form from [§2](#2-data--attributes-for-state), not a
pseudo-element chain, so it depends on parent-stylesheet adoption (§3) the
same way. The [cascade order](#cascade-order) trap applies here too: a plain
host `::part(field)` declaration beats `[part=field][data-name=…]`
regardless of specificity, same as it beats `[part=field][data-error]`.

Every direct child of a `Row` gets `min-width: 0` from the `formosh` layer.
The default tracks never need it — their minimum is a length, so a cell
never grows past its track — but an override with `fr` or `auto` tracks
(`2fr 1fr` above) gives each cell a content-based minimum, and without the
rule a wide `<select>` would stretch its cell past the row and push its
neighbours out. The rule keeps the cells in the row; the control inside can
still overflow its own cell, so constrain it (`max-inline-size: 100%`) if
its content can be wide.

**`Row` and `Group` are not symmetric.** A `Row` gets its `display: grid`
from the `formosh` layer precisely so it works with zero page CSS — the
override above only needs to *replace* that default. A
`Group` emits bare `group` / `group-label` / `group-body` wrappers with no
styling of their own, so without page CSS its fields render flush against
each other under an unstyled label. A minimal rule to make one readable:

```css
formosh-form::part(group-label) { font-weight: 600; margin-bottom: 4px; }
formosh-form::part(group-body) { display: flex; flex-direction: column; gap: 12px; }
```

## Cascade and limitations

> **Breaking change (0.10.0).** The `Row` grid and the array fold used to be
> inline styles; they now live in the `formosh` layer. Page rules that used
> to lose silently to them now apply: a broad `display`, `overflow` or
> `transition` rule that reaches `[part=row]` or `[part=array-item-body]`
> now reshapes the grid or the fold, and `!important` overrides aimed at
> the old inline styles can be dropped. The container also gains the
> `<style>` as its first child (see the first bullet below the cascade
> order).

### Cascade order

From strongest to weakest, for normal (non-`!important`) declarations:

1. **Host-document `::part()` rules.** They live in the outer cascade
   context, and per CSS Scoping ("Shadow Cascading") the outer context wins
   regardless of specificity — a host `::part(input)` rule beats every rule
   inside the component, inline styles included.
2. **Inline styles** — only the swipe widget's drag offset and fly-off
   (two sites in `fields/swipe_review_field.gleam`). The widget's own
   logic depends on them: the fly-off's `transition` fires the
   `transitionend` that removes the answered row. A rule that overrides
   it — a host `::part(swipe-row)` rule, or an `!important` one such as a
   reduced-motion reset setting `transition: none` or a `0s` duration —
   must leave a non-zero `opacity` transition — the one property every
   exit animates, since the middle choice's fade leaves `transform` as it
   is — or the answered row never leaves.
3. **Adopted rules** — your page stylesheets, copied into the shadow root,
   unlayered or in your own layers. Layer order, specificity and source
   order decide between them as usual.
4. **The `formosh` layer** — formosh's own defaults (`Row` grid, array
   fold). The `<style>` holding it precedes every adopted stylesheet in
   the shadow tree, so `formosh` is declared before any adopted layer and
   loses to everything above, whatever the specificity; its selectors sit
   inside `:where()` and carry none.

For `!important` declarations the context and layer order invert, as CSS
specifies — an adopted `!important` beats a host `::part()` one. formosh
never uses `!important`, and overriding one of its defaults never needs it:

```css
/* both beat the layer's transition on array-item-body */
formosh-form::part(array-item-body) { transition: none; }
.array-item-body { transition-timing-function: linear; }
```

- **The container's first child is the `<style>`.** Selectors count it
  even though it renders nothing: `[part=container] > :first-child`
  matches it rather than the header, sibling patterns such as `> * + *`
  and `:nth-child()` count it, and a rule that sets `display` on every
  child of the container reveals its text.
- **Stylesheets Lustre cannot copy.** Lustre copies each page sheet's
  rules into the shadow root. It cannot read a cross-origin sheet unless
  the `<link>` carries a `crossorigin` attribute and the server sends CORS
  headers (headers alone are not enough: without the attribute the sheet
  is fetched in no-cors mode), and a constructed copy rejects `@import`,
  so for such a `<link>` it clones the element itself into the shadow
  root, ahead of formosh's `<style>`. Layers the sheet declares are
  ordered before `formosh` and lose to it; its unlayered rules still win.
  Add `crossorigin` to a CDN `<link>` to have it copied instead. A page
  `<style>` Lustre cannot copy (one using `@import`) is cloned without its
  contents, so none of its rules reach the component — load such CSS
  through a `<link>`.

### No descendant combinator inside `::part()`

The Shadow Parts spec does not support descendant combinators — so you
cannot write `formosh-form::part(boolean) ::part(radio-item)`. This matters
because some elements carry **two** part tokens (e.g.
`part="radio-group boolean"`) — they are reachable through either token,
but a `radio-item` inside a boolean group cannot be styled differently
from one inside an enum group through Shadow Parts alone.

The same limit applies to a completed row's summary: every
`array-item-summary-value` styles identically wherever it appears, because
there is no `formosh-form::part(array-item) ::part(array-item-summary-value)`
to scope by which row — or which field within the row — produced it.

Workarounds when you need to differentiate:

- Add a marker class on the host element (`<formosh-form class="compact">`)
  and select via the host — `formosh-form.compact::part(radio-item) { … }`.
- Restructure the schema so the two cases use different widgets (e.g. a
  different `ui:widget`), which then map to different parts.

### Plain Lustre app (no shadow root)

When you start Formosh via `lustre.start(formosh.from_config(...), ...)` —
no web component, no shadow root — `::part()` selectors don't apply (there
is no shadow boundary), but class selectors and the `data-*` state
attributes still work:

```css
.formosh-field[data-error] { border-color: red; }
```

The `formosh` layer lands in your document where the form mounts, so it is
ordered after any layer your stylesheets declared before it — and would beat
those layers. Put formosh first, in the first rule of your CSS:

```css
@layer formosh, base, components;
```

The layer name `formosh` is part of formosh's public styling contract —
name it in your own `@layer` statements.
Several forms on one page each render the same `<style>`; the duplicates are
identical rules in the one `formosh` layer and change nothing.

## Reference

The part names are assigned in the field renderers under
`src/formosh/fields/` and the form scaffold in `src/formosh/form/view.gleam`
— search for `attribute.attribute("part", …)` to see every assignment in
context. formosh's own stylesheet is `src/formosh/internal/stylesheet.gleam`.
