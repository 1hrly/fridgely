import * as Sentry from "@sentry/cloudflare";

type MonitoringEnv = Env & { SENTRY_ENVIRONMENT?: string; SENTRY_RELEASE?: string };

// Keep stack frames and timings. Paths, headers, SQL parameters and upstream
// error messages can contain private inventory, account or assistant data.
export function monitoring(env: MonitoringEnv): Sentry.CloudflareOptions | undefined {
  if (!env.SENTRY_DSN) return undefined;
  const development = env.SENTRY_ENVIRONMENT === "development";
  return {
    dsn: env.SENTRY_DSN,
    environment: development ? "development" : "production",
    release: env.SENTRY_RELEASE ?? env.CF_VERSION_METADATA?.id,
    tracesSampleRate: development ? 1 : 0.1,
    maxBreadcrumbs: 0,
    tracePropagationTargets: [],
    beforeSend(event) {
      delete event.request;
      delete event.user;
      delete event.extra;
      delete event.message;
      delete event.breadcrumbs;
      const trace = event.contexts?.trace;
      if (trace) delete trace.data;
      event.contexts = { trace };
      delete event.transaction;
      delete event.tags;
      for (const exception of event.exception?.values ?? []) {
        exception.value = "Worker operation failed";
        for (const frame of exception.stacktrace?.frames ?? []) delete frame.vars;
      }
      return event;
    },
    beforeSendSpan(span) {
      // The streaming SDK sends spans independently of the error event.
      const op = span.attributes["sentry.op"];
      span.name = typeof op === "string" ? op : "worker";
      span.attributes = Object.fromEntries(Object.entries(span.attributes).filter(([key]) =>
        ["sentry.op", "sentry.origin", "http.request.method", "http.response.status_code",
          "sentry.environment", "sentry.release"].includes(key)));
      delete span.links;
      return span;
    },
  };
}
