//// Typed keys for every built-in UI string formosh can render: form chrome,
//// array/boolean/select/image widgets, swipe review, union fallbacks,
//// submit results, upload errors and validation messages.
////
//// The catalogue lives in its own module (instead of `formosh/i18n`) so the
//// per-locale dictionaries (`i18n/en`, `i18n/ru`) can depend on `Key`
//// without forming a cycle with the `Messages` type.

pub type Key {
  FormSubmit
  FormSubmitting
  FormReset
  ArrayAdd
  ArrayRemove
  BooleanTrue
  BooleanFalse
  SelectPlaceholder
  ImageAdd
  ImageAltUploaded
  ImageAltUploading
  CollapseCompleted
  SwipeBack
  SwipeFillRemaining
  SwipeAllReviewed
  SwipeAnswerYes
  SwipeAnswerNo
  SwipeAnswerSkip
  SwipeHideAnswered
  UnionOption
  UnionTypeString
  UnionTypeNumber
  UnionTypeInteger
  UnionTypeBoolean
  UnionTypeObject
  UnionTypeArray
  UnionTypeNull
  ComponentWaitingForSchema
  UploadTooLarge
  UploadFailed
  UploadMissingUrl
  SubmitValidated
  SubmitGetNotSupported
  SubmitUnsupportedMethod
  SubmitServerError
  SubmitHttpError
  SubmitNetworkError
  SubmitInvalidUrl
  SubmitInvalidResponse
  SubmitBadBody
  SubmitUnexpectedResponse
  ValidationRequired
  ValidationImageRequired
  ValidationInvalidImageUpload
  ValidationMinLength
  ValidationMaxLength
  ValidationInvalidEmail
  ValidationInvalidUrl
  ValidationInvalidType
  ValidationInvalidBoolean
  ValidationMinimum
  ValidationMaximum
  ValidationExclusiveMinimum
  ValidationExclusiveMaximum
  ValidationMultipleOf
  ValidationInvalidEnum
  ValidationPatternMismatch
  ValidationMinItems
  ValidationMaxItems
  ValidationUniqueItems
}

/// Canonical JSON name of the key (`"group.name"`), as used by the web
/// component's `messages` attribute and the docs key table.
pub fn to_string(key: Key) -> String {
  case key {
    FormSubmit -> "form.submit"
    FormSubmitting -> "form.submitting"
    FormReset -> "form.reset"
    ArrayAdd -> "array.add"
    ArrayRemove -> "array.remove"
    BooleanTrue -> "boolean.true"
    BooleanFalse -> "boolean.false"
    SelectPlaceholder -> "select.placeholder"
    ImageAdd -> "image.add"
    ImageAltUploaded -> "image.altUploaded"
    ImageAltUploading -> "image.altUploading"
    CollapseCompleted -> "collapse.completed"
    SwipeBack -> "swipe.back"
    SwipeFillRemaining -> "swipe.fillRemaining"
    SwipeAllReviewed -> "swipe.allReviewed"
    SwipeAnswerYes -> "swipe.answerYes"
    SwipeAnswerNo -> "swipe.answerNo"
    SwipeAnswerSkip -> "swipe.answerSkip"
    SwipeHideAnswered -> "swipe.hideAnswered"
    UnionOption -> "union.option"
    UnionTypeString -> "union.type.string"
    UnionTypeNumber -> "union.type.number"
    UnionTypeInteger -> "union.type.integer"
    UnionTypeBoolean -> "union.type.boolean"
    UnionTypeObject -> "union.type.object"
    UnionTypeArray -> "union.type.array"
    UnionTypeNull -> "union.type.null"
    ComponentWaitingForSchema -> "component.waitingForSchema"
    UploadTooLarge -> "upload.tooLarge"
    UploadFailed -> "upload.failed"
    UploadMissingUrl -> "upload.missingUrl"
    SubmitValidated -> "submit.validated"
    SubmitGetNotSupported -> "submit.getNotSupported"
    SubmitUnsupportedMethod -> "submit.unsupportedMethod"
    SubmitServerError -> "submit.serverError"
    SubmitHttpError -> "submit.httpError"
    SubmitNetworkError -> "submit.networkError"
    SubmitInvalidUrl -> "submit.invalidUrl"
    SubmitInvalidResponse -> "submit.invalidResponse"
    SubmitBadBody -> "submit.badBody"
    SubmitUnexpectedResponse -> "submit.unexpectedResponse"
    ValidationRequired -> "validation.required"
    ValidationImageRequired -> "validation.imageRequired"
    ValidationInvalidImageUpload -> "validation.invalidImageUpload"
    ValidationMinLength -> "validation.minLength"
    ValidationMaxLength -> "validation.maxLength"
    ValidationInvalidEmail -> "validation.invalidEmail"
    ValidationInvalidUrl -> "validation.invalidUrl"
    ValidationInvalidType -> "validation.invalidType"
    ValidationInvalidBoolean -> "validation.invalidBoolean"
    ValidationMinimum -> "validation.minimum"
    ValidationMaximum -> "validation.maximum"
    ValidationExclusiveMinimum -> "validation.exclusiveMinimum"
    ValidationExclusiveMaximum -> "validation.exclusiveMaximum"
    ValidationMultipleOf -> "validation.multipleOf"
    ValidationInvalidEnum -> "validation.invalidEnum"
    ValidationPatternMismatch -> "validation.patternMismatch"
    ValidationMinItems -> "validation.minItems"
    ValidationMaxItems -> "validation.maxItems"
    ValidationUniqueItems -> "validation.uniqueItems"
  }
}

