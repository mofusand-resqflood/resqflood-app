// RQF-355: member_login Edge Function tests.
// They use a fake database client, so no network or real project is needed.
// Run: deno test --allow-env supabase/functions/member_login
import assert from "node:assert/strict";
import { handleMemberLogin } from "./index.ts";

type Member = {
  id: string;
  station_id: string;
  member_id: string;
  pin_salt: string;
  pin_hash: string;
  is_active: boolean;
  failed_pin_attempts: number;
  pin_locked_until: string | null;
};

const SALT = "5eed0000000000000000000000000355";
const PIN = "123456";

// Same recipe as the function: PBKDF2-HMAC-SHA256, 100,000 rounds, 256 bits.
async function hashPin(pin: string, saltHex: string): Promise<string> {
  const salt = new Uint8Array(
    saltHex.match(/../g)!.map((pair) => parseInt(pair, 16)),
  );
  const key = await crypto.subtle.importKey(
    "raw",
    new TextEncoder().encode(pin),
    "PBKDF2",
    false,
    ["deriveBits"],
  );
  const bits = await crypto.subtle.deriveBits(
    { name: "PBKDF2", salt, iterations: 100_000, hash: "SHA-256" },
    key,
    256,
  );
  return Array.from(new Uint8Array(bits))
    .map((b) => b.toString(16).padStart(2, "0"))
    .join("");
}

const PIN_HASH = await hashPin(PIN, SALT);

function member(overrides: Partial<Member> = {}): Member {
  return {
    id: "66000000-0000-4000-8000-000000000001",
    station_id: "STN-ALPHA",
    member_id: "DISP-001",
    pin_salt: SALT,
    pin_hash: PIN_HASH,
    is_active: true,
    failed_pin_attempts: 0,
    pin_locked_until: null,
    ...overrides,
  };
}

type Setup = {
  member?: Member | null;
  lookupError?: string;
  failureResult?: unknown;
  failureError?: string;
  linkError?: string;
  completed?: boolean;
  completeError?: string;
};

function fakeDb(setup: Setup) {
  const calls = {
    lookups: [] as Array<[string, unknown]>,
    rpc: [] as Array<[string, Record<string, unknown>]>,
    links: [] as Array<Record<string, unknown>>,
  };
  const client = {
    from(_table: string) {
      const query = {
        select: (_cols: string) => query,
        eq: (column: string, value: unknown) => {
          calls.lookups.push([column, value]);
          return query;
        },
        maybeSingle: () =>
          Promise.resolve(
            setup.lookupError
              ? { data: null, error: { message: setup.lookupError } }
              : { data: setup.member ?? null, error: null },
          ),
      };
      return query;
    },
    rpc(name: string, args: Record<string, unknown>) {
      calls.rpc.push([name, args]);
      if (name === "record_member_pin_failure") {
        return Promise.resolve(
          setup.failureError
            ? { data: null, error: { message: setup.failureError } }
            : { data: setup.failureResult ?? null, error: null },
        );
      }
      return Promise.resolve(
        setup.completeError
          ? { data: null, error: { message: setup.completeError } }
          : { data: setup.completed ?? true, error: null },
      );
    },
    auth: {
      admin: {
        generateLink(args: Record<string, unknown>) {
          calls.links.push(args);
          return Promise.resolve(
            setup.linkError
              ? { data: null, error: { message: setup.linkError } }
              : {
                data: { properties: { hashed_token: "hashed-token-abc" } },
                error: null,
              },
          );
        },
      },
    },
  };
  const factory = (() => client) as unknown as Parameters<
    typeof handleMemberLogin
  >[1];
  return { calls, factory };
}

function login(
  body: unknown,
  setup: Setup,
  method = "POST",
): Promise<
  {
    res: Response;
    json: Record<string, unknown>;
    calls: ReturnType<typeof fakeDb>["calls"];
  }
