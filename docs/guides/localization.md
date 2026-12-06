---
type: guide
title: "Localization"
description: "Built-in UI strings and validation messages: the locale attribute and with_locale builder, per-key overrides, placeholders, and the full 60-key catalogue."
---

# Localization

Every user-facing string Formosh renders itself — form buttons, widget
labels, submit results, validation messages — lives in one message
catalogue instead of being inlined in renderers. A catalogue lookup is
keyed by a typed key (`formosh/i18n/key.Key`), and each locale is an
exhaustive dictionary over those keys. Two dictionaries ship: English
(the default) and a Russian one, shipped as a draft. On top of the
dictionary you can set per-key **overrides** — enough to fix a wording or
add a language of your own without forking the library.

## What gets translated

- The form footer: Submit, Submitting…, Reset.
- Array Add/Remove button labels.
- Boolean Yes/No radio labels.
- The select dropdown's empty-option placeholder.
- Image-upload texts (button and alt texts, upload error texts).
- Swipe-review texts (Back, Mark remaining as…, All zones reviewed, the
  Yes/No/Skip answer defaults, Hide answered).
- Union branch-chooser fallback labels (`Option 2`, the type names) —
  used when a branch carries no `title`.
- The "Waiting for schema…" placeholder.
- Submit result and submit error texts.
- All 19 validation messages (`required`, `minLength`, bounds, formats,
  array constraints…).

