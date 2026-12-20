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

// A package alone is not an identifiable food. Keep named contents like
// "milk bottle" or "jar of olives", even when the container is visible.
const packaging = /^(?:(?:food|contents|leftovers) in (?:a )?)?(?:(?:small|large|plastic|sealed|opaque|clear|dark|glass|metal|green|blue|red|white|unknown|unidentified|food) )*(?:containers?|bottles?|cans?|jars?|boxes|box|cartons?|packages?)$/i;

export function identifiableFood(name: string) {
  return !packaging.test(name.trim().replace(/\s+/g, " "));
}
