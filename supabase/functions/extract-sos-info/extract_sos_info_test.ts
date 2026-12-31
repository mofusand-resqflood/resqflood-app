// RQF-311: extract-sos-info only answers signed-in residents, and keeps
// working the same for them. Run with:
//   deno test --allow-env supabase/functions/extract-sos-info
import assert from "node:assert/strict";
import { handleRequest } from "./index.ts";

const URL_ENV = "https://example.invalid";

function withEnv(values: Record<string, string | undefined>, run: () => Promise<void>) {
  return async () => {
    const old: Record<string, string | undefined> = {};
    for (const [key, value] of Object.entries(values)) {
      old[key] = Deno.env.get(key);
      if (value === undefined) Deno.env.delete(key);
      else Deno.env.set(key, value);
    }
    try {
      await run();
    } finally {
      for (const [key, value] of Object.entries(old)) {
        if (value === undefined) Deno.env.delete(key);
        else Deno.env.set(key, value);
      }
    }
  };
}

const ENV = {
  SUPABASE_URL: URL_ENV,
  SUPABASE_ANON_KEY: "anon-key",
  SUPABASE_PUBLISHABLE_KEYS: undefined,
  GEMINI_API_KEY: "gemini-key",
};

function post(body: unknown, token: string | null = "user-token"): Request {
  const headers: Record<string, string> = { "Content-Type": "application/json" };
  if (token) headers["Authorization"] = `Bearer ${token}`;
  return new Request("https://example.invalid/extract-sos-info", {
    method: "POST",
    headers,
    body: JSON.stringify(body),
  });
}

function jsonResponse(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), { status });
}

/** A fake network: answers the auth check and Gemini, and records calls. */
function fakeNetwork(options: {
  user?: unknown;
  authStatus?: number;
  gemini?: unknown;
  geminiStatus?: number;
  withinQuota?: boolean;
}) {
  const calls: string[] = [];
  const fetchFn = ((input: string | URL | Request) => {
    const url = String(input instanceof Request ? input.url : input);
    if (url.includes("/rpc/consume_ai_quota")) {
      calls.push("quota");
      return Promise.resolve(jsonResponse(options.withinQuota ?? true));
    }
    calls.push(url.includes("/auth/v1/user") ? "auth" : "gemini");
    if (url.includes("/auth/v1/user")) {
      return Promise.resolve(
        jsonResponse(options.user ?? { id: "user-1" }, options.authStatus ?? 200),
      );
    }
    return Promise.resolve(
      jsonResponse(options.gemini ?? {}, options.geminiStatus ?? 200),
    );
  }) as typeof fetch;
  return { fetchFn, calls };
}

function geminiAnswer(json: unknown) {
  return {
    candidates: [{ content: { parts: [{ text: JSON.stringify(json) }] } }],
  };
}

Deno.test("OPTIONS preflight is answered without a sign-in", withEnv(ENV, async () => {
  const net = fakeNetwork({});
  const res = await handleRequest(
    new Request("https://example.invalid/x", { method: "OPTIONS" }),
    net.fetchFn,
  );
  assert.deepStrictEqual(res.status, 200);
  assert.deepStrictEqual(net.calls, []);
}));

Deno.test("no Authorization header: 401 and Gemini is never called", withEnv(ENV, async () => {
  const net = fakeNetwork({});
  const res = await handleRequest(post({ message: "air masuk rumah" }, null), net.fetchFn);
  assert.deepStrictEqual(res.status, 401);
  assert.deepStrictEqual(net.calls, []);
}));

Deno.test("an invalid or expired session gets 401 and no Gemini call", withEnv(ENV, async () => {
  const net = fakeNetwork({ authStatus: 401, user: { msg: "invalid JWT" } });
  const res = await handleRequest(post({ message: "tolong" }), net.fetchFn);
  assert.deepStrictEqual(res.status, 401);
  assert.deepStrictEqual(net.calls, ["auth"]);
}));

Deno.test("an anonymous session is refused", withEnv(ENV, async () => {
  const net = fakeNetwork({ user: { id: "anon-1", is_anonymous: true } });
  const res = await handleRequest(post({ message: "tolong" }), net.fetchFn);
  assert.deepStrictEqual(res.status, 401);
  assert.deepStrictEqual(net.calls, ["auth"]);
}));

