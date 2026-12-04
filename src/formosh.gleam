// Main module for Formosh - JSON Schema based form generator

import formosh/ffi/console
import formosh/form/model.{
  type FormModel, type FormMsg, type SubmitConfig, CustomSubmit, HttpSubmit,
  NoSubmit,
}
import formosh/form/update
import formosh/form/view
import formosh/i18n
import formosh/i18n/key.{type Key}
import formosh/schema/parser
import formosh/schema/types.{type JsonSchema, type Value}
import formosh/schema/ui_parser
import formosh/schema/ui_schema.{type UiSchema, empty_ui_schema}
import formosh/validation/cross_validator.{type Validator}
import formosh/validation/error
import gleam/dict.{type Dict}
import gleam/option
import gleam/result
import lustre
import lustre/effect

/// Re-export of `types.ParseError` so users of `with_ui_schema_json` /
/// `parse_ui_schema` can refer to the error type without importing
/// `formosh/schema/types` directly.
pub type ParseError =
  types.ParseError

/// Configuration options for creating a form.
///
/// This type contains all the configuration needed to create a form,
/// including the schema and submission handling.
pub type FormConfig {
  FormConfig(
    schema: JsonSchema,
    submit_config: SubmitConfig,
    /// Whether to show validation errors immediately or only after blur
    show_errors_on_change: Bool,
    /// Whether to display readOnly fields (default: False - hidden)
    show_readonly_fields: Bool,
    /// Initial values to populate the form with
    initial_values: Dict(String, Value),
    /// Presentation settings parallel to `schema`
    ui_schema: UiSchema,
    /// Optional cross-field custom validator
    validator: option.Option(Validator(FormModel)),
    /// Built-in UI strings + validation texts (locale + host overrides)
    messages: i18n.Messages,
  )
}

/// Create a form configuration with default settings.
/// 
/// This is a convenience function for creating a basic form configuration
/// with sensible defaults.
/// 
/// ## Parameters
/// - `schema`: The JSON Schema definition for the form
/// 
/// ## Returns
/// A FormConfig with default settings (no submission handler)
///
/// ## Example
/// ```gleam
/// let config = formosh.config(schema)
///   |> formosh.with_submit_url("https://api.example.com/submit")
/// ```
pub fn config(schema: JsonSchema) -> FormConfig {
  FormConfig(
    schema: schema,
    submit_config: NoSubmit,
    show_errors_on_change: False,
    show_readonly_fields: False,
    initial_values: dict.new(),
    ui_schema: empty_ui_schema(),
    validator: option.None,
    messages: i18n.default(),
  )
}

/// Add an HTTP submission handler to the form configuration.
/// 
/// ## Parameters
/// - `config`: The form configuration to update
/// - `url`: The URL to submit the form to
/// 
/// ## Returns
/// Updated FormConfig with HTTP submission
pub fn with_submit_url(config: FormConfig, url: String) -> FormConfig {
  FormConfig(
    ..config,
    submit_config: HttpSubmit(url: url, method: "POST", headers: [
      #("Content-Type", "application/json"),
    ]),
  )
}

