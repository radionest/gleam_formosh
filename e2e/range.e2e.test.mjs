// Browser checks for the `ui:widget: "range"` slider. Kept apart from
// formosh.e2e.test.mjs: these re-mount schemas with a UiSchema and inject
// page stylesheets, none of which may leak into that file's shared page.
//
// Only a real browser knows where a range input parks an empty thumb, what
// it emits while the thumb moves, and which stylesheet rule reaches the
// thumb. The string-render tests in test/number_field_render_test.gleam
// compare markup and cannot see any of it.
import { after, before, test } from "node:test";
import assert from "node:assert/strict";
import puppeteer from "puppeteer-core";
import { startServer } from "./server.mjs";
import { fileURLToPath } from "node:url";

const ROOT = fileURLToPath(new URL("..", import.meta.url));

let browser;
let page;
let srv;

before(async () => {
  srv = await startServer(ROOT);
  browser = await puppeteer.launch({
    executablePath: process.env.CHROME_PATH ?? "/usr/bin/google-chrome",
    headless: "new",
    args: ["--no-sandbox", "--disable-gpu", "--disable-dev-shm-usage"],
  });
  page = await browser.newPage();
  await page.goto(`http://127.0.0.1:${srv.port}/`);
  await page.waitForFunction(() => window.__ready === true);
});

after(async () => {
  await browser?.close();
  srv?.server.close();
});

// `score` is bounded by whole numbers only past an exclusive bound, so its
// first position (1) is not the bound itself (0); `dose` carries a default
// and a fractional step; `ratio` steps by 1, so a seeded 2.5 is off its grid.
const SCHEMA = JSON.stringify({
  type: "object",
  properties: {
    score: {
      type: "integer",
      title: "Score",
      exclusiveMinimum: 0,
      maximum: 5,
    },
    dose: {
      type: "number",
      title: "Dose",
      minimum: 0,
      maximum: 2,
      multipleOf: 0.25,
      default: 0.5,
    },
    ratio: { type: "number", title: "Ratio", minimum: 0, maximum: 5 },
  },
  required: ["score"],
});
const UI = JSON.stringify({
  score: { "ui:widget": "range" },
  dose: { "ui:widget": "range" },
  ratio: { "ui:widget": "range" },
});

let mountSeq = 0;

// Mounts `SCHEMA` with `uiSchema` on the harness's shared #form and waits
// for the render that carries that schema. Waiting for `formosh-ready` or
// for the slider to exist is not enough: changing `ui-schema` re-initialises
// the form on its own, and a same-shaped slider from the previous test
// satisfies the wait while the real re-render is still a tick away (observed
// as a read-only slider that read back as enabled). A unique description is
// stamped into the schema so the wait can name the final render.
async function mount(uiSchema = UI, initialValues = {}) {
  const token = `mount-${++mountSeq}`;
  const schema = JSON.stringify({ ...JSON.parse(SCHEMA), description: token });
  await page.evaluate(
    (s, u, v) => {
      window.__reset();
      const form = document.getElementById("form");
      form.setAttribute("ui-schema", u);
      // "{}", not removeAttribute: formosh ignores the "" removal sends (#158).
      form.setAttribute("initial-values", v);
      window.__setSchema(s);
    },
    schema,
    uiSchema,
    JSON.stringify(initialValues),
  );
  await page.waitForFunction(
    (t) =>
      document.getElementById("form").shadowRoot?.querySelector('[part="description"]')
        ?.textContent === t,
    {},
    token,
  );
}

function rangeState(name) {
  return page.evaluate(
    (n) => {
      const field = document
        .getElementById("form")
        .shadowRoot.querySelector(`[part="field"][data-name="${n}"]`);
      const input = field.querySelector('[part="range-input"]');
      const readout = field.querySelector('[part="range-value"]');
      return {
        value: input.value,
        min: input.min,
        max: input.max,
        step: input.step,
        disabled: input.disabled,
        hasReadonly: input.hasAttribute("readonly"),
        required: input.required,
        describedBy: input.getAttribute("aria-describedby"),
        readoutId: readout.id,
        readout: readout.textContent,
      };
    },
    name,
  );
}

