---
type: reference
title: "Public API"
description: "Every formosh.* and component.* public function and type, with signatures and links into source."
---

# Public API

The public surface of Formosh is intentionally small. Almost everything you
touch lives in two modules: `formosh` (the library entry point, used inside
Lustre apps) and `formosh/component` (the web component + Lustre component
helper). The types you'll reference live in `formosh/schema/types`.

## Construction

`formosh.*` — turning a schema into a Lustre `App`.

```gleam
// One-shot: JSON string → App. Default config (no submit, errors on blur).
formosh.from_json_string(json_string: String)
  -> Result(lustre.App(Nil, FormModel, FormMsg), ParseError)

// One-shot with explicit submit config.
formosh.from_json_string_with_config(
  json_string: String,
  submit_config: SubmitConfig,
) -> Result(lustre.App(Nil, FormModel, FormMsg), ParseError)

// From an already-parsed JsonSchema.
formosh.from_schema(schema: JsonSchema) -> lustre.App(Nil, FormModel, FormMsg)

// From a fully-built FormConfig (the recommended path).
formosh.from_config(config: FormConfig) -> lustre.App(Nil, FormModel, FormMsg)
```

> **Parsing.** If you want to inspect or reuse the parsed schema before
> building a config, call `formosh/schema/parser.parse_schema` directly —
> the `from_json_string*` helpers do this internally and throw the schema
> away.

## Configuration

`formosh.*` — the `FormConfig` builder. `config/1` starts the chain; every
`with_*` returns a new config; `from_config/1` closes the chain.

```gleam
formosh.config(schema: JsonSchema) -> FormConfig

// Submission (pick one)
formosh.with_submit_url(config, url: String) -> FormConfig
formosh.with_http_submit(
  config, url: String, method: String, headers: List(#(String, String))
) -> FormConfig
formosh.with_custom_submit(
  config, handler: fn(FormModel) -> Result(String, String)
) -> FormConfig

// Presentation
// NOTE: with_show_errors_on_change is currently a no-op — the flag is
// stored on FormConfig but never read (see ROADMAP.md).
formosh.with_show_errors_on_change(config, show: Bool) -> FormConfig
formosh.with_show_readonly_fields(config, show: Bool) -> FormConfig
formosh.with_initial_values(config, values: Dict(String, Value)) -> FormConfig

// UiSchema (presentation hints)
formosh.with_ui_schema(config, ui_schema: UiSchema) -> FormConfig
formosh.with_ui_schema_json(config, json_string: String)
  -> Result(FormConfig, ParseError)
formosh.parse_ui_schema(json_string: String) -> Result(UiSchema, ParseError)

// Cross-field validation
formosh.with_validator(
  config, validator: fn(FormModel) -> List(ValidationError)
) -> FormConfig

// Localization (built-in UI strings + validation messages)
formosh.with_locale(config, locale: i18n.Locale) -> FormConfig
formosh.with_messages(config, overrides: Dict(key.Key, String)) -> FormConfig
```

See [Configuration](../guides/configuration.md) for prose on each, and
[Schema Keywords](schema-keywords.md) for what the schema-driven validation
covers. Cross-field validation semantics (precedence, gating, cost) are
spelled out in the `with_validator` doc comment in `src/formosh.gleam`.

