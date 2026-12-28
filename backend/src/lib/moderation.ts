// Shared kitchens only accept short plain-text names. Never send household content to AI.
export function allowedLabel(value: string) {
  const text = value.normalize("NFKC").toLowerCase();
  if (!/^[\p{L}\p{M}\p{N} ,.'’&()+%/-]+$/u.test(text) || /(?:www\.|\.(?:com|net|org)\b)/u.test(text)) return false;
  const words = text.normalize("NFD").replace(/\p{M}/gu, "").replace(/[^a-z0-9]+/g, " ");
  return !/\b(?:fuck\w*|shit\w*|bitch\w*|cunt|nigg[ae]\w*|faggot\w*|porn\w*|nudes?|rape|kys|kill (?:you|yourself)|hurt you)\b/.test(words)
    && !/(?:killyourself|fuckyou|sendnudes)/.test(words.replaceAll(" ", ""));
}
