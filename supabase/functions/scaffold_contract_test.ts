// These are real scaffold-safety tests, not tests of the planned features.
// No remote imports, environment variables, or database access are needed.
import { handleRequest as handler0 } from "./dispatch_match/index.ts";
import { handleRequest as handler1 } from "./intake_forecast/index.ts";
import { handleRequest as handler2 } from "./member_login/index.ts";
import { handleRequest as handler3 } from "./mission_impact_report/index.ts";
import { handleRequest as handler4 } from "./notify_responders/index.ts";
import { handleRequest as handler5 } from "./pledge_overlap_check/index.ts";
import { handleRequest as handler6 } from "./recommend_dispatch/index.ts";
import { handleRequest as handler7 } from "./shift_briefing/index.ts";
import { handleRequest as handler8 } from "./sms_inbound/index.ts";
import { handleRequest as handler9 } from "./stock_forecast/index.ts";
import { handleRequest as handler10 } from "./thread_summary/index.ts";

const handlers: Record<string, (request: Request) => Response> = {
  dispatch_match: handler0,
  intake_forecast: handler1,
  member_login: handler2,
  mission_impact_report: handler3,
  notify_responders: handler4,
  pledge_overlap_check: handler5,
  recommend_dispatch: handler6,
  shift_briefing: handler7,
  sms_inbound: handler8,
  stock_forecast: handler9,
  thread_summary: handler10,
};

for (const [name, handler] of Object.entries(handlers)) {
  for (const method of ["GET", "POST", "PUT", "DELETE", "OPTIONS"]) {
    Deno.test(`${name} scaffold returns 501 for ${method}`, async () => {
      const request = new Request(`https://example.invalid/${name}`, {
        method,
        body: method === "GET" ? undefined : "must-not-be-echoed",
      });
      const response = handler(request);
      const text = await response.text();
      const body = JSON.parse(text);

      if (response.status !== 501) {
        throw new Error(`${name}: scaffold must never report success`);
      }
      if (body.error !== "not_implemented" || body.function !== name) {
        throw new Error(`${name}: expected an explicit scaffold response`);
      }
      if (response.headers.get("Cache-Control") !== "no-store") {
        throw new Error(`${name}: scaffold responses must not be cached`);
      }
      if (
        response.headers.get("Content-Type") !==
          "application/json; charset=utf-8"
      ) {
        throw new Error(`${name}: expected a JSON response`);
      }
      if (text.includes("must-not-be-echoed")) {
        throw new Error(`${name}: request data must not be echoed`);
      }
    });
  }
}