The catalogue has 60 keys; the full table is [below](#the-message-catalogue).

## Entry points

### Gleam — `with_locale` / `with_messages`

```gleam
import formosh
import formosh/i18n
import formosh/i18n/key
import gleam/dict

let app =
  formosh.config(schema)
  |> formosh.with_locale(i18n.Ru)                     // dictionary switch
  |> formosh.with_messages(dict.from_list([           // per-key overrides
    #(key.ValidationRequired, "Обязательное поле"),
  ]))
  |> formosh.from_config()
```

The locale is typed — `i18n.En` / `i18n.Ru`, not a string. `with_messages`
**replaces** the whole override set; an empty dict clears it. Overrides
beat the locale dictionary, and they survive a later `with_locale`.
Both builders are config-time: set them before `from_config`. There is no
library-side message that flips the language of a running app — see
[Changing language at runtime](#changing-language-at-runtime).

### Web component — `locale` / `messages` attributes

```html
<formosh-form
  schema='…'
  locale="ru"
  messages='{"validation.required": "Обязательное поле"}'>
</formosh-form>
```

- `locale` accepts `"en"` (default) and `"ru"`. An unknown value logs a
  `console.warn` and falls back to English; removing the attribute
  restores English.
- `messages` is a JSON object mapping canonical key names
  (`"validation.minLength"`) to texts. It **replaces** the whole override
  set; removing the attribute or passing `{}` / `null` clears the
  overrides. Malformed JSON logs a `console.error` and the attribute is
  ignored — the previous overrides stay. Unknown key names and non-string
  values are skipped, with the skipped names listed in a `console.warn`.

### Lustre helpers — `component.locale` / `component.messages`

When embedding via [`component.element`](web-component.md#programmatic-use-inside-lustre--componentelement),
the same knobs exist as attribute helpers:

```gleam
import formosh/component
import formosh/i18n/key
import gleam/dict

component.element([
  component.schema(my_schema),
  component.locale("ru"),
  component.messages(dict.from_list([
    #(key.FormSubmit, "Send"),
  ])),
])
```

`component.messages` takes typed keys and serialises them via
`key.to_string`; `component.messages_string` takes the raw JSON string.

## The message catalogue

Keys are grouped by where the string appears. The **JSON name** is the
canonical key for the `messages` attribute; the **Key variant** is the
Gleam constructor for `with_messages` / `component.messages`. The **ru**
column lists the shipped Russian dictionary, which is a draft.

### Form chrome, array, boolean, select, image, collapse (12)

| JSON name | Key variant | Params | en | ru |
|---|---|---|---|---|
| `form.submit` | `FormSubmit` | | Submit | Отправить |
| `form.submitting` | `FormSubmitting` | | Submitting... | Отправка... |
| `form.reset` | `FormReset` | | Reset | Сбросить |
| `array.add` | `ArrayAdd` | | Add item | Добавить элемент |
| `array.remove` | `ArrayRemove` | | Remove | Удалить |
| `boolean.true` | `BooleanTrue` | | Yes | Да |
| `boolean.false` | `BooleanFalse` | | No | Нет |
| `select.placeholder` | `SelectPlaceholder` | | Select an option... | Выберите вариант... |
| `image.add` | `ImageAdd` | | Add photo | Добавить фото |
| `image.altUploaded` | `ImageAltUploaded` | | Uploaded image | Загруженное изображение |
| `image.altUploading` | `ImageAltUploading` | | Uploading... | Загрузка... |
| `collapse.completed` | `CollapseCompleted` | | Collapse completed | Сворачивать заполненные |

### Swipe review (7)

| JSON name | Key variant | Params | en | ru |
|---|---|---|---|---|
| `swipe.back` | `SwipeBack` | | ← Back | ← Назад |
| `swipe.fillRemaining` | `SwipeFillRemaining` | `{label}` | Mark remaining as "{label}" | Отметить оставшиеся как «{label}» |
| `swipe.allReviewed` | `SwipeAllReviewed` | | All zones reviewed | Все зоны просмотрены |
| `swipe.answerYes` | `SwipeAnswerYes` | | Yes | Да |
| `swipe.answerNo` | `SwipeAnswerNo` | | No | Нет |
| `swipe.answerSkip` | `SwipeAnswerSkip` | | Skip | Пропустить |
| `swipe.hideAnswered` | `SwipeHideAnswered` | | Hide answered | Скрывать отвеченные |

### Union branch chooser (8)

| JSON name | Key variant | Params | en | ru |
|---|---|---|---|---|
| `union.option` | `UnionOption` | `{n}` | Option {n} | Вариант {n} |
| `union.type.string` | `UnionTypeString` | | String | Строка |
| `union.type.number` | `UnionTypeNumber` | | Number | Число |
| `union.type.integer` | `UnionTypeInteger` | | Integer | Целое число |
| `union.type.boolean` | `UnionTypeBoolean` | | Boolean | Логическое значение |
| `union.type.object` | `UnionTypeObject` | | Object | Объект |
| `union.type.array` | `UnionTypeArray` | | Array | Массив |
| `union.type.null` | `UnionTypeNull` | | Null | Null |

### Component state, upload (4)

| JSON name | Key variant | Params | en | ru |
|---|---|---|---|---|
| `component.waitingForSchema` | `ComponentWaitingForSchema` | | Waiting for schema... | Ожидание схемы... |
| `upload.tooLarge` | `UploadTooLarge` | `{size}` `{max}` | File too large: {size}MB (max {max}MB) | Файл слишком большой: {size} МБ (макс. {max} МБ) |
| `upload.failed` | `UploadFailed` | `{status}` | Upload failed: {status} | Ошибка загрузки: {status} |
| `upload.missingUrl` | `UploadMissingUrl` | | Server response missing 'url' field | В ответе сервера отсутствует поле 'url' |

The image-upload widget's JavaScript FFI reports errors as codes with a
details list instead of English text: `tooLarge` carries the file and max
sizes in MB, `failed` the HTTP status, `missingUrl` nothing, and `other`
the raw error message. `update.format_upload_error` maps each code to its
`upload.*` key and substitutes the details from the catalogue at the
`create_upload_effect` boundary; `other` — and any unknown code — passes
the raw message through verbatim. Overriding `upload.failed` or
`upload.missingUrl` changes the text on the widget's error card.
`upload.tooLarge` is formatted the same way but never reaches the screen:
an oversized file is rejected before an upload starts, so the widget has
nowhere to show the error.

### Submit result (10)

| JSON name | Key variant | Params | en | ru |
|---|---|---|---|---|
| `submit.validated` | `SubmitValidated` | | Form validated successfully | Форма успешно прошла проверку |
| `submit.getNotSupported` | `SubmitGetNotSupported` | | GET method not yet supported | Метод GET пока не поддерживается |
| `submit.unsupportedMethod` | `SubmitUnsupportedMethod` | `{method}` | Unsupported HTTP method: {method} | Неподдерживаемый HTTP-метод: {method} |
| `submit.serverError` | `SubmitServerError` | `{body}` | Server error: {body} | Ошибка сервера: {body} |
| `submit.httpError` | `SubmitHttpError` | `{body}` | HTTP error: {body} | HTTP-ошибка: {body} |
| `submit.networkError` | `SubmitNetworkError` | | Network connection failed | Ошибка сети |
| `submit.invalidUrl` | `SubmitInvalidUrl` | `{url}` | Invalid URL: {url} | Некорректный URL: {url} |
| `submit.invalidResponse` | `SubmitInvalidResponse` | | Invalid response format | Некорректный формат ответа |
| `submit.badBody` | `SubmitBadBody` | | Invalid request body format | Некорректный формат тела запроса |
| `submit.unexpectedResponse` | `SubmitUnexpectedResponse` | `{body}` | Unexpected response: {body} | Неожиданный ответ: {body} |

### Validation (19)

| JSON name | Key variant | Params | en | ru |
|---|---|---|---|---|
| `validation.required` | `ValidationRequired` | | This field is required | Это обязательное поле |
| `validation.imageRequired` | `ValidationImageRequired` | | At least one image is required | Требуется хотя бы одно изображение |
| `validation.invalidImageUpload` | `ValidationInvalidImageUpload` | | Invalid image upload value | Некорректное значение загрузки изображения |
| `validation.minLength` | `ValidationMinLength` | `{min}` | Must be at least {min} characters | Длина должна быть не менее {min} символов |
| `validation.maxLength` | `ValidationMaxLength` | `{max}` | Must be at most {max} characters | Длина должна быть не более {max} символов |
| `validation.invalidEmail` | `ValidationInvalidEmail` | | Invalid email address | Некорректный адрес электронной почты |
| `validation.invalidUrl` | `ValidationInvalidUrl` | | Invalid URL | Некорректный URL |
| `validation.invalidType` | `ValidationInvalidType` | `{expected}` | Must be a {expected} | Должно быть {expected} |
| `validation.invalidBoolean` | `ValidationInvalidBoolean` | | Must be true or false | Допустимы только true или false |
| `validation.minimum` | `ValidationMinimum` | `{min}` | Must be at least {min} | Должно быть не менее {min} |
| `validation.maximum` | `ValidationMaximum` | `{max}` | Must be at most {max} | Должно быть не более {max} |
| `validation.exclusiveMinimum` | `ValidationExclusiveMinimum` | `{min}` | Must be greater than {min} | Должно быть больше {min} |
| `validation.exclusiveMaximum` | `ValidationExclusiveMaximum` | `{max}` | Must be less than {max} | Должно быть меньше {max} |
| `validation.multipleOf` | `ValidationMultipleOf` | `{multiple}` | Must be a multiple of {multiple} | Должно быть кратно {multiple} |
| `validation.invalidEnum` | `ValidationInvalidEnum` | | Value is not one of the allowed options | Значение не входит в список допустимых вариантов |
| `validation.patternMismatch` | `ValidationPatternMismatch` | | Does not match the required format | Не соответствует требуемому формату |
| `validation.minItems` | `ValidationMinItems` | `{min}` | At least {min} item(s) required | Требуется не менее {min} элементов |
| `validation.maxItems` | `ValidationMaxItems` | `{max}` | At most {max} item(s) allowed | Допускается не более {max} элементов |
| `validation.uniqueItems` | `ValidationUniqueItems` | | Items must be unique | Элементы должны быть уникальными |

## Lookup order

For every rendered string, Formosh looks up:

1. **The host override** — set via `with_messages` / the `messages`
   attribute.
2. **The locale's dictionary** — English by default, Russian after
   `with_locale(i18n.Ru)` / `locale="ru"`.

Each locale dictionary is an exhaustive `case` over every key — a new key
fails to compile until every locale covers it — so the lookup always
finds text and no English fallback is needed. Switching the locale keeps
the overrides.

## Placeholders

Templated keys carry `{name}` placeholders, substituted at render time:

| Placeholder | Keys | Value |
|---|---|---|
| `{min}` | `validation.minLength`, `validation.minimum`, `validation.exclusiveMinimum`, `validation.minItems` | the schema bound |
| `{max}` | `validation.maxLength`, `validation.maximum`, `validation.exclusiveMaximum`, `validation.maxItems`, `upload.tooLarge` | the schema bound (or upload cap) |
| `{n}` | `union.option` | 1-based branch number |
| `{expected}` | `validation.invalidType` | the schema's type string — passed through, not translated |
| `{multiple}` | `validation.multipleOf` | the `multipleOf` value |
| `{method}` | `submit.unsupportedMethod` | the HTTP method |
| `{body}` | `submit.serverError`, `submit.httpError`, `submit.unexpectedResponse` | the response body |
| `{url}` | `submit.invalidUrl` | the URL that failed to parse |
| `{size}` | `upload.tooLarge` | the file size in MB |
| `{status}` | `upload.failed` | the HTTP status |
| `{label}` | `swipe.fillRemaining` | the branch label from `ui:options` |

Substitution is a plain string replace, and it runs on whatever text the
lookup produced. An **override keeps its placeholders verbatim** — write
`{min}` in your custom text and the value is still substituted in. A
placeholder name the catalogue doesn't know (or one you left in a
position with no matching parameter) **renders as-is**: `{min}` stays
`{min}` in the output.

## Changing language at runtime

The web component observes its attributes, so flipping `locale` or
`messages` after mount takes effect immediately — and it does more than
re-render. Validation errors store **already materialised text**, not
keys, so a bare re-render would keep displaying errors in the old
language. The `locale` / `messages` handlers therefore patch the model in
place **and re-run validation**, re-translating every stored error.
Values, touched state, and (for `locale`) overrides are untouched. Upload
error cards are the exception: their text is built from the catalogue as
it was when the file picker opened, and a later change does not
re-translate them.

Through the Gleam builders the catalogue is fixed at config time; rebuild
the app (or use the component) to change it.

## What is *not* translated

- **Custom-validator messages.** Your `with_validator` function returns
  its own strings (see [Cross-field validation](configuration.md#cross-field-validation--with_validator))
  — Formosh does not translate or template them.
- **Console diagnostics.** Parse warnings, skipped-keys warnings, and
  similar developer-facing output stay in English.
- **Glyphs.** The array move/remove icons `▲` `▼` `×` render as-is and
  are not part of the catalogue; the `←` in "← Back" is part of that
  catalogue text and is translated as a unit.
- **Content you author.** Schema `title`s, `ui:placeholder`, `ui:help`,
  per-branch `ui:options` labels, and an explicit `collapseCompletedLabel`
  are your content and win over the catalogue — the dictionary supplies
  only the *defaults* (e.g. the swipe Yes/No/Skip buttons, the collapse
  toggle caption).
- **Raw upload transport errors.** A failed upload is translated only
  when its code is catalogued (`failed`, `missingUrl`); a network failure
  or a non-JSON response arrives as the `other` code and its raw
  JavaScript error message is shown verbatim.

## Reference

- Builder signatures → [Public API](../reference/api.md).
- The attribute table and runtime-change semantics →
  [Web Component](web-component.md).
- Where the catalogue sits in the module map →
  [Architecture](../concepts/architecture.md).