> **Breaking change (0.12.0).** Built-in strings that were Russian are now
> English by default: the array "Add item" / "Remove" buttons and the
> swipe-review "← Back" / "Mark remaining as …" / "All zones reviewed"
> texts. All user-facing strings — buttons, widget labels, submit results,
> the validation messages — now come from a message catalogue; pick a
> locale with `with_locale` (or the web component's `locale` attribute) and
> override individual keys with `with_messages` — see
> [Localization](../guides/localization.md). `FormConfig`, `FormModel` and
> `FieldRenderCtx` each gained a `messages: i18n.Messages` field, so code
> constructing those records by hand must add it —
> `formosh/i18n.default()` (English, no overrides) is the new default.
> Direct calls into the lower layers changed shape too: the validators
> (`formosh/schema/validator`, `formosh/validation/field_requirements`)
> and the renderer helpers (`formosh/fields/value_display`,
> `formosh/fields/array_collapse`, `formosh/fields/swipe_review`,
> `formosh/form/union_resolver`) take the catalogue as their last
> argument; `error.from_failure` (`formosh/validation/error`) and
> `messages.format` (`formosh/validation/messages`) take it first.

## Reading form state

```gleam
// Build the initial FormModel without starting a Lustre app — the
// headless embedding path. from_config initializes with exactly this.
formosh.init_model(config: FormConfig) -> FormModel

// The full value tree. Always ObjectValue at the root.
formosh.get_values(model: FormModel) -> Value
```

> **Breaking change (0.4.0).** Earlier versions returned `Dict(String, Value)`.
> The model now stores a single `Value`; this returns it directly. Use
> `formosh/form/path.get_at_path` for typed access at a path, or
> `formosh/form/json_utils.value_to_json` to serialize.

## Web component

`formosh/component.*` — for the custom-element deployment.

```gleam
// Register <formosh-form> in the global custom-elements registry.
component.register() -> Result(Nil, lustre.Error)

// Embed inside a Lustre view without attribute ceremony.
component.element(attributes: List(Attribute(msg))) -> Element(msg)
```

Attribute helpers (each returns an `Attribute(msg)` and maps one-to-one to
an HTML attribute on `<formosh-form>`):

| Helper | HTML attribute | Maps to |
|--------|----------------|---------|
| `component.schema(JsonSchema)` | `schema` | serialized schema |
| `component.schema_string(String)` | `schema` | raw JSON string |
| `component.submit_url(String)` | `submit-url` | `with_submit_url` |
| `component.submit_method(String)` | `submit-method` | method of HTTP submit |
| `component.initial_values_string(String)` | `initial-values` | `with_initial_values` |
| `component.show_readonly_fields(Bool)` | `show-readonly-fields` | `with_show_readonly_fields` (defaults differ: component `True`, `FormConfig` `False`) |
| `component.read_only(Bool)` | `read-only` | review mode |
| `component.upload_base_url(String)` | `upload-base-url` | image upload base |
| `component.ui_schema(UiSchema)` | `ui-schema` | `with_ui_schema` (an `upload` survives only beside `ImageUploadWidget`, as in the parser) |
| `component.ui_schema_string(String)` | `ui-schema` | `with_ui_schema_json` |
| `component.locale(String)` | `locale` | `"en"` (default) / `"ru"` — see [Localization](../guides/localization.md) |
| `component.messages(Dict(Key, String))` | `messages` | `with_messages`, keys serialised via `key.to_string`; the set replaces any previous overrides |
| `component.messages_string(String)` | `messages` | raw JSON object of catalogue-name → text overrides |
| `component.on_submit(fn(Result(String, String)) -> msg)` | — | `formosh-submit` listener; `Ok(body)` on success / `Error(message)` on failure, decoded from the `{status, data\|error}` detail |
| `component.on_change(fn(Dict(String, Value)) -> msg)` | — | `formosh-change` listener; decodes `detail.values` into a real `Dict(String, Value)` |
| `component.on_validate(fn(Bool) -> msg)` | — | listens for `formosh-validate`, which is **never emitted** — a no-op today (see `ROADMAP.md`) |

See [Web Component](../guides/web-component.md) for the attribute table and
custom-event detail shapes.

## Public types

Defined in `formosh/schema/types.gleam` — import that module to use them
(see the [imports cheat-sheet](#imports-cheat-sheet) at the bottom).

### `Value` — the form data type

A single sum type represents every value a schema or form field can hold:

```gleam
pub type Value {
  StringValue(String)
  NumberValue(Float)
  IntegerValue(Int)
  BooleanValue(Bool)
  NullValue
  ArrayValue(List(Value))
  ObjectValue(List(#(String, Value)))   // order-preserving
}
```

`ObjectValue` carries a `List` of pairs, **not** a `Dict` — field order
matters for rendering and must round-trip through serialization.

### `FieldType` — JSON Schema primitive types

```gleam
pub type FieldType {
  StringType
  NumberType
  IntegerType
  BooleanType
  ArrayType
  ObjectType
  NullType
}
```

### `StringFormat`

```gleam
pub type StringFormat {
  DateFormat
  DateTimeFormat
  TimeFormat
  EmailFormat
  UriFormat
  UrlFormat
  UuidFormat
  PasswordFormat
  CustomFormat(String)
}
```

Maps to the HTML input `type` attribute in `string_field.get_input_type`
(`EmailFormat` → `email`, `UrlFormat` → `url`, `DateFormat` → `date`,
`TimeFormat` → `time`, `PasswordFormat` → `password`, `DateTimeFormat` →
`datetime-local`; `UriFormat`, `UuidFormat`, and `CustomFormat` fall back
to `text` — see the reachability caveat below for why `UriFormat` never
reaches it from a **parsed** schema).

> **Reachability caveat.** The parser's `format_decoder` produces
> `EmailFormat`, `UrlFormat`, `UuidFormat`, `DateFormat`, `TimeFormat`,
> `PasswordFormat`, and `CustomFormat` — but never `DateTimeFormat`, nor
> `UriFormat` (`"uri"` decodes to `UrlFormat` too, same as `"url"`, so a
> **parsed** schema never constructs `UriFormat`). `SchemaProperty` is a
> public type, though, so a hand-built one can still carry `UriFormat`,
> and it does reach both `get_input_type` (falling back to `text`) and
> `validator.gleam`'s `Some(UrlFormat) | Some(UriFormat)` arm — which
> isn't dead code, since the `UrlFormat` alternative drives it on every
> parsed `"url"`/`"uri"` schema; only the `UriFormat` alternative goes
> unused there. `format: "date-time"` is deliberately decoded to
> `CustomFormat("date-time")` instead (RFC 3339's mandatory UTC offset is
> incompatible with `<input type="datetime-local">`), so `DateTimeFormat`
> and its `get_input_type` mapping stay unreachable from a parsed schema
> too. Both gaps are tracked in `ROADMAP.md`. See [Widget
> Selection](widgets.md#html-input-type-from-format).

### `Widget` — widget overrides

```gleam
pub type Widget {
  ImageUploadWidget
  HiddenWidget
  SwipeReviewWidget
  CustomWidget(String)   // e.g. "textarea", "select", "radio", "password"
}
```

Driven by `ui:widget` in UiSchema — schema nodes carry no widget hint.
See [Widget Selection](widgets.md).

### `JsonSchema` and `SchemaProperty`

The parsed schema tree. `JsonSchema` is the root; `SchemaProperty` is one
field. Full field lists on the `SchemaProperty` and `JsonSchema` types in
`src/formosh/schema/types.gleam` — the relevant highlights:

- `SchemaProperty` carries `field_type`, `title`, `description`, `default`,
  `enum_values`, `one_of`, `any_of`, `ref`, the three constraint records,
  `items`, `properties` (order-preserving), `required`, `read_only`,
  `nullable`, and `conditionals`.
- `JsonSchema` adds the root-level `defs` (`$defs` / `definitions`),
  root `conditionals`, and root `all_of` (always `None` after parsing).

> **Breaking change (0.9.0).** `ArrayConstraints` gained a `unique_items: Bool`
> field, and Gleam requires every field in a record constructor or pattern
> match unless you use a `..` spread — so any code that builds or matches
> it without naming `unique_items` stops compiling on upgrade. Add
> `unique_items: False` (or the real value) at each call site, or switch to
> a `..` spread over an existing value.

> **Breaking change (0.11.0).** The deprecated `x-*` presentation extensions
> are removed; UiSchema is the only hint source. `SchemaProperty.addable`,
> `.removable` and `.render_hints` are gone, `resolver.merge_render_hints` is
> removed, and `ui_resolver.resolve_hints` takes `(ui_schema, field_path)`.
> `RenderHints.addable` / `.removable` are now `None` when the UiSchema sets
> nothing (previously `Some(True)` from the schema default) — custom
> renderers reading `ctx.hints` must treat `None` as enabled.
> Move each key into the UiSchema at the same path:
>
> | Removed | Use |
> |---|---|
> | `x-widget` | `ui:widget` |
> | `x-accept` | `ui:accept` |
> | `x-max-file-size` | `ui:maxFileSize` |
> | `x-addable` | `ui:addable` |
> | `x-removable` | `ui:removable` |
>
> Hints on a `$defs` entry or `allOf` member no longer reach every `$ref`
> site — UiSchema is per path, so repeat the entry for each field. For
> `<formosh-form>`, hints travel in the `ui-schema` attribute
> (`component.ui_schema` / `component.ui_schema_string`), not in `schema`.
> A schema that still carries these keys (or `ui:*` keys on schema nodes)
> parses, and `formosh.from_json_string*` / the `schema` attribute log one
> `console.warn` listing their JSON-pointer paths; `parser.parse_schema`
> stays pure.
> Added: `serializer.ui_schema_to_json` (typed `UiSchema` → JSON, used by
> `component.ui_schema`), `parser.parse_schema_with_warning` (parse result
> plus the warn text, from one JSON parse) and `parser.retired_extension_paths`
> (the `x-*` detector).

You normally don't construct these by hand — you parse them from JSON and
mutate via the builder. But if you want to synthesize a schema
programmatically, `types.empty_property()` and `types.empty_hints()` give
you the defaults.

### `FormConfig`

The builder state. Fields mirror the `with_*` functions:

```gleam
pub type FormConfig {
  FormConfig(
    schema: JsonSchema,
    submit_config: SubmitConfig,
    show_errors_on_change: Bool,
    show_readonly_fields: Bool,
    initial_values: Dict(String, Value),
    ui_schema: UiSchema,
    validator: Option(Validator(FormModel)),
    messages: i18n.Messages,
  )
}
```

`SubmitConfig` is defined in `formosh/form/model` and has three
variants: `NoSubmit`, `HttpSubmit(url, method, headers)`,
`CustomSubmit(handler)`.

> **Breaking change (0.9.0).** `ArrayFieldEvent` (in `formosh/form/widget_msg`,
> reached via `FormMsg.WidgetEvent`) gained a `ToggleOption(path, value)`
> variant — the checkbox-group toggle, resolved in `update` against the
> current value and the schema's options. `FormMsg` itself is unchanged;
> only an exhaustive `case` over `ArrayFieldEvent` without a `_ ->`
> catch-all stops compiling on upgrade.

### `UiSchema` and `UiProperty`

Presentation hints parallel to the JSON Schema. See the full field list in
`src/formosh/schema/ui_schema.gleam` — every field is an optional override
(widget, options, order, placeholder, help, autofocus, disabled, readonly,
title, description, addable, removable, orderable, upload, properties,
items, layout). `layout` arranges the container's own children into `Row` /
`Group` nodes instead of the default flat list — see [Layout with
`ui:layout`](ui-schema.md#layout-with-uilayout).

```gleam
pub type LayoutNode {
  LeafNode(name: String)
  RowNode(elements: List(LayoutNode))
  GroupNode(label: Option(String), elements: List(LayoutNode))
}
```

> **Breaking change (0.8.8).** `UiSchema` and `UiProperty` both gained this `layout`
> field, and Gleam requires every field in a record constructor or pattern
> match unless you use a `..` spread — so any code that builds or matches
> either type without naming `layout` stops compiling on upgrade. This
> applies to labelled construction (`UiSchema(properties: …, order: …)`)
> exactly as it does to positional. Add `layout: None` (or a real layout) at
> each call site, or switch to a `..` spread over `empty_ui_schema()` /
> `empty_ui_property()`.

`serializer.ui_schema_to_json(UiSchema) -> json.Json` is the inverse of
`ui_parser.parse`: only set fields are emitted (`empty_ui_schema()` → `{}`),
and `ui_parser.parse(json.to_string(ui_schema_to_json(x))) == Ok(x)` for any
`x` the parser can produce. `component.ui_schema` sets the `ui-schema`
attribute from it.

### `ValidationError`

```gleam
// from formosh/validation/error
pub type ValidationError {
  ValidationError(field: FieldPath, message: String, rule: String)
}
```

`field` is a `FieldPath` (`List(PathSegment)`) — `PropertySegment(String)`
for object keys, `ArraySegment(Int)` for array indices. Produced by both
schema validation and custom validators.

> **Breaking change (0.9.0).** `formosh/validation/error.is_array_length`
> was renamed `is_array_level` (it now also covers `uniqueItems`), with no
> alias left behind, and `formosh/validation/messages.ValidationFailure`
> gained a `UniqueItems` variant. Rename the calls; an exhaustive `case`
> over `ValidationFailure` without a `_ ->` catch-all stops compiling on
> upgrade.

### `ParseError`

```gleam
pub type ParseError {
  InvalidJson(String)
  MissingField(String)
  InvalidType(String)
  UnexpectedValue(String)
  DecodingError(List(decode.DecodeError))
  UnsatisfiableSchema(String)   // #/path/to/node breadcrumb in message
}
```

`UnsatisfiableSchema` is returned when a merge validates nothing — an
`allOf` composition or a single-survivor `anyOf` collapse (conflicting
`type`s or crossed bounds), or `minItems`/`maxItems` beside a `$ref` that
cross the definition's once both are normalized — rather than silently
producing a schema that rejects everything. Which crossed
`minItems`/`maxItems` fail and which are normalized:
[Array structure](schema-keywords.md#array-structure).

> **Breaking change (0.9.0).** `formosh/schema/resolver.ResolveError`
> gained an `UnsatisfiableSchema(String)` variant for the `$ref` case
> above; an exhaustive `case` over `ResolveError` without a `_ ->`
> catch-all stops compiling on upgrade.

## Imports cheat-sheet

Gleam has no re-export mechanism, so — apart from `formosh.ParseError`,
which is a type **alias** defined in `src/formosh.gleam` — every type and
constructor must be imported from its defining module. `formosh.StringValue`
or `formosh.FormModel` will **not** compile:

| You need | Import |
|----------|--------|
| `Value` + constructors (`StringValue`, …), `JsonSchema`, `Widget`, `StringFormat`, `ParseError` | `formosh/schema/types` |
| `FormModel`, `FormMsg`, `SubmitConfig` (`NoSubmit`, `HttpSubmit`, `CustomSubmit`) | `formosh/form/model` |
| `FieldPath`, `PropertySegment`, `ArraySegment`, `get_at_path` | `formosh/form/path` |
| `ValidationError` | `formosh/validation/error` |
| `UiSchema` | `formosh/schema/ui_schema` |
| `LayoutNode` + constructors (`LeafNode`, `RowNode`, `GroupNode`) | `formosh/schema/ui_schema` |
| `value_to_json` | `formosh/form/json_utils` |
| `Locale` + constructors (`En`, `Ru`), `Messages`, `default()` | `formosh/i18n` |
| `Key` + variants (`FormSubmit`, `ValidationRequired`, …) | `formosh/i18n/key` |

(Ergonomic wrapper constructors on the root module are a candidate
improvement — see `ROADMAP.md`.)
