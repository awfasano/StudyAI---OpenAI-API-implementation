"use strict";
module.exports = function (HttpsError) {
  function validateDeckCards(data) {
    const validText = (value, limit) => typeof value === "string" && value.trim() && value.length <= limit;
    if (!data || !Array.isArray(data.cards) || !data.cards.length || data.cards.length > 100 ||
        ["topic", "field", "subject"].some((key) => data[key] !== undefined && (typeof data[key] !== "string" || data[key].length > 200)) ||
        data.cards.some((card) => !card || !validText(card.term, 700) || !validText(card.definition, 3000))) {
      throw new HttpsError("failed-precondition", "This deck needs valid notes and 1–100 bounded cards before it can be shared or imported.");
    }
    const cards = data.cards.map(({term, definition}) => ({term, definition}));
    if (Buffer.byteLength(JSON.stringify(cards), "utf8") > 200000) {
      throw new HttpsError("failed-precondition", "This deck is too large to share. Split it into smaller decks.");
    }
    return cards;
  }
  return {validateDeckCards};
};