/// Add an HTTP submission handler with custom method and headers.
/// 
/// ## Parameters
/// - `config`: The form configuration to update
/// - `url`: The URL to submit the form to
/// - `method`: HTTP method (GET, POST, PUT, etc.)
/// - `headers`: List of HTTP headers
/// 
/// ## Returns
/// Updated FormConfig with custom HTTP submission
pub fn with_http_submit(
  config: FormConfig,
  url: String,
  method: String,
  headers: List(#(String, String)),
) -> FormConfig {
  FormConfig(
    ..config,
    submit_config: HttpSubmit(url: url, method: method, headers: headers),
  )
}

/// Add a custom submission handler function.
/// 
/// ## Parameters
/// - `config`: The form configuration to update
/// - `handler`: Function that processes form submission
/// 
/// ## Returns
/// Updated FormConfig with custom submission handler
pub fn with_custom_submit(
  config: FormConfig,
  handler: fn(model.FormModel) -> Result(String, String),
) -> FormConfig {
  FormConfig(..config, submit_config: CustomSubmit(handler: handler))
}

/// Configure whether to show validation errors immediately on change.
///
/// ## Parameters
/// - `config`: The form configuration to update
/// - `show`: Whether to show errors on change (true) or only on blur (false)
///
/// ## Returns
/// Updated FormConfig with error display setting
pub fn with_show_errors_on_change(config: FormConfig, show: Bool) -> FormConfig {
  FormConfig(..config, show_errors_on_change: show)
}

/// Configure whether to show readOnly fields in the form.
///
/// By default, readOnly fields are hidden from the user. When enabled,
/// they are displayed as readonly inputs that cannot be edited.
///
/// ## Parameters
/// - `config`: The form configuration to update
/// - `show`: Whether to show readOnly fields (true) or hide them (false)
///
/// ## Returns
/// Updated FormConfig with readOnly display setting
pub fn with_show_readonly_fields(config: FormConfig, show: Bool) -> FormConfig {
  FormConfig(..config, show_readonly_fields: show)
}

/// Set initial values for form fields.
///
/// These values will be used to pre-populate form fields, including
/// readOnly fields that are filled programmatically.
///
/// ## Parameters
/// - `config`: The form configuration to update
/// - `values`: Dictionary of field names to their initial values
///
/// ## Returns
/// Updated FormConfig with initial values
///
/// ## Example
/// ```gleam
/// let config = formosh.config(schema)
///   |> formosh.with_initial_values(dict.from_list([
///     #("patient_id", StringValue("12345")),
///     #("study_date", StringValue("2024-01-15")),
///   ]))
/// ```
pub fn with_initial_values(
  config: FormConfig,
  values: Dict(String, Value),
) -> FormConfig {
  FormConfig(..config, initial_values: values)
}

/// Attach a parsed `UiSchema` to the form configuration.
///
/// UiSchema separates presentation hints (widgets, ordering, placeholders,
/// help text, etc.) from the JSON Schema data definition.
pub fn with_ui_schema(config: FormConfig, ui_schema: UiSchema) -> FormConfig {
  FormConfig(..config, ui_schema: ui_schema)
}

/// Attach a `UiSchema` to the form configuration from a JSON string.
///
/// Returns `Error(ParseError)` if the string is not valid JSON or does
/// not describe a UiSchema.
pub fn with_ui_schema_json(
  config: FormConfig,
  json_string: String,
) -> Result(FormConfig, ParseError) {
  use ui <- result.map(ui_parser.parse(json_string))
  FormConfig(..config, ui_schema: ui)
}

/// Parse a UiSchema JSON string into a `UiSchema` value.
///
/// Convenience re-export of `ui_parser.parse` for callers that work with
/// the public formosh API only.
pub fn parse_ui_schema(json_string: String) -> Result(UiSchema, ParseError) {
  ui_parser.parse(json_string)
}

/// Attach a cross-field custom validator to the form.
///
/// The validator receives the full `FormModel` after the schema-driven
/// validation passes have completed, and returns a list of additional
/// per-field errors. These errors gate submission (`can_submit`) just like
/// schema errors, and are shown in the UI only for fields the user has
/// already touched.
///
/// Use this for rules JSON Schema cannot express — e.g. "sum of category
/// limits ≤ total limit", "end date > start date".
///
/// ## Behavior
///
/// - **Triggered on every value change.** For large forms with expensive
///   validators (e.g. JS validators that serialise the whole values tree
///   to JSON on every keystroke), consider the performance cost.
/// - **Skipped while `touched_fields` is empty.** This prevents pre-touch
///   errors from invisibly blocking submit before the user has interacted.
/// - **Errors on unknown paths are dropped** (with a console warning).
///   Returning `ValidationError(field: [], ...)` is also dropped.
/// - **Schema errors take precedence.** If a field already has a schema
///   error, the cross-field error for the same field is suppressed until
///   the schema error clears.
///
/// ## Example
/// ```gleam
/// import formosh/form/path.{PropertySegment}
/// import formosh/validation/error.{ValidationError}
///
/// fn check_sum(m: FormModel) -> List(ValidationError) {
///   case sum_categories(m) > total_limit(m) {
///     True -> [ValidationError(
///       field: [PropertySegment("total_limit")],
///       message: "Sum of categories exceeds total",
///       rule: "custom",
///     )]
///     False -> []
///   }
/// }
///
/// formosh.config(schema) |> formosh.with_validator(check_sum)
/// ```
pub fn with_validator(
  config: FormConfig,
  validator: fn(FormModel) -> List(error.ValidationError),
) -> FormConfig {
  FormConfig(..config, validator: option.Some(cross_validator.pure(validator)))
}

/// Set the locale for built-in UI strings and validation messages.
///
/// Locales are typed (`i18n.En` / `i18n.Ru`); `En` is the default. Validation
/// errors carry materialised text, so changing the locale after errors exist
/// requires re-validation (the web component does this automatically).
pub fn with_locale(config: FormConfig, locale: i18n.Locale) -> FormConfig {
  FormConfig(..config, messages: i18n.with_locale(config.messages, locale))
}

/// Replace the whole per-key override set for built-in UI strings.
///
/// Overrides beat the locale dictionary. Keys are typed
/// (`formosh/i18n/key.Key`); templated messages keep their `{name}`
/// placeholders, which are substituted at render time.
pub fn with_messages(
  config: FormConfig,
  overrides: dict.Dict(Key, String),
) -> FormConfig {
  FormConfig(
    ..config,
    messages: i18n.with_overrides(config.messages, overrides),
  )
}

/// Create a form application from a JSON Schema definition.
/// 
/// This is the main entry point for creating forms. It takes a parsed JSON Schema
/// and returns a FormApp that can be converted to a Lustre application.
/// 
/// ## Example
/// ```gleam
/// let schema = JsonSchema(...)
/// let app = formosh.from_schema(schema)
/// lustre.start(app, "#form-container", Nil)
/// ```
pub fn from_schema(schema: JsonSchema) -> lustre.App(Nil, FormModel, FormMsg) {
  let default_config = config(schema)
  from_config(default_config)
}

/// Create a form application from a configuration.
/// 
/// This function creates a form with custom configuration including
/// submission handling and display options.
/// 
/// ## Parameters
/// - `config`: The form configuration
/// 
/// ## Returns
/// A Lustre application ready to be started
/// 
/// ## Example
/// ```gleam
/// let config = formosh.config(schema)
///   |> formosh.with_submit_url("https://api.example.com/submit")
/// let app = formosh.from_config(config)
/// lustre.start(app, "#form-container", Nil)
/// ```
pub fn from_config(config: FormConfig) -> lustre.App(Nil, FormModel, FormMsg) {
  create_form_with_config(config)
}

/// Build the initial `FormModel` for a configuration without starting a
/// Lustre app — the headless embedding path. `from_config` initializes
/// its app with exactly this model.
pub fn init_model(config: FormConfig) -> FormModel {
  let initial =
    model.init_with_full_config(
      config.schema,
      option.Some(config.submit_config),
      config.show_readonly_fields,
      config.initial_values,
      config.ui_schema,
    )
  model.FormModel(
    ..initial,
    validator: config.validator,
    messages: config.messages,
  )
}

fn create_form_with_config(
  config: FormConfig,
) -> lustre.App(Nil, FormModel, FormMsg) {
  lustre.application(
    fn(_) { #(init_model(config), effect.none()) },
    update.update,
    view.view,
  )
}

/// Create a form application from a JSON Schema string.
/// 
/// This is a convenience function that combines JSON parsing and form creation.
/// It takes a JSON string containing a valid JSON Schema and returns either
/// a FormApp or a parsing error.
/// 
/// ## Parameters
/// - `json_string`: A valid JSON string containing a JSON Schema definition
/// 
/// ## Returns
/// - `Ok(lustre.App)` if the JSON was valid and could be converted to a form
/// - `Error(ParseError)` if the JSON was invalid or couldn't be parsed
/// 
/// ## Example
/// ```gleam
/// let json = "{\"title\": \"My Form\", \"type\": \"object\", ...}"
/// case formosh.from_json_string(json) {
///   Ok(app) -> lustre.start(app, "#form-container", Nil)
///   Error(parse_error) -> // Handle parsing error
/// }
/// ```
pub fn from_json_string(
  json_string: String,
) -> Result(lustre.App(Nil, FormModel, FormMsg), ParseError) {
  case parse_schema_warning(json_string) {
    Ok(schema) -> Ok(from_schema(schema))
    Error(err) -> Error(err)
  }
}

/// Create a form application from a JSON string with configuration.
/// 
/// Combines JSON parsing with custom configuration options.
/// 
/// ## Parameters
/// - `json_string`: A valid JSON string containing a JSON Schema definition
/// - `submit_config`: Submission configuration for the form
/// 
/// ## Returns
/// - `Ok(lustre.App)` if successful
/// - `Error(ParseError)` if JSON parsing fails
pub fn from_json_string_with_config(
  json_string: String,
  submit_config: SubmitConfig,
) -> Result(lustre.App(Nil, FormModel, FormMsg), ParseError) {
  case parse_schema_warning(json_string) {
    Ok(schema) -> {
      let form_config =
        FormConfig(..config(schema), submit_config: submit_config)
      Ok(from_config(form_config))
    }
    Error(err) -> Error(err)
  }
}

fn parse_schema_warning(json_string: String) -> Result(JsonSchema, ParseError) {
  let #(parsed, warning) = parser.parse_schema_with_warning(json_string)
  let _ = option.map(warning, console.warn)
  parsed
}

/// Get all current form values as a hierarchical Value tree.
///
/// **BREAKING CHANGE.** Previously returned `Dict(String, Value)`. The
/// model now stores a single `Value` (always `ObjectValue` at the root),
/// so this returns the tree directly. Use `path.get_at_path` for typed
/// access or `json_utils.value_to_json` for serialisation.
///
/// ## Parameters
/// - `model`: The form model
pub fn get_values(model: model.FormModel) -> types.Value {
  model.values
}
