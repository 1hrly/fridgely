import { Hono } from "hono";
import { z } from "zod";
import { structuredResponse } from "../lib/mistral";
import type { AppEnv } from "../types";

// Generate every possibility together. The Worker never needs to receive
// the user's selection, profile, typed food exclusions or previous lines.
const groups = {
  profile: {
    used: "used the demo berries", undo: "restored the demo berries",
    name: "entered a name", clearName: "cleared the name", age: "adjusted the age dial",
    female: "female", male: "male", nonBinary: "non-binary", undisclosed: "skipped gender",
  },
  meals: {
    solo: "cooking for one", pair: "cooking for two", group: "feeding a group",
    balanced: "balanced meals", protein: "high protein", fatLoss: "fat loss goal, focus on enjoyable meals",
    muscle: "muscle gain", gut: "gut health", budget: "budget cooking",
    any: "unrestricted diet", vegetarian: "vegetarian", vegan: "vegan, ask about a specific plant-based food or drink",
    avoid: "added a food exclusion", removed: "removed a food exclusion", clear: "cleared exclusions",
  },
  cooking: {
    beginner: "beginner cook", confident: "confident cook",
    stovetop: "has stovetop", oven: "has oven", microwave: "has microwave", airFryer: "has air fryer",
    riceCooker: "has rice cooker", blender: "has blender",
    noStovetop: "no stovetop", noOven: "no oven", noMicrowave: "no microwave",
    noAirFryer: "no air fryer", noRiceCooker: "no rice cooker", noBlender: "no blender",
  },
  routine: {
    morning: "morning check-in", noon: "noon check-in", afternoon: "afternoon check-in",
    evening: "evening check-in", night: "night check-in",
    half: "used half the demo spinach", finished: "finished the demo spinach",
    still: "still have the demo spinach", tossed: "tossed the demo spinach", reset: "undid the practice reply",
    skip: "skipped remaining kitchen questions", reminders: "requested reminders", later: "declined reminders",
    review: "opened kitchen review", close: "closed kitchen review",
  },
};

const input = z.strictObject({ group: z.enum(["profile", "meals", "cooking", "routine"]), consent: z.literal(1) });
export const tour = new Hono<AppEnv>();
tour.post("/tour", async c => {
  const parsed = input.safeParse(await c.req.json().catch(() => null));
  if (!parsed.success) return c.json({ error: "invalid_request" }, 400);
  const choices = groups[parsed.data.group];
  const schema = z.strictObject(Object.fromEntries(Object.keys(choices).map(key => [key, z.array(z.string().meta({ maxLength: 24 })).length(2)])));
  const styles = ["tiny kitchen puns", "curious questions", "unexpected food pairings", "playful fridge observations", "mini kitchen adventures"];
  const style = styles[Math.floor(Math.random() * styles.length)];
  return structuredResponse(c, {
    model: c.env.TOUR_MODEL, temperature: 1, max_tokens: 480,
    response_format: { type: "json_schema", json_schema: {
      name: "tour", strict: true, schema: z.toJSONSchema(schema, { target: "draft-7" }),
    } },
    messages: [
      { role: "system", content: `You're Sprig, a friendly talking fridge reacting to each independent setup choice.
Write two distinct tiny English exclamations or questions per key. Each must be just 2 or 3 words, 18 characters or fewer. Use a concrete food or playful kitchen detail, never a generic confirmation. Mix warm wit with ${style}.
Be specific to the choice. Vary openings and rhythm. Diet ideas must fit that diet. Never presume dislikes.
For personal details use neutral acknowledgments without repeating or guessing identity, age or name.
No stereotypes, body commentary, health advice, safety assurances, shaming or claims of saving data or enabling settings.
Plain text only. No labels, hashtags, links, markup or emoji.` },
      { role: "user", content: JSON.stringify(choices) },
    ],
  }, schema, lines => {
    // Bound each line independently so a verbose option cannot sink a whole page.
    const replies = Object.fromEntries(Object.entries(lines).map(([key, variants]) => {
      const short = variants.map(line => line.trim()).filter(line =>
        line.length >= 3 && line.length <= 24 && line.split(/\s+/).length <= 4
        && !/[\r\n\u2028\u2029<>#*]|https?:|www\./i.test(line));
      return [key, [...new Set(short)]];
    }));
    return Object.values(replies).some(v => v.length) ? { replies } : null;
  }, { timeoutMs: 6000, xai: false });
});
