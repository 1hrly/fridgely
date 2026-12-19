import { Hono } from "hono";
import { type AppEnv, notImplemented } from "../types";

export const webhooks = new Hono<AppEnv>();

// TODO: validate X-Twilio-Signature, then map the reply (used / still / tossed) to a usage_logs row.
webhooks.post("/sms", () => notImplemented("webhooks.sms"));