async function focusRange(name) {
  await page.evaluate(
    (n) =>
      document
        .getElementById("form")
        .shadowRoot.querySelector(`[part="field"][data-name="${n}"] [part="range-input"]`)
        .focus(),
    name,
  );
}

const settle = () =>
  page.evaluate(() => new Promise((r) => requestAnimationFrame(r)));

// Waits for the change event that moved `name` to exactly `value` — the
// proof the model, not just the thumb, holds that value — and for the render
// that shows it: the event fires during the update, Lustre patches the DOM
// on the next frame (observed as a readout still reading "—" after the
// event for 2 had arrived).
async function changed(name, value) {
  await page.waitForFunction(
    (n, v) =>
      window.__events.some(
        (e) => e.name === "formosh-change" && e.detail?.values?.[n] === v,
      ),
    {},
    name,
    value,
  );
  await settle();
}

function submitDisabled() {
  return page.evaluate(
    () =>
      document.getElementById("form").shadowRoot.querySelector('[part="submit"]').disabled,
  );
}

test("an unset slider is drawn at its first position and leaves the model empty", async () => {
  await mount();
  const score = await rangeState("score");
  assert.equal(score.min, "1.0");
  assert.equal(score.max, "5.0");
  assert.equal(
    score.value,
    "1",
    "an unset thumb must be drawn at the first position, not at the track's middle",
  );
  assert.equal(score.readout, "—", "the readout is what tells an unset slider apart");
  assert.equal(score.required, true, "a required field marks its slider like any input");
  assert.equal(
    score.describedBy,
    score.readoutId,
    "the readout is the slider's description, so assistive tech hears the — too",
  );
  const wrote = await page.evaluate(() =>
    window.__events.some(
      (e) => e.name === "formosh-change" && "score" in (e.detail?.values ?? {}),
    ),
  );
  assert.equal(wrote, false, "drawing the thumb must not write a value");
  assert.equal(
    await submitDisabled(),
    true,
    "a required slider blocks Submit exactly like an empty required field",
  );

  // Why the thumb has to be drawn explicitly: a range input with no value
  // of its own does not start empty — the browser puts it in the middle.
  // (Bounds first, type last: a value is re-clamped at every attribute, so
  // typing it first would park it at 50 of the default 0–100 and clamp.)
  const middle = await page.evaluate(() => {
    const probe = document.createElement("input");
    probe.min = "1";
    probe.max = "5";
    probe.type = "range";
    document.body.append(probe);
    const value = probe.value;
    probe.remove();
    return value;
  });
  assert.equal(middle, "3", "a bare range input starts at the middle of its track");
});

test("moving the thumb updates the model live along the grid", async () => {
  await mount();
  await focusRange("score");
  await page.keyboard.press("ArrowRight");
  await changed("score", 2);
  let score = await rangeState("score");
  assert.equal(score.value, "2");
  assert.equal(score.readout, "2");

  await page.keyboard.press("End");
  await changed("score", 5);
  // Past the end the thumb has nowhere to go: 5 is the last position, the
  // bound itself.
  await page.keyboard.press("ArrowRight");
  score = await rangeState("score");
  assert.equal(score.value, "5");

  await page.keyboard.press("Home");
  await changed("score", 1);

  assert.equal(
    await submitDisabled(),
    false,
    "a required slider is satisfied by the value under its thumb",
  );

  const dose = await rangeState("dose");
  assert.equal(dose.step, "0.25");
  assert.equal(dose.readout, "0.5", "a schema default is drawn, not the first position");
  await focusRange("dose");
  await page.keyboard.press("ArrowRight");
  await changed("dose", 0.75);

  // Reset is the one way back to an unset slider. The readout renders from
  // the model, so its "—" is the proof the value is gone — not just the
  // thumb back at the start.
  await page.evaluate(() =>
    document.getElementById("form").shadowRoot.querySelector('[part="reset"]').click(),
  );
  await page.waitForFunction(
    () =>
      document
        .getElementById("form")
        .shadowRoot.querySelector('[part="field"][data-name="score"] [part="range-value"]')
        .textContent === "—",
  );
  const resetScore = await rangeState("score");
  assert.equal(resetScore.value, "1");
  assert.equal(
    await submitDisabled(),
    true,
    "a reset gates Submit like a fresh form — the required slider is empty again",
  );
});

