---
type: guide
title: "Web Component"
description: "Use <formosh-form> as a custom element with attribute config and custom events — no Gleam required."
---

# Web Component

Don't want to write Gleam? You don't have to. Formosh ships as a
`<formosh-form>` [custom element](https://developer.mozilla.org/en-US/docs/Web/API/Web_components).
Register it once, then drop it into any HTML page with attributes for the
schema and submission config.

This guide covers the **web component** path. For the in-Lustre programmatic
path, see [Quickstart](quickstart.md).

## Register and use

```html
<script type="module">
  import { register } from "./build/dev/javascript/formosh/formosh/component.mjs";
  register();
</script>

<formosh-form
  schema='{"type": "object", "properties": {"name": {"type": "string"}}}'
  submit-url="https://api.example.com/submit"
  submit-method="POST"
  initial-values='{"name": "John"}'>
</formosh-form>
```

`register()` calls Lustre's `lustre.register(component, "formosh-form")`,
which defines the element in the global custom-elements registry. After
that, every `<formosh-form>` on the page is a live form.

## Attributes

Most attributes correspond to a `FormConfig` builder, but the defaults are
not always the same. `show-readonly-fields` defaults to `"true"`, so
`readOnly` fields are shown, while a `FormConfig` starts with
`show_readonly_fields` set to `False`. Set them as plain HTML attributes
(string values) — Formosh parses them internally. A boolean attribute is
true only for the exact string `"true"`. A bare attribute with no value,
`"1"`, or `"TRUE"` all mean false. This bites hardest on
`show-readonly-fields`: a bare `show-readonly-fields`, or removing the
attribute, hides `readOnly` fields instead of restoring the `"true"` default.

| Attribute | Type | Default | Maps to |
|-----------|------|---------|---------|
| `schema` | JSON string | unset | The JSON Schema. **Required** — the form stays in "Waiting for schema…" until it's set. |
| `submit-url` | string | unset | `with_submit_url` |
| `submit-method` | string (`"POST"`, `"PUT"`, …) | `"POST"` | bundled with `submit-url` |
| `initial-values` | JSON string (object) | `{}` | `with_initial_values` |
| `show-readonly-fields` | `"true"` / `"false"` | `"true"` | `with_show_readonly_fields` (whose `FormConfig` default is `False`) |
| `read-only` | `"true"` / `"false"` | `"false"` | Review mode — render the whole form as a static summary |
| `upload-base-url` | string | unset | Base URL for the image-upload widget (`POST {url}`, `DELETE {url}/{filename}`) |
| `ui-schema` | JSON string | `{}` | `with_ui_schema_json` — full format in [UiSchema](../reference/ui-schema.md) |
| `locale` | `"en"` / `"ru"` | `"en"` | UI language for built-in strings and validation messages — unknown values `console.warn` and fall back to English; see [Localization](localization.md) |
| `messages` | JSON string (object) | `{}` | Per-key text overrides (`"validation.required": "…"`), keyed by catalogue name; **replaces** the whole override set — see [Localization](localization.md) |

> **Removing `initial-values` resets it.** Detaching the attribute passes
`""`, which the component treats as "no initial values" — the documented
`{}` default — rather than a parse error, so the previous values do not
stick across later reinitialisations (#158).

> **No headers attribute.** Custom HTTP headers cannot be set through the
> web component — they are only available via the Gleam builder
> `with_http_submit` (see `ROADMAP.md` for the planned attribute).

### Changing attributes at runtime

Attributes are observed via `component.on_attribute_change`, so you can
mutate them after the form has mounted and Formosh will react. For example,
swapping the schema re-initializes the form (resolving conditionals against
the current values and re-validating).

```js
const form = document.querySelector('formosh-form');
form.setAttribute('schema', JSON.stringify(newSchema));
form.setAttribute('submit-url', 'https://api.example.com/v2/submit');
```

Setting `schema` to something unparseable logs a parse error to the console
and leaves the previous form in place — it does **not** throw. Changing
`locale` or `messages` also re-runs validation, because stored errors carry
already materialised text that must re-translate — see
[Localization](localization.md#changing-language-at-runtime).

## Custom events

The component emits four custom events. Listen with `addEventListener`:

```js
const form = document.querySelector('formosh-form');

form.addEventListener('formosh-ready', () => {
  console.log('Form initialized and validated');
});

form.addEventListener('formosh-change', (e) => {
  console.log('Values:', e.detail.values);    // current values object
  console.log('Valid:',  e.detail.isValid);   // boolean
  console.log('Dirty:',  e.detail.isDirty);   // boolean
});

form.addEventListener('formosh-submitting', () => {
  console.log('Submit in flight');
});

form.addEventListener('formosh-submit', (e) => {
  // e.detail.status === "success" → e.detail.data is the response body
  // e.detail.status === "error"   → e.detail.error is the message
  console.log('Submit result:', e.detail);
});
```

| Event | When it fires | `detail` |
|-------|---------------|----------|
| `formosh-ready` | Schema parsed and the form initialized | `{ schema: "loaded" }` |
| `formosh-change` | Any field value, validity, or dirtiness change | `{ values, isValid, isDirty }` |
| `formosh-submitting` | A submit attempt starts | `{ status: "submitting" }` |
| `formosh-submit` | Submit completes (success or failure) | `{ status: "success", data }` or `{ status: "error", error }` |

`formosh-change` also fires after **Reset**: `detail.isValid` is the validity
of the reset form, so it is `false` while a required field is empty — the
same state in which the Submit button is disabled.

Events fire when the form's state changes, before Lustre schedules the
shadow-DOM patch for the next animation frame. A listener that reads the
rendered form (not `e.detail`) should wait two nested
`requestAnimationFrame`s — a single one requested inside the listener is
queued ahead of the patch and reads the old DOM. Code that runs in a
later task (a `setTimeout`, a later `await`) needs only one: by then the
patch's frame is already queued.

## Nullable fields

A schema field is **nullable** when its `anyOf` includes a `{"type": "null"}`
member — the shape a Pydantic `Optional[X]` field serializes to. Leaving a
nullable field empty is always valid, regardless of `required`: it submits
as JSON `null` in the HTTP body (for `submit-url` forms) rather than an
empty string or a validation error, and the field never shows the required
asterisk — even when it's named in the schema's `required` list. Null
injection happens only at submission time — `formosh-change`'s
`e.detail.values` carries the live, un-injected values, where an empty
nullable field is simply absent rather than `null`. A *filled* nullable
field still runs its normal type and constraint checks. See
[Schema Keywords](../reference/schema-keywords.md#composition) for how
`anyOf` normalizes into `nullable`.

## Programmatic use inside Lustre — `component.element`

If you're already in a Lustre app and want to embed the form without the
attribute ceremony, use the `component.element` helper:

```gleam
import formosh/component

fn my_view(model) {
  component.element([
    component.schema(my_schema),
    component.submit_url("https://api.example.com/submit"),
    component.on_change(fn(_values) { ValuesChanged }),
  ])
}
```

The `component.*` attribute helpers (`schema`, `schema_string`,
`submit_url`, `submit_method`, `initial_values_string`,
`show_readonly_fields`, `read_only`, `upload_base_url`,
`ui_schema`, `ui_schema_string`, `locale`, `messages`,
`messages_string`, `on_submit`, `on_change`) mirror the
HTML attributes one-for-one. The three localization helpers are covered in
[Localization](localization.md#lustre-helpers--componentlocale--componentmessages).

## Read-only (review) mode

Set `read-only="true"` to render the form as a static label→value summary
instead of editable inputs:

- Enums show their label, booleans show Yes/No — the labels come from the
  message catalogue, so they follow the `locale` /
  [Localization](localization.md) settings.
- Nested objects render as groups; arrays of flat objects render as tables.
- Password fields show a fixed `••••••••` mask instead of the stored value, so
  a review row never reveals a secret. An unset password still shows the usual
  `—`. The mask is presentational only — see
  [UiSchema § Password masking](../reference/ui-schema.md#password-masking).
- Submit / Reset controls are hidden.

Use this to display the stored values of a record that is no longer
editable — with the one exception that password values are masked rather
than shown. Pair with `initial-values` to feed in the data. Styling uses the
`readonly-*` part names — see [Styling](styling.md).

## Custom cross-field validator

The web component exposes the same `with_validator` hook as the library,
but via a **JS property** rather than an attribute (functions can't be
attribute strings). Set it on the DOM node:

```js
const form = document.querySelector('formosh-form');

form.validator = (values) => {
  // values is the JS representation of the Value tree
  // return [] for valid, or [{ path: "total_budget", message: "...", rule: "custom" }]
  // `path` is a dot-notation string with `[N]` for array indices, e.g.
  // "items.[0].title" — `rule` is optional and defaults to "custom".
  return [];
};
```

The validator is re-run on every value change. See the
[cross-field validation](configuration.md#cross-field-validation--with_validator)
section of the Configuration guide for the semantics (precedence, gating,
cost).

To detach a validator, set the property to a non-function value — `null` is
the idiomatic choice:

```js
form.validator = null;
```

Anything that is not a function clears the validator (and its recorded
errors drop out on the next validation pass); no warning is emitted (#170).

## Embedding checklist

- [ ] The path to `component.mjs` is correct for your build layout. The
  snippet above assumes the `build/dev/javascript/formosh/...` layout that
  `gleam build` produces; for production, bundle it (see `npm run build`,
  which produces a CDN bundle).
- [ ] `schema` is a valid JSON string. The most common failure is passing a
  JS object instead of `JSON.stringify(...)`-ing it.
- [ ] `submit-url` is set if you want submit to do anything. Without it,
  submit just validates and emits `formosh-change` / `formosh-submit`.
- [ ] You listen for `formosh-submit` (or read `e.detail.values` on
  `formosh-change`) — otherwise the submitted data goes nowhere.

## Reference

- The full attribute list lives in `src/formosh/component.gleam` (search for
  `component.on_attribute_change`).
- For the matching library-side builders → [Configuration](configuration.md).
- For styling the shadow DOM → [Styling](styling.md).
