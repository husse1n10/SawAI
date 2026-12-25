// What a place to eat serves, from OpenStreetMap's `cuisine` tag (free text,
// several separated by ";") and from its name: "Urban Sushi" often has no tag.
// The names are the app's (lib/stops/poi.dart, Food).

const WORDS = {
  lebanese: ['lebanese', 'arab', 'middle_eastern', 'mezze'],
  sandwiches: ['sandwich', 'shawarma', 'falafel', 'kebab', 'wrap', 'hot_dog'],
  burgers: ['burger', 'american'],
  pizza: ['pizza', 'italian'],
  chicken: ['chicken', 'wings'],
  seafood: ['seafood', 'fish'],
  asian: ['asian', 'sushi', 'japanese', 'chinese', 'thai', 'indian', 'korean', 'vietnamese', 'noodle'],
};

// Only words that leave no doubt. "Grill" and "snack" can be anything.
const NAMES = {
  lebanese: /mashawi|machawi|lebanese|مشاوي/,
  sandwiches: /[sc]h?awarma|shawerma|fal[ae]f[ei]l|sandwich|شاورما|فلافل|سندويش|ساندويش/,
  burgers: /burger|برغر|برجر/,
  pizza: /pizz[ae]|بيتزا/,
  chicken: /chicken|tawou?k|دجاج|فروج|طاوو?ق/,
  seafood: /sea ?food|\bfish\b|سمك/,
  asian: /sushi|chinese|\bthai\b|سوشي/,
};

export function foodsOf(cuisine, ...names) {
  const parts = (cuisine ?? '')
    .toLowerCase()
    .split(/[;,]/)
    .map((s) => s.trim().replace(/\s+/g, '_'));
  const says = (part, word) => part === word || part === `${word}s` || part.startsWith(`${word}_`);
  const name = names.join(' ').toLowerCase();
  return Object.entries(WORDS)
    .filter(([food, words]) => parts.some((p) => words.some((w) => says(p, w))) || NAMES[food].test(name))
    .map(([food]) => food);
}