test("slider values reach the model as numbers", async () => {
  await mount();
  await focusRange("score");
  await page.keyboard.press("ArrowUp");
  await changed("score", 2);
  const change = await page.evaluate(() =>
    window.__events.filter((e) => e.name === "formosh-change").at(-1),
  );
  assert.equal(typeof change.detail.values.score, "number");
  assert.equal(Number.isInteger(change.detail.values.score), true);
  assert.equal(change.detail.isValid, true);
});

test("a read-only slider is disabled, not readonly", async () => {
  await mount(
    JSON.stringify({
      score: { "ui:widget": "range", "ui:readonly": true },
      dose: { "ui:widget": "range" },
    }),
  );
  const score = await rangeState("score");
  assert.equal(score.disabled, true, "a range input ignores readonly, so it is disabled");
  assert.equal(score.hasReadonly, false);
  assert.equal((await rangeState("dose")).disabled, false);
});

// A thumb can only sit on the step grid, so a stored value off it cannot be
// drawn where it is. The readout still shows the value the model holds; the
// first move trades it for a grid position.
test("a stored value off the grid is read out as stored while the thumb sits on the nearest position", async () => {
  await mount(UI, { ratio: 2.5 });
  const ratio = await rangeState("ratio");
  assert.equal(ratio.readout, "2.5");
  assert.equal(
    Number.isInteger(Number(ratio.value)),
    true,
    `the thumb snaps to a whole-number position, got "${ratio.value}"`,
  );
  assert.notEqual(Number(ratio.value), 2.5);

  await focusRange("ratio");
  await page.keyboard.press("ArrowRight");
  // Not 2.5 any more: an event the mount itself may have emitted must not
  // satisfy this wait before the key press lands.
  await page.waitForFunction(
    () =>
      window.__events.some(
        (e) =>
          e.name === "formosh-change" &&
          typeof e.detail?.values?.ratio === "number" &&
          e.detail.values.ratio !== 2.5,
      ),
  );
  await settle();
  const moved = await rangeState("ratio");
  assert.equal(Number(moved.readout), Number(moved.value), "the stored value is replaced");
  assert.equal(Number.isInteger(Number(moved.value)), true);
});

const setCss = (css) =>
  page.evaluate((c) => {
    const style = document.createElement("style");
    style.id = "consumer-range";
    style.textContent = c;
    document.head.append(style);
  }, css);
const clearCss = () =>
  page.evaluate(() => document.getElementById("consumer-range")?.remove());

// The slider inside the form `id`, read once its box has held still for two
// consecutive frames: a slider can be measured a frame before its layout
// settles (observed as a transient zero height), which would compare pixels
// of a frame that never existed for the user. Two seconds of frames cap the
// wait, so a box that never settles fails the comparison instead of hanging.
function settledSlider(id) {
  return page.evaluate(
    async (i) => {
      const find = () =>
        document.getElementById(i)?.shadowRoot?.querySelector('[part="range-input"]');
      let still = false;
      let input = null;
      for (let frames = 0; !still && frames < 120; frames++) {
        await new Promise((r) => requestAnimationFrame(r));
        input = find();
        if (!input) continue;
        const r = input.getBoundingClientRect();
        const box = `${r.x},${r.y},${r.width},${r.height}`;
        still = input.dataset.e2eBox === box;
        input.dataset.e2eBox = box;
      }
      if (!input) throw new Error(`no slider rendered inside #${i}`);
      const r = input.getBoundingClientRect();
      return {
        accent: getComputedStyle(input).accentColor,
        rect: { x: r.x, y: r.y, width: r.width, height: r.height },
      };
    },
    id,
  );
}

