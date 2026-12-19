import { Hono } from "hono";
import { type AppEnv, notImplemented } from "../types";

export const recipes = new Hono<AppEnv>();

// TODO: hash the active inventory, serve from cached_recipes, else call the text LLM.
recipes.get("/", () => notImplemented("recipes.list"));
recipes.post("/optimize", () => notImplemented("recipes.optimize"));