> {
  const { calls, factory } = fakeDb(setup);
  const req = new Request("https://example.invalid/member_login", {
    method,
    body: method === "POST" || method === "PUT"
      ? (typeof body === "string" ? body : JSON.stringify(body))
      : undefined,
  });
  return handleMemberLogin(req, factory).then(async (res) => {
    const text = await res.text();
    let json: Record<string, unknown> = {};
    try {
      json = JSON.parse(text);
    } catch {
      // OPTIONS answers with plain "ok".
    }
    return { res, json, calls };
  });
}

function setEnv(on: boolean) {
  for (
    const key of [
      "SUPABASE_URL",
      "SUPABASE_ANON_KEY",
      "SUPABASE_SERVICE_ROLE_KEY",
    ]
  ) {
    if (on) Deno.env.set(key, "test-value");
    else Deno.env.delete(key);
  }
}

const good = { station_id: "STN-ALPHA", member_id: "DISP-001", pin: PIN };

Deno.test("OPTIONS answers the browser check and GET is refused", async () => {
  setEnv(true);
  const options = await login(null, {}, "OPTIONS");
  assert.equal(options.res.status, 200);
  const get = await login(null, {}, "GET");
  assert.equal(get.res.status, 405);
});

Deno.test("a missing server setting fails closed", async () => {
  setEnv(false);
  const { res, json } = await login(good, { member: member() });
  assert.equal(res.status, 500);
  assert.equal(json.error, "server_configuration_error");
  setEnv(true);
});

Deno.test("bad input is rejected before any database call", async () => {
  setEnv(true);
  for (
    const body of [
      "not json",
      { station_id: "", member_id: "DISP-001", pin: PIN },
      { station_id: "STN-ALPHA", member_id: "", pin: PIN },
      { station_id: "STN-ALPHA", member_id: "DISP-001", pin: "12345" },
      { station_id: "STN-ALPHA", member_id: "DISP-001", pin: "12345a" },
      { station_id: "STN-ALPHA", member_id: "DISP-001", pin: 123456 },
    ]
  ) {
    const { res, calls } = await login(body, { member: member() });
    assert.equal(res.status, 400);
    assert.equal(calls.lookups.length, 0);
    assert.equal(calls.rpc.length, 0);
  }
});

Deno.test("Station ID and Member ID are trimmed and upper-cased", async () => {
  setEnv(true);
  const { res, calls } = await login(
    { station_id: "  stn-alpha ", member_id: " disp-001", pin: PIN },
    { member: member() },
  );
  assert.equal(res.status, 200);
  assert.deepEqual(calls.lookups, [
    ["station_id", "STN-ALPHA"],
    ["member_id", "DISP-001"],
  ]);
});

Deno.test("an unknown member and a wrong PIN look the same", async () => {
  setEnv(true);
  const unknown = await login(good, { member: null });
  const wrong = await login(
    { ...good, pin: "000000" },
    {
      member: member(),
      failureResult: [{ failed_attempts: 1, is_locked: false }],
    },
  );
  assert.equal(unknown.res.status, 401);
  assert.equal(wrong.res.status, 401);
  assert.equal(unknown.json.error, "invalid_credentials");
  assert.equal(wrong.json.error, "invalid_credentials");
  assert.equal(unknown.json.message, wrong.json.message);
  // An unknown member must not touch the attempt counter.
  assert.equal(unknown.calls.rpc.length, 0);
});

Deno.test("a deactivated account is refused", async () => {
  setEnv(true);
  const { res, json, calls } = await login(good, {
    member: member({ is_active: false }),
  });
  assert.equal(res.status, 403);
  assert.equal(json.error, "account_deactivated");
  assert.equal(calls.rpc.length, 0);
});

Deno.test("a locked account is refused even with the right PIN", async () => {
  setEnv(true);
  const until = new Date(Date.now() + 10 * 60_000).toISOString();
  const { res, json, calls } = await login(good, {
    member: member({ pin_locked_until: until, failed_pin_attempts: 5 }),
  });
  assert.equal(res.status, 423);
  assert.equal(json.error, "account_locked");
  assert.equal(json.locked_until, until);
  assert.equal(calls.rpc.length, 0);
  assert.equal(calls.links.length, 0);
});

