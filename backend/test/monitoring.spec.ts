import { env } from "cloudflare:workers";
import { expect, it } from "vitest";
import { monitoring } from "../src/monitoring";

it("disables test delivery and samples according to the environment", () => {
  expect(monitoring(env)).toBeUndefined();
  const config = { ...env, SENTRY_DSN: "placeholder" };
  expect(monitoring(config)?.tracesSampleRate).toBe(0.1);
  expect(monitoring({ ...config, SENTRY_ENVIRONMENT: "development" })?.tracesSampleRate).toBe(1);
});

it("strips private input from errors and streamed spans", async () => {
  const options = monitoring({ ...env, SENTRY_DSN: "placeholder" })!;
  const event = await options.beforeSend!({
    type: undefined, request: { url: "https://example.com/private" }, user: { id: "private" },
    extra: { input: "private" }, transaction: "GET /private", message: "private",
    exception: { values: [{ type: "Error", value: "private", stacktrace: {
      frames: [{ function: "dispatch", vars: { body: "private" } }],
    } }] },
  }, {});
  expect(JSON.stringify(event)).not.toContain("private");
  expect(JSON.stringify(event)).toContain("dispatch");
  const span = options.beforeSendSpan!({
    name: "GET /private", attributes: { "sentry.op": "http.server", "url.full": "private" },
    trace_id: "trace", span_id: "span", start_timestamp: 1, status: "ok", is_segment: true,
  });
  expect(JSON.stringify(span)).not.toContain("private");
  expect(span.name).toBe("http.server");
});
