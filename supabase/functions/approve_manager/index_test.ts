import assert from "node:assert/strict";

import {
  handleApproveManagerRequest,
  isValidUuid,
  sanitizeAuthorisedZones,
} from "./index.ts";

const manager = "40300000-0000-4000-8000-000000000001";
const org = "40300000-0000-4000-8000-000000000101";
const shelter = "40300000-0000-4000-8000-000000000201";

const payload = {
  action: "approve",
  manager_id: manager,
  organisation_id: org,
  shelter_id: shelter,
};

function request(
  body: unknown = payload,
  authorized = true,
): Request {
  return new Request(
    "https://function.example.invalid/approve_manager",
    {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        ...(authorized
          ? { Authorization: "Bearer test-user-jwt" }
          : {}),
      },
      body: JSON.stringify(body),
    },
  );
}

type CapturedCall = {
  url: string;
  body?: string;
  authorization: string | null;
};

async function mocked(
  rpcStatus: number,
  rpcBody: unknown,
  run: (calls: CapturedCall[]) => Promise<void>,
): Promise<void> {
  const originalFetch = globalThis.fetch;
  const oldUrl = Deno.env.get("SUPABASE_URL");
  const oldKey = Deno.env.get("SUPABASE_ANON_KEY");
  const calls: CapturedCall[] = [];

  Deno.env.set(
    "SUPABASE_URL",
    "https://project.example.invalid",
  );
  Deno.env.set("SUPABASE_ANON_KEY", "test-anon-key");

  globalThis.fetch = (input, init) => {
    const url = String(input);

    calls.push({
      url,
      body: typeof init?.body === "string"
        ? init.body
        : undefined,
      authorization: new Headers(init?.headers)
        .get("Authorization"),
    });

    if (url.endsWith("/auth/v1/user")) {
      return Promise.resolve(
        Response.json({
          id: manager,
          aud: "authenticated",
          app_metadata: {},
          user_metadata: {},
        }),
      );
    }

    assert(
      url.endsWith("/rest/v1/rpc/review_shelter_manager"),
    );

    return Promise.resolve(
      Response.json(rpcBody, { status: rpcStatus }),
    );
  };

  try {
    await run(calls);
  } finally {
    globalThis.fetch = originalFetch;

    if (oldUrl === undefined) {
      Deno.env.delete("SUPABASE_URL");
    } else {
      Deno.env.set("SUPABASE_URL", oldUrl);
    }

    if (oldKey === undefined) {
      Deno.env.delete("SUPABASE_ANON_KEY");
    } else {
      Deno.env.set("SUPABASE_ANON_KEY", oldKey);
    }
  }
}

Deno.test(
  "validates UUIDs and retains zone sanitization without using zones as authority",
  () => {
    assert(isValidUuid(manager));
    assert(!isValidUuid("not-a-uuid"));
    assert(!isValidUuid(null));

    assert.deepEqual(
      sanitizeAuthorisedZones([
        " North ",
        "north",
        "",
        7,
        "South",
      ]),
      ["North", "South"],
    );
  },
);

Deno.test("rejects missing authorization", async () => {
  const response = await handleApproveManagerRequest(
    request(payload, false),
  );

  assert.equal(response.status, 401);
});

Deno.test(
  "requires explicit organisation and shelter IDs, not legacy text labels",
  async () => {
    const response = await handleApproveManagerRequest(
      request({
        action: "approve",
        manager_id: manager,
        organisation: "Old text",
      }),
    );

    assert.equal(response.status, 400);
  },
);

Deno.test(
  "handles CORS and rejects unsupported methods",
  async () => {
    const options = await handleApproveManagerRequest(
      new Request("https://function.example.invalid", {
        method: "OPTIONS",
      }),
    );

    const get = await handleApproveManagerRequest(
      new Request("https://function.example.invalid"),
    );

    assert.equal(options.status, 200);
    assert.equal(get.status, 405);
  },
);

Deno.test(
  "passes the user JWT and tenant IDs to the atomic RPC",
  async () => {
    await mocked(
      200,
      { id: manager, approval_status: "approved" },
      async (calls) => {
        const response = await handleApproveManagerRequest(
          request(),
        );

        assert.equal(response.status, 200);
        assert.equal(calls.length, 2);
        assert.equal(
          calls[1].authorization,
          "Bearer test-user-jwt",
        );

        assert.deepEqual(
          JSON.parse(calls[1].body!),
          {
            p_manager: manager,
            p_action: "approve",
            p_organisation: org,
            p_shelter: shelter,
            p_reason: null,
          },
        );

        assert.equal(
          (await response.json()).manager.approval_status,
          "approved",
        );
      },
    );
  },
);

Deno.test(
  "maps SQL authorization denial to HTTP 403",
  async () => {
    await mocked(
      403,
      {
        code: "42501",
        message: "Active administrator required",
      },
      async () => {
        const response = await handleApproveManagerRequest(
          request(),
        );
        assert.equal(response.status, 403);
      },
    );
  },
);

Deno.test(
  "maps mismatched tenant validation to HTTP 400",
  async () => {
    await mocked(
      400,
      {
        code: "22023",
        message: "Choose an active organisation and its shelter",
      },
      async () => {
        const response = await handleApproveManagerRequest(
          request(),
        );
        assert.equal(response.status, 400);
      },
    );
  },
);

Deno.test(
  "rejection does not require or assign a tenant",
  async () => {
    await mocked(
      200,
      { id: manager, approval_status: "rejected" },
      async (calls) => {
        const response = await handleApproveManagerRequest(
          request({
            action: "reject",
            manager_id: manager,
            rejection_reason: "Not verified",
          }),
        );

        assert.equal(response.status, 200);

        assert.deepEqual(
          JSON.parse(calls[1].body!),
          {
            p_manager: manager,
            p_action: "reject",
            p_organisation: null,
            p_shelter: null,
            p_reason: "Not verified",
          },
        );
      },
    );
  },
);
