// RQF-387: notify_responders with a fake database and no real push.
import { handleRequest } from "./index.ts";

const id = "11111111-1111-4111-8111-111111111111";

function call(secret?: string): Request {
  return new Request("https://example.invalid/notify_responders", {
    method: "POST",
    headers: secret ? { "x-push-webhook-secret": secret } : {},
    body: JSON.stringify({ record: { id } }),
  });
}

Deno.test("refuses a call without the webhook secret", async () => {
  Deno.env.set("PUSH_WEBHOOK_SECRET", "test-secret");
  if ((await handleRequest(call())).status !== 401) throw new Error("no 401");
  if ((await handleRequest(call("wrong"))).status !== 401) {
    throw new Error("no 401");
  }
});

Deno.test("does not send the same notification twice", async () => {
  for (
    const [name, value] of Object.entries({
      PUSH_WEBHOOK_SECRET: "test-secret",
      SUPABASE_URL: "https://db.invalid",
      SUPABASE_SERVICE_ROLE_KEY: "test",
      FCM_PROJECT_ID: "test",
      FCM_CLIENT_EMAIL: "test@example.invalid",
      FCM_PRIVATE_KEY: "test",
    })
  ) Deno.env.set(name, value);

  const realFetch = globalThis.fetch;
  globalThis.fetch = () =>
    Promise.resolve(
      Response.json([{ id, processed_at: "2027-01-01T00:00:00Z" }]),
    );
  try {
    const body = await (await handleRequest(call("test-secret"))).json();
    if (body.status !== "already_processed") throw new Error("sent again");
  } finally {
    globalThis.fetch = realFetch;
  }
});
