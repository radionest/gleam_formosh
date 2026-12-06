// Error contract: onError(tempId, code, details) where code is one of
// "tooLarge" | "failed" | "missingUrl" | "other". Codes are formatted into
// user-facing text on the Gleam side (update.format_upload_error), never here.

export function openFilePicker(accept, maxFileSize, uploadUrl, onStarted, onUploaded, onError) {
  const input = document.createElement("input");
  input.type = "file";
  input.accept = accept;
  input.onchange = (e) => {
    const file = e.target.files[0];
    if (!file) return;

    if (maxFileSize > 0 && file.size > maxFileSize) {
      const tempId = crypto.randomUUID();
      onError(tempId, "tooLarge", [
        (file.size / 1048576).toFixed(1),
        (maxFileSize / 1048576).toFixed(1),
      ]);
      return;
    }

    const tempId = crypto.randomUUID();
    const previewUrl = URL.createObjectURL(file);
    onStarted(tempId, previewUrl);

    const formData = new FormData();
    formData.append("file", file);

    fetch(uploadUrl, {
      method: "POST",
      body: formData,
      credentials: "include",
    })
      .then((r) => {
        if (!r.ok) {
          onError(tempId, "failed", [String(r.status)]);
          // `undefined`, not `null`: `null` is a valid JSON body.
          return undefined;
        }
        return r.json();
      })
      .then((data) => {
        if (data === undefined) return;
        if (!data?.url) {
          onError(tempId, "missingUrl", []);
          return;
        }
        onUploaded(tempId, data.url);
      })
      .catch((err) =>
        onError(tempId, "other", [
          err instanceof Error ? err.message : String(err),
        ]),
      );
  };
  input.click();
}

export function deleteFile(uploadBaseUrl, filename) {
  fetch(`${uploadBaseUrl}/${filename}`, {
    method: "DELETE",
    credentials: "include",
  }).catch((err) => console.error("formosh: delete failed:", err));
}

export function revokeObjectUrl(url) {
  URL.revokeObjectURL(url);
}