Deno.test("a lock that has ended no longer blocks the PIN check", async () => {
  setEnv(true);
  const ended = new Date(Date.now() - 60_000).toISOString();
  const { res, json } = await login(good, {
    member: member({ pin_locked_until: ended, failed_pin_attempts: 5 }),
  });
  assert.equal(res.status, 200);
  assert.equal(json.success, true);
});

Deno.test("a wrong PIN is counted and shows the attempts left", async () => {
  setEnv(true);
  const { res, json, calls } = await login(
    { ...good, pin: "999999" },
    {
      member: member({ failed_pin_attempts: 1 }),
      failureResult: [{ failed_attempts: 2, is_locked: false }],
    },
  );
  assert.equal(res.status, 401);
  assert.equal(json.attempts_remaining, 3);
  assert.deepEqual(calls.rpc, [
    ["record_member_pin_failure", {
      p_member_id: "66000000-0000-4000-8000-000000000001",
    }],
  ]);
  assert.equal(calls.links.length, 0);
});

Deno.test("the 5th wrong PIN locks the account", async () => {
  setEnv(true);
  const until = new Date(Date.now() + 15 * 60_000).toISOString();
  const { res, json } = await login(
    { ...good, pin: "999999" },
    {
      member: member({ failed_pin_attempts: 4 }),
      failureResult: [{
        failed_attempts: 5,
        is_locked: true,
        locked_until: until,
      }],
    },
  );
  assert.equal(res.status, 423);
  assert.equal(json.error, "account_locked");
  assert.equal(json.locked_until, until);
  assert.match(String(json.message), /15 minutes/);
});

Deno.test("attempts left never go below zero", async () => {
  setEnv(true);
  const { json } = await login(
    { ...good, pin: "999999" },
    {
      member: member(),
      failureResult: { failed_attempts: 9, is_locked: false },
    },
  );
  assert.equal(json.attempts_remaining, 0);
});

Deno.test("the right PIN returns a one-time token and nothing secret", async () => {
  setEnv(true);
  const { res, json, calls } = await login(good, { member: member() });
  assert.equal(res.status, 200);
  assert.equal(json.success, true);
  assert.equal(json.token_hash, "hashed-token-abc");
  assert.equal(json.verification_type, "magiclink");
  assert.equal(
    calls.links[0].email,
    "disp-001.stn-alpha@members.resqflood.internal",
  );
  assert.deepEqual(calls.rpc, [
    ["complete_member_pin_login", {
      p_member_id: "66000000-0000-4000-8000-000000000001",
    }],
  ]);
  const text = JSON.stringify(json);
  assert.ok(!text.includes(PIN_HASH));
  assert.ok(!text.includes(SALT));
  assert.equal(res.headers.get("Cache-Control"), "no-store");
});

Deno.test("database or token problems answer 503 and never log in", async () => {
  setEnv(true);
  const lookup = await login(good, { lookupError: "db down" });
  assert.equal(lookup.res.status, 503);

  const counter = await login(
    { ...good, pin: "999999" },
    { member: member(), failureError: "rpc failed" },
  );
  assert.equal(counter.res.status, 503);

  const link = await login(good, { member: member(), linkError: "no link" });
  assert.equal(link.res.status, 503);
  assert.equal(link.json.success, undefined);
  // No token means the attempt counter is not reset either.
  assert.equal(link.calls.rpc.length, 0);

  const complete = await login(good, {
    member: member(),
    completeError: "rpc failed",
  });
  assert.equal(complete.res.status, 503);
  assert.equal(complete.json.token_hash, undefined);
});

Deno.test("a login that cannot be completed is refused", async () => {
  setEnv(true);
  const { res, json } = await login(good, {
    member: member(),
    completed: false,
  });
  assert.equal(res.status, 423);
  assert.equal(json.token_hash, undefined);
});

Deno.test("a damaged stored hash is refused", async () => {
  setEnv(true);
  const { res } = await login(good, { member: member({ pin_hash: "oops" }) });
  assert.equal(res.status, 503);
});
