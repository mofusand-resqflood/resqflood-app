// RQF-313: tests for the flood depth estimate function.
// Run: deno test --no-check supabase/functions/estimate_flood_depth/estimate_flood_depth_test.ts
import {
  createHandler,
  type Dependencies,
  type Estimator,
  MAX_BASE64_LENGTH,
  validateEstimate,
} from "./index.ts";

function assertEquals(actual: unknown, expected: unknown, msg = ""): void {
  if (JSON.stringify(actual) !== JSON.stringify(expected)) {
    throw new Error(
      `${msg} expected ${JSON.stringify(expected)} but got ${
        JSON.stringify(actual)
      }`,
    );
  }
}

const PHOTO = "AAAA"; // any base64 text; the model is faked

function handler(
  estimator: Estimator,
  signedIn = true,
): ReturnType<typeof createHandler> {
  const deps: Dependencies = {
    authenticate: () => Promise.resolve(signedIn),
    estimator,
  };
  return createHandler(deps);
}

function post(body: unknown): Request {
  return new Request("http://localhost/estimate_flood_depth", {
    method: "POST",
    headers: { Authorization: "Bearer token" },
    body: JSON.stringify(body),
  });
}

Deno.test("a clear photo gives a level and a confidence", async () => {
  const res = await handler(() =>
    Promise.resolve({ level: "Knee", confidence: 0.82 })
  )(post({ image_base64: PHOTO }));
  assertEquals(res.status, 200);
  assertEquals(await res.json(), {
    available: true,
    level: "knee",
    confidence: 0.82,
  });
});

Deno.test("an unknown level is refused, so the resident picks by hand", async () => {
  const res = await handler(() =>
    Promise.resolve({ level: "ankle-deep", confidence: 0.9 })
  )(post({ image_base64: PHOTO }));
  assertEquals(await res.json(), { available: false });
});

Deno.test("a doubtful answer is not shown as an estimate", async () => {
  const res = await handler(() =>
    Promise.resolve({ level: "waist", confidence: 0.2 })
  )(post({ image_base64: PHOTO }));
  assertEquals(await res.json(), { available: false });
});

Deno.test("no answer from the AI means the manual list", async () => {
  const res = await handler(() => Promise.resolve(null))(
    post({ image_base64: PHOTO }),
  );
  assertEquals(res.status, 200);
  assertEquals(await res.json(), { available: false });
});

Deno.test("an AI error means the manual list", async () => {
  const res = await handler(() => Promise.reject(new Error("boom")))(
    post({ image_base64: PHOTO }),
  );
  assertEquals(res.status, 200);
  assertEquals(await res.json(), { available: false });
});

Deno.test("a caller who is not signed in gets 401 and the AI is not used", async () => {
  let used = false;
  const res = await handler(() => {
    used = true;
    return Promise.resolve({ level: "knee", confidence: 0.9 });
  }, false)(post({ image_base64: PHOTO }));
  assertEquals(res.status, 401);
  assertEquals(used, false);
});

Deno.test("a missing photo, a wrong type or a huge photo is refused", async () => {
  const h = handler(() => Promise.resolve({ level: "knee", confidence: 0.9 }));
  assertEquals((await h(post({}))).status, 400);
  assertEquals(
    (await h(post({ image_base64: PHOTO, mime_type: "application/pdf" })))
      .status,
    400,
  );
  assertEquals(
    (await h(post({ image_base64: "A".repeat(MAX_BASE64_LENGTH + 1) }))).status,
    413,
  );
});

Deno.test("only POST and OPTIONS are allowed", async () => {
  const h = handler(() => Promise.resolve(null));
  assertEquals(
    (await h(new Request("http://localhost/x", { method: "GET" }))).status,
    405,
  );
  assertEquals(
    (await h(new Request("http://localhost/x", { method: "OPTIONS" }))).status,
    204,
  );
});

Deno.test("validateEstimate clamps and checks the answer", () => {
  assertEquals(validateEstimate({ level: "roof", confidence: 5 }), {
    level: "roof",
    confidence: 1,
  });
  assertEquals(validateEstimate({ level: "chest", confidence: "high" }), null);
  assertEquals(validateEstimate(null), null);
});