Deno.test("the auth service being down gives 503, not access", withEnv(ENV, async () => {
  const net = fakeNetwork({ authStatus: 500 });
  const res = await handleRequest(post({ message: "tolong" }), net.fetchFn);
  assert.deepStrictEqual(res.status, 503);
  assert.deepStrictEqual(net.calls, ["auth"]);
}));

Deno.test("missing project settings fail closed with 503", withEnv(
  { ...ENV, SUPABASE_URL: undefined },
  async () => {
    const net = fakeNetwork({});
    const res = await handleRequest(post({ message: "tolong" }), net.fetchFn);
    assert.deepStrictEqual(res.status, 503);
    assert.deepStrictEqual(net.calls, []);
  },
));

Deno.test("a signed-in resident gets the extracted details", withEnv(ENV, async () => {
  const net = fakeNetwork({
    gemini: geminiAnswer({
      people_count: 4.4,
      help_type: "Water Inside House",
      summary: " Water in the house, 4 people ",
    }),
  });
  const res = await handleRequest(
    post({ message: "Air masuk rumah, kami 4 orang" }),
    net.fetchFn,
  );
  assert.deepStrictEqual(res.status, 200);
  assert.deepStrictEqual(await res.json(), {
    people_count: 4,
    help_type: "Water Inside House",
    summary: "Water in the house, 4 people",
  });
  assert.deepStrictEqual(net.calls, ["auth", "quota", "gemini"]);
}));

Deno.test("odd AI output is made safe: count at least 1, help type Evacuation", withEnv(
  ENV,
  async () => {
    const net = fakeNetwork({
      gemini: geminiAnswer({ people_count: 0, help_type: "Medical", summary: "" }),
    });
    const res = await handleRequest(post({ message: "tolong saya" }), net.fetchFn);
    const body = await res.json();
    assert.deepStrictEqual(res.status, 200);
    assert.deepStrictEqual(body.people_count, 1);
    assert.deepStrictEqual(body.help_type, "Evacuation");
    assert.deepStrictEqual(body.summary, "tolong saya");
  },
));

Deno.test("a signed-in resident with an empty message gets 400", withEnv(ENV, async () => {
  const net = fakeNetwork({});
  const res = await handleRequest(post({ message: "   " }), net.fetchFn);
  assert.deepStrictEqual(res.status, 400);
  assert.deepStrictEqual(net.calls, ["auth", "quota"]);
}));

Deno.test("no Gemini key gives 500", withEnv({ ...ENV, GEMINI_API_KEY: undefined }, async () => {
  const net = fakeNetwork({});
  const res = await handleRequest(post({ message: "tolong" }), net.fetchFn);
  assert.deepStrictEqual(res.status, 500);
}));

Deno.test("both Gemini models failing gives 502 so the app uses the manual form", withEnv(
  ENV,
  async () => {
    const net = fakeNetwork({ gemini: { error: "quota" }, geminiStatus: 429 });
    const res = await handleRequest(post({ message: "tolong" }), net.fetchFn);
    assert.deepStrictEqual(res.status, 502);
    assert.match((await res.json()).error, /Gemini/);
    assert.deepStrictEqual(net.calls, ["auth", "quota", "gemini", "gemini"]);
  },
));

Deno.test("over the hourly limit gives 429 and Gemini is not called", withEnv(ENV, async () => {
  const net = fakeNetwork({ withinQuota: false });
  const res = await handleRequest(post({ message: "tolong" }), net.fetchFn);
  assert.deepStrictEqual(res.status, 429);
  assert.deepStrictEqual(net.calls, ["auth", "quota"]);
}));

Deno.test("a very long message is refused before Gemini", withEnv(ENV, async () => {
  const net = fakeNetwork({});
  const res = await handleRequest(post({ message: "a".repeat(2001) }), net.fetchFn);
  assert.deepStrictEqual(res.status, 413);
  assert.deepStrictEqual(net.calls, ["auth", "quota"]);
}));
