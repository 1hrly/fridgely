// Whole names only. A juice, a different variety or a prepared dish stays distinct.
const aliases = new Map<string, string>();
for (const group of [
  "egg|eggs|chicken egg|chicken eggs", "quail egg|quail eggs",
  "cucumber|cucumbers", "tomatoes|tomato", "potatoes|potato", "sweet potato|sweet potatoes",
  "cabbage|cabbages", "lettuce|lettuces", "carrots|carrot", "onions|onion",
  "bell pepper|bell peppers|capsicum|capsicums", "scallions|scallion|green onion|green onions",
  "zucchini|zucchinis|courgette|courgettes", "eggplant|eggplants|aubergine|aubergines",
  "coriander (cilantro) leaves|cilantro|coriander leaves|fresh coriander", "arugula|rocket",
  "mushrooms|mushroom", "oranges|orange", "apples|apple", "lemons|lemon", "limes|lime",
  "bananas|banana", "avocados|avocado", "pears|pear", "grapes|grape", "mangos|mango|mangoes",
  "strawberries|strawberry", "blueberries|blueberry", "raspberries|raspberry", "yogurt|yoghurt",
]) {
  const [key, ...variants] = group.split("|");
  for (const variant of variants) aliases.set(variant, key);
}

export function groceryKey(name: string) {
  const key = name.trim().toLowerCase().replace(/\s+/g, " ");
  return aliases.get(key) ?? key;
}

// Vision models name the same bunch of herbs or greens differently from scan to scan
// ("parsley" today, "mint" tomorrow). Such a name is only a possible repeat, never a match:
// the person decides. Generic names ("herbs", "greens") belong to both groups.
const lookalikeGroups = new Map<string, string[]>();
for (const [group, names] of [
  ["herb", "mint|parsley|flat leaf parsley|curly parsley|coriander (cilantro) leaves|basil|dill|chives|oregano|thyme|rosemary|sage|tarragon|chervil|lemongrass|curry leaves"],
  ["greens", "spinach|baby spinach|kale|chard|swiss chard|collard greens|watercress|bok choy|pak choi|arugula|microgreens"],
  ["heads", "lettuce|romaine|romaine lettuce|iceberg lettuce|cabbage|green cabbage|napa cabbage|salad|mixed salad|salad leaves"],
  ["herb|greens|heads", "herbs|fresh herbs|mixed herbs|leafy herbs|greens|leafy greens|salad greens|mixed greens|leaves|green leaves"],
] as const) {
  for (const name of names.split("|")) lookalikeGroups.set(name, group.split("|"));
}

function lookalikeGroup(name: string) {
  const key = groceryKey(name).replace(/^(?:fresh|bunch of|a bunch of) /, "");
  return lookalikeGroups.get(groceryKey(key)) ?? lookalikeGroups.get(key.replace(/(?<=[^s])s$/, ""));
}

// True when two differently named groceries could be the same thing on the shelf.
// For produce a qualified name also resembles the plain one ("baby cucumbers", "cucumber").
// Elsewhere it does not: "almond milk" is not "milk".
export function lookalike(a: string, b: string, produce = false) {
  if (groceryKey(a) === groceryKey(b)) return false;
  const left = lookalikeGroup(a), right = lookalikeGroup(b);
  if (left && right && left.some(group => right.includes(group))) return true;
  if (!produce) return false;
  const words = (name: string) => groceryKey(name).split(" ");
  const plain = (long: string, short: string) => {
    const parts = words(long);
    return parts.length > 1 && parts.length <= 3 && !short.includes(" ") && groceryKey(parts.at(-1)!) === groceryKey(short);
  };
  return plain(a, b) || plain(b, a);
}

// A package alone is not an identifiable food. Keep named contents like
// "milk bottle" or "jar of olives", even when the container is visible.
const packaging = /^(?:(?:food|contents|leftovers) in (?:a )?)?(?:(?:small|large|plastic|sealed|opaque|clear|dark|glass|metal|green|blue|red|white|unknown|unidentified|food) )*(?:containers?|bottles?|cans?|jars?|boxes|box|cartons?|packages?)$/i;

export function identifiableFood(name: string) {
  return !packaging.test(name.trim().replace(/\s+/g, " "));
}