// Which stylesheet rule reaches the slider. `::part()` styles the input
// itself, so its colour is one `accent-color` away. The thumb and the track
// are vendor pseudo-elements: a host `::part(range-input)::-webkit-slider-*`
// rule never reaches them, an adopted class rule does. Every "reaches" here
// is a pixel comparison against the same slider without that one rule,
// painted in red: the native thumb is blue, so a blue rule could not tell
// "ignored" from "applied".
test("the slider takes accent-color through ::part(); its thumb and track only through adopted class rules", async () => {
  await mount();
  const shot = async (rect) => {
    assert.ok(rect.height > 0, "the slider collapsed to no height — nothing to compare");
    return page.screenshot({ clip: rect });
  };

  const native = await settledSlider("form");
  const nativeShot = await shot(native.rect);

  // Colour: one host rule on the part itself.
  await setCss("#form::part(range-input) { accent-color: rgb(255, 0, 0); }");
  await settle();
  const accented = await settledSlider("form");
  assert.equal(accented.accent, "rgb(255, 0, 0)");
  assert.deepEqual(accented.rect, native.rect);
  assert.ok(
    !(await shot(accented.rect)).equals(nativeShot),
    "accent-color must repaint the slider",
  );
  await clearCss();

  const bare = `appearance: none; width: ${native.rect.width}px; height: ${native.rect.height}px;`;
  const pseudos = [
    ["::-webkit-slider-thumb", "thumb", "width: 16px; height: 16px;"],
    ["::-webkit-slider-runnable-track", "track", "height: 4px;"],
  ];
  const painted = (pseudo, size) =>
    `${pseudo} { appearance: none; ${size} background-color: rgb(255, 0, 0); }`;

  // A host rule cannot follow the part into a pseudo-element, even with the
  // native look switched off.
  await setCss(`#form::part(range-input) { ${bare} }`);
  await settle();
  const undressed = await settledSlider("form");
  const undressedShot = await shot(undressed.rect);
  for (const [pseudo, what, size] of pseudos) {
    await setCss(
      `#form::part(range-input) { ${bare} }\n#form::part(range-input)${painted(pseudo, size)}`,
    );
    await settle();
    const viaPart = await settledSlider("form");
    assert.deepEqual(viaPart.rect, undressed.rect);
    assert.ok(
      (await shot(viaPart.rect)).equals(undressedShot),
      `::part(range-input)${pseudo} must not reach the ${what} — styling.md points to a class rule instead`,
    );
    await clearCss();
  }

  // An adopted class rule does reach them. The form copies page stylesheets
  // once, right after it is created, so each form here is created after its
  // rule exists.
  const fresh = async (css) => {
    await setCss(css);
    await page.evaluate(
      (s, u) => {
        const form = document.createElement("formosh-form");
        form.id = "fresh-form";
        form.setAttribute("ui-schema", u);
        form.setAttribute("schema", s);
        document.body.append(form);
      },
      SCHEMA,
      UI,
    );
    const { rect } = await settledSlider("fresh-form");
    const pixels = await shot(rect);
    await page.evaluate(() => document.getElementById("fresh-form")?.remove());
    await clearCss();
    return { rect, pixels };
  };
  const plain = await fresh(`.formosh-range-input { ${bare} }`);
  for (const [pseudo, what, size] of pseudos) {
    const dressed = await fresh(
      `.formosh-range-input { ${bare} }\n.formosh-range-input${painted(pseudo, size)}`,
    );
    assert.deepEqual(dressed.rect, plain.rect);
    assert.ok(
      !dressed.pixels.equals(plain.pixels),
      `an adopted .formosh-range-input${pseudo} rule must paint the ${what}`,
    );
  }
});
