import { env, exports } from "cloudflare:workers";
import { sign } from "hono/jwt";
import { afterEach, describe, expect, it, vi } from "vitest";
import { issueSession } from "../src/routes/auth";
import { mockMistral } from "./mistral";

const today = "2026-12-19";
const stock = [
  { name: "Expired milk", expiry: "2026-12-18" },
  { name: "Eggs", quantity: 6, expiry: today },
  { name: "Spinach", quantity: 500, unit: "g" },
];
const eggs = { index: 1, name: "Eggs", quantity: 2, unit: "" };
const spinach = { index: 2, name: "Spinach", quantity: 150, unit: "g" };
const recipe = { title: "Green scramble", minutes: 10, ingredients: [eggs, spinach], steps: ["Cook until set."] };
const kitchen = {
  people: 2, goal: "High protein", diet: "Vegetarian", avoid: ["peanuts"],
  equipment: ["Stovetop"], pantry: ["Olive oil"], confident: false, energy: "My routine",
  mood: "Spicy", weekend: true, weather: "rainy", likes: ["stir fry"], dislikes: ["salad"],
  rescue: [2], usualAmounts: [{ index: 2, quantity: 125 }],
};
const tailored = { ...recipe, servings: 2, equipment: ["Stovetop"], pantry: ["Olive oil"], tags: ["spicy"] };

async function headers(sub: string, scope?: "assistant") {
  const token = scope ? await issueSession(env, sub, scope) : await sign({ sub }, env.JWT_SECRET, "HS256");
  return { Authorization: `Bearer ${token}` };
}

async function optimize(sub: string, body: object = { today, inventory: stock }) {
  return exports.default.fetch("http://api/v1/recipes/optimize", {
    method: "POST", headers: await headers(sub, "assistant"), body: JSON.stringify(body),
  });
}

function completion(...values: object[]) {
  return Response.json({ choices: [{ message: { content: JSON.stringify({ recipes: values }) } }] });
}

// An invalid reply is retried once, so a rejection needs two invalid replies.
function twice(mock: ReturnType<typeof vi.fn>, value: object) {
  mock.mockImplementationOnce(() => completion(value)).mockImplementationOnce(() => completion(value));
}

afterEach(() => vi.unstubAllGlobals());

