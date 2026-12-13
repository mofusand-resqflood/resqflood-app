// ResQFlood | Shelter Manager | Chat: Thread summary and quick replies
// PLACEHOLDER ONLY: no authentication, AI, messaging, or data writes.
// TODO: Implement and test this feature before treating it as available.

export function handleRequest(_request: Request): Response {
  return new Response(
    JSON.stringify({
      error: "not_implemented",
      function: "thread_summary",
      message: "This function is a scaffold. Its feature is not implemented.",
    }),
    {
      status: 501,
      headers: {
        "Content-Type": "application/json; charset=utf-8",
        "Cache-Control": "no-store",
      },
    },
  );
}

if (import.meta.main) {
  Deno.serve(handleRequest);
}