/// Parse a canonical JSON name. Unknown names return `Error(Nil)` — the
/// web component's `messages` attribute skips them with a warning instead
/// of failing the whole set.
pub fn from_string(name: String) -> Result(Key, Nil) {
  case name {
    "form.submit" -> Ok(FormSubmit)
    "form.submitting" -> Ok(FormSubmitting)
    "form.reset" -> Ok(FormReset)
    "array.add" -> Ok(ArrayAdd)
    "array.remove" -> Ok(ArrayRemove)
    "boolean.true" -> Ok(BooleanTrue)
    "boolean.false" -> Ok(BooleanFalse)
    "select.placeholder" -> Ok(SelectPlaceholder)
    "image.add" -> Ok(ImageAdd)
    "image.altUploaded" -> Ok(ImageAltUploaded)
    "image.altUploading" -> Ok(ImageAltUploading)
    "collapse.completed" -> Ok(CollapseCompleted)
    "swipe.back" -> Ok(SwipeBack)
    "swipe.fillRemaining" -> Ok(SwipeFillRemaining)
    "swipe.allReviewed" -> Ok(SwipeAllReviewed)
    "swipe.answerYes" -> Ok(SwipeAnswerYes)
    "swipe.answerNo" -> Ok(SwipeAnswerNo)
    "swipe.answerSkip" -> Ok(SwipeAnswerSkip)
    "swipe.hideAnswered" -> Ok(SwipeHideAnswered)
    "union.option" -> Ok(UnionOption)
    "union.type.string" -> Ok(UnionTypeString)
    "union.type.number" -> Ok(UnionTypeNumber)
    "union.type.integer" -> Ok(UnionTypeInteger)
    "union.type.boolean" -> Ok(UnionTypeBoolean)
    "union.type.object" -> Ok(UnionTypeObject)
    "union.type.array" -> Ok(UnionTypeArray)
    "union.type.null" -> Ok(UnionTypeNull)
    "component.waitingForSchema" -> Ok(ComponentWaitingForSchema)
    "upload.tooLarge" -> Ok(UploadTooLarge)
    "upload.failed" -> Ok(UploadFailed)
    "upload.missingUrl" -> Ok(UploadMissingUrl)
    "submit.validated" -> Ok(SubmitValidated)
    "submit.getNotSupported" -> Ok(SubmitGetNotSupported)
    "submit.unsupportedMethod" -> Ok(SubmitUnsupportedMethod)
    "submit.serverError" -> Ok(SubmitServerError)
    "submit.httpError" -> Ok(SubmitHttpError)
    "submit.networkError" -> Ok(SubmitNetworkError)
    "submit.invalidUrl" -> Ok(SubmitInvalidUrl)
    "submit.invalidResponse" -> Ok(SubmitInvalidResponse)
    "submit.badBody" -> Ok(SubmitBadBody)
    "submit.unexpectedResponse" -> Ok(SubmitUnexpectedResponse)
    "validation.required" -> Ok(ValidationRequired)
    "validation.imageRequired" -> Ok(ValidationImageRequired)
    "validation.invalidImageUpload" -> Ok(ValidationInvalidImageUpload)
    "validation.minLength" -> Ok(ValidationMinLength)
    "validation.maxLength" -> Ok(ValidationMaxLength)
    "validation.invalidEmail" -> Ok(ValidationInvalidEmail)
    "validation.invalidUrl" -> Ok(ValidationInvalidUrl)
    "validation.invalidType" -> Ok(ValidationInvalidType)
    "validation.invalidBoolean" -> Ok(ValidationInvalidBoolean)
    "validation.minimum" -> Ok(ValidationMinimum)
    "validation.maximum" -> Ok(ValidationMaximum)
    "validation.exclusiveMinimum" -> Ok(ValidationExclusiveMinimum)
    "validation.exclusiveMaximum" -> Ok(ValidationExclusiveMaximum)
    "validation.multipleOf" -> Ok(ValidationMultipleOf)
    "validation.invalidEnum" -> Ok(ValidationInvalidEnum)
    "validation.patternMismatch" -> Ok(ValidationPatternMismatch)
    "validation.minItems" -> Ok(ValidationMinItems)
    "validation.maxItems" -> Ok(ValidationMaxItems)
    "validation.uniqueItems" -> Ok(ValidationUniqueItems)
    _ -> Error(Nil)
  }
}
