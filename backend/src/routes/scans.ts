import { Hono } from "hono";
import { type AppEnv, notImplemented } from "../types";

export const scans = new Hono<AppEnv>();

// TODO: accept a JPEG, optionally store it in R2 (PHOTOS), run the vision LLM, and upsert fridge_items.
scans.post("/", () => notImplemented("scans.create"));
