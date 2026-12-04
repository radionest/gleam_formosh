//// Message catalogue for every built-in UI string formosh renders.
////
//// Lookup order: host override → locale dictionary (`en` is the default
//// locale). Locale dictionaries are exhaustive `case`s over
//// `i18n/key.Key`, so a new key cannot compile until every locale and the
//// docs table cover it — the English fallback cannot miss.
////
//// Placeholders use `{name}` tokens (`{min}`, `{max}`, `{n}`, …) and are
//// substituted at render time by `tf`; an override keeps its placeholders
//// verbatim and an unknown one renders as-is.

import formosh/ffi/dynamic_object
import formosh/i18n/en
import formosh/i18n/key.{type Key}
import formosh/i18n/ru
import formosh/schema/types.{type ParseError, InvalidJson, UnexpectedValue}
import gleam/dict.{type Dict}
import gleam/dynamic.{type Dynamic}
import gleam/dynamic/decode
import gleam/json
import gleam/list
import gleam/option.{type Option, None, Some}
import gleam/string

pub type Locale {
  En
  Ru
}

/// Immutable lookup set: which locale dictionary to fall back to plus the
/// host's per-key overrides on top of it.
pub opaque type Messages {
  Messages(locale: Locale, overrides: Dict(Key, String))
}

/// English, no overrides — the initial state of every form.
pub fn default() -> Messages {
  Messages(locale: En, overrides: dict.new())
}

/// A pure locale switch with no overrides.
pub fn for_locale(locale: Locale) -> Messages {
  Messages(locale: locale, overrides: dict.new())
}

/// Switch the fallback locale; overrides survive the change.
pub fn with_locale(messages: Messages, locale: Locale) -> Messages {
  Messages(..messages, locale: locale)
}

/// Replace the whole override set (`dict.new()` clears it).
pub fn with_overrides(
  messages: Messages,
  overrides: Dict(Key, String),
) -> Messages {
  Messages(..messages, overrides: overrides)
}

/// Text for a key: override first, then the locale dictionary.
pub fn t(messages: Messages, k: Key) -> String {
  case dict.get(messages.overrides, k) {
    Ok(text) -> text
    Error(_) ->
      case messages.locale {
        En -> en.t(k)
        Ru -> ru.t(k)
      }
  }
}

/// `t` plus `{name}` placeholder substitution. Unknown placeholders —
/// including those an override kept verbatim — render as-is.
pub fn tf(messages: Messages, k: Key, params: List(#(String, String))) -> String {
  list.fold(params, t(messages, k), fn(text, param) {
    string.replace(text, "{" <> param.0 <> "}", param.1)
  })
}

/// Parse the web component's `messages` attribute: a JSON object mapping
/// canonical key names (`"validation.minLength"`) to texts.
///
/// An empty string or `null` parses to an empty override set. Unknown key
/// names and non-string values are skipped and named in the warning; bad
/// JSON is a hard `Error(ParseError)` (the attribute is ignored).
pub fn parse_with_warning(
  json_string: String,
) -> #(Result(Dict(Key, String), ParseError), Option(String)) {
  case string.trim(json_string) {
    "" | "null" -> #(Ok(dict.new()), None)
    _ ->
      case json.parse(json_string, decode.dynamic) {
        Error(err) -> #(Error(json_error_to_parse_error(err)), None)
        Ok(dyn) ->
          case dynamic_object.entries(dyn) {
            Error(_) -> #(
              Error(UnexpectedValue("messages must be a JSON object")),
              None,
            )
            Ok(entries) -> {
              let #(overrides, skipped) = collect_overrides(entries)
              #(Ok(overrides), skipped_warning(skipped))
            }
          }
      }
  }
}

fn collect_overrides(
  entries: List(#(String, Dynamic)),
) -> #(Dict(Key, String), List(String)) {
  list.fold(entries, #(dict.new(), []), fn(acc, entry) {
    let #(overrides, skipped) = acc
    let #(name, value) = entry
    case key.from_string(name), decode.run(value, decode.string) {
      Ok(k), Ok(text) -> #(dict.insert(overrides, k, text), skipped)
      _, _ -> #(overrides, list.append(skipped, [name]))
    }
  })
}

fn skipped_warning(skipped: List(String)) -> Option(String) {
  case skipped {
    [] -> None
    _ ->
      Some(
        "formosh: messages: skipped unknown keys and non-string values: "
        <> string.join(skipped, ", "),
      )
  }
}

fn json_error_to_parse_error(err: json.DecodeError) -> ParseError {
  case err {
    json.UnableToDecode(errors) -> types.DecodingError(errors)
    json.UnexpectedEndOfInput -> InvalidJson("Unexpected end of input")
    json.UnexpectedByte(byte) -> InvalidJson("Unexpected byte: " <> byte)
    json.UnexpectedSequence(seq) -> InvalidJson("Unexpected sequence: " <> seq)
  }
}
