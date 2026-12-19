import { Hono } from "hono";
import { type AppEnv, notImplemented } from "../types";

export const replies = new Hono<AppEnv>();

// TODO: record the push notification action (used / still / tossed) sent by the iOS app.
replies.post("/", () => notImplemented("replies.create"));