describe("recipes", () => {
  it("enforces selected shelf ingredients and time limits, and returns requested per-serving estimates", async () => {
    const mock = vi.fn();
    mockMistral(mock);
    const body = {
      today, inventory: stock, includeNutrition: true,
      kitchen: { ...kitchen, required: [1, 2], maxMinutes: 12, focus: "More protein" },
    };
    const dish = { ...tailored, nutrition: { calories: 89, protein: 8, carbs: 3, fat: 5 } };
    expect(await (await optimize("deck", { ...body, kitchen: { ...body.kitchen, required: [0] } })).json()).toEqual({ recipes: [] });
    expect(mock).not.toHaveBeenCalled();
    for (const invalid of [{ ingredients: [eggs] }, { minutes: 13 }]) {
      twice(mock, { ...tailored, ...invalid });
      expect((await optimize("deck", body)).status).toBe(422);
    }
    expect(JSON.parse(JSON.parse(String(mock.mock.calls[0][1].body)).messages[1].content).mustUse)
      .toEqual([{ index: 1, name: "Eggs" }, { index: 2, name: "Spinach" }]);
    mock.mockImplementationOnce(() => completion(dish));
    expect((await optimize("deck", body)).status).toBe(502);
    mock.mockImplementationOnce(() => completion(tailored));
    expect(await (await optimize("deck", body)).json()).toEqual({ recipes: [dish] });
  });

  it("keeps the valid ideas when one breaks a rule and retries once when none fit the selected groceries", async () => {
    const mock = vi.fn();
    mockMistral(mock);
    const body = { today, inventory: stock, kitchen: { ...kitchen, required: [1, 2] } };
    const missing = { ...tailored, title: "Plain eggs", ingredients: [eggs] };
    mock.mockImplementationOnce(() => completion(missing, tailored));
    expect(await (await optimize("partial", body)).json()).toEqual({ recipes: [tailored] });
    expect(mock).toHaveBeenCalledOnce();
    mock.mockImplementationOnce(() => completion(missing)).mockImplementationOnce(() => completion(tailored));
    expect(await (await optimize("retry", body)).json()).toEqual({ recipes: [tailored] });
    const retry = JSON.parse(String(mock.mock.calls[2][1].body)).messages;
    expect(retry).toHaveLength(3);
    expect(retry[2].content).toContain("Eggs (index 1), Spinach (index 2)");
  });

  it("uses an allowlisted brief, preserves indices after exclusions and varies the cache with the craving", async () => {
    const mock = vi.fn((_url: string, _options: RequestInit) => completion(tailored));
    mockMistral(mock);
    const inventory = [{ name: "Peanut butter" }, stock[1], stock[2], { name: "Chicken breast" }];
    const body = { today, inventory, kitchen };
    expect(await (await optimize("personal", body)).json()).toEqual({ recipes: [tailored] });
    const request = JSON.parse(String(mock.mock.calls[0][1].body));
    expect(JSON.parse(request.messages[1].content)).toEqual({
      today, kitchen, available: [{ ...eggs, quantity: 6, expiry: today }, { ...spinach, quantity: 500 }],
    });
    await optimize("personal", body);
    expect(mock).toHaveBeenCalledOnce();
    await optimize("personal", { ...body, kitchen: { ...kitchen, mood: "Comforting" } });
    expect(mock).toHaveBeenCalledTimes(2);
  });

  it("does not forward unknown personal data, invalid preferences or a fully excluded inventory", async () => {
    const mock = vi.fn();
    mockMistral(mock);
    for (const overrides of [{ workout: true }, { people: 0 }, { equipment: ["BBQ"] }, { rescue: [3] }, { avoid: [""] }]) {
      expect((await optimize("bounds", { today, inventory: stock, kitchen: { ...kitchen, ...overrides } })).status).toBe(400);
    }
    const inventory = [{ name: "Tuna" }, { name: "Eggs" }, { name: "Cheese" }];
    expect(await (await optimize("vegan", { today, inventory, kitchen: { ...kitchen, diet: "Vegan" } })).json()).toEqual({ recipes: [] });
    expect(mock).not.toHaveBeenCalled();
  });

  it("rejects incorrect serving counts, unavailable tools, unlisted pantry items, allergens and false assembly meals before caching", async () => {
    const mock = vi.fn();
    mockMistral(mock);
    const body = { today, inventory: stock, kitchen };
    for (const invalid of [{ servings: 1 }, { equipment: ["Oven"] }, { steps: ["Bake until set."] },
      { steps: ["Stir in peanuts."] }, { pantry: ["Soy sauce"] }, { steps: ["Blend until smooth."] }]) {
      twice(mock, { ...tailored, ...invalid });
      expect((await optimize("constraints", body)).status).toBe(422);
    }
    twice(mock, tailored);
    expect((await optimize("constraints", { ...body, kitchen: { ...kitchen, energy: "5-min assembly" } })).status).toBe(422);
    mock.mockImplementationOnce(() => completion(tailored));
    expect((await optimize("constraints", body)).status).toBe(200);
    expect(mock).toHaveBeenCalledTimes(15);
  });

  it("keeps cloud groceries private and skips inference on empty, expired or malformed stock", async () => {
    const mock = vi.fn();
    mockMistral(mock);
    expect((await exports.default.fetch("http://api/v1/recipes/optimize", { method: "POST" })).status).toBe(401);
    expect((await exports.default.fetch("http://api/v1/recipes", { headers: await headers("a", "assistant") })).status).toBe(403);
    expect(await (await optimize("a", { today, inventory: [] })).json()).toEqual({ recipes: [] });
    expect(await (await optimize("a", { today, inventory: [stock[0]] })).json()).toEqual({ recipes: [] });
    expect((await optimize("a", { today, inventory: [{ name: "Eggs", quantity: -1 }] })).status).toBe(400);
    expect(mock).not.toHaveBeenCalled();
  });

  it("preserves original indices, excludes expired food and caches only for matching users and stock", async () => {
    const mock = vi.fn((_url: string, _options: RequestInit) => completion(recipe));
    mockMistral(mock);
    const res = await optimize("recipe-a");
    expect(res.status).toBe(200);
    expect(res.headers.get("cache-control")).toBe("private, no-store");
    expect(await res.json()).toEqual({ recipes: [recipe] });
    const body = JSON.parse(String(mock.mock.calls[0][1].body));
    expect(JSON.parse(body.messages[1].content)).toEqual({
      today, available: [{ ...eggs, quantity: 6, expiry: today }, { ...spinach, quantity: 500 }],
    });
    await optimize("recipe-a");
    expect(mock).toHaveBeenCalledOnce();
    await optimize("recipe-b");
    await optimize("recipe-a", { today, inventory: [...stock, { name: "Rice" }] });
    expect(mock).toHaveBeenCalledTimes(3);
  });

  it("rejects unsafe deductions, does not cache them and never accepts extra model operations", async () => {
    const mock = vi.fn();
    mockMistral(mock);
    for (const ingredients of [
      [eggs, eggs], [{ ...eggs, index: 0, name: "Expired milk" }], [{ ...eggs, index: 22 }],
      [{ ...eggs, quantity: 0.5 }], [{ ...eggs, quantity: 7 }], [{ ...eggs, name: "Bread" }], [{ ...spinach, unit: "kg" }],
    ]) {
      twice(mock, { ...recipe, ingredients });
      expect((await optimize("unsafe")).status).toBe(422);
    }
    mock.mockImplementationOnce(() => completion({ ...recipe, actions: [] }));
    expect((await optimize("unsafe")).status).toBe(502);
    mock.mockImplementationOnce(() => completion(recipe));
    expect((await optimize("unsafe")).status).toBe(200);
  });

  it("lists only active groceries for the signed-in owner and never sends database IDs to the model", async () => {
    await env.DB.batch([
      env.DB.prepare("INSERT INTO users (id, apple_sub) VALUES ('chef', 'chef-sub'), ('other', 'other-sub')"),
      env.DB.prepare(`INSERT INTO fridge_items (id, user_id, name, status, quantity) VALUES
        ('private-id', 'chef', 'Eggs', 'active', 6), ('b', 'chef', 'Milk', 'used', 1), ('c', 'other', 'Tea', 'active', 1)`),
    ]);
    const ingredient = { ...eggs, index: 0 };
    const mock = vi.fn((_url: string, _options: RequestInit) => completion({ ...recipe, ingredients: [ingredient] }));
    mockMistral(mock);
    const res = await exports.default.fetch("http://api/v1/recipes", { headers: await headers("chef") });
    expect(res.status).toBe(200);
    expect(await res.json()).toMatchObject({ recipes: [{ ingredients: [{ ...ingredient, itemId: "private-id" }] }] });
    const body = JSON.parse(String(mock.mock.calls[0][1].body));
    expect(JSON.parse(body.messages[1].content).available).toEqual([{ ...ingredient, quantity: 6, expiry: null }]);
  });
});
