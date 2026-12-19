import { Hono } from "hono";
import { type AppEnv, notImplemented } from "../types";

export const auth = new Hono<AppEnv>();

// TODO: verify the Apple identity token against Apple's JWKS, upsert the user, and issue a session JWT.
auth.post("/apple", () => notImplemented("auth.apple"));
