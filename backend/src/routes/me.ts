import { Hono } from "hono";
import { type AppEnv, notImplemented } from "../types";

export const me = new Hono<AppEnv>();

// TODO: read/update timezone, checkin_hour, phone, store_photos; register the APNs device token.
me.get("/", () => notImplemented("me.get"));
me.patch("/", () => notImplemented("me.update"));
me.put("/device", () => notImplemented("me.device"));
