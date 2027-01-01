/** Password check for stats.1hrl.com. Phones can type the same characters in
 * another Unicode form or paste a stray space, so both sides are normalized. */
const digest = async (value: string) => crypto.subtle.digest("SHA-256", new TextEncoder().encode(value));
const tidy = (value: string) => value.normalize("NFC").trim();

export const passwordMatches = async (given: string, expected: string) =>
  crypto.subtle.timingSafeEqual(await digest(tidy(given)), await digest(tidy(expected)));
