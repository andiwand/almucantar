// The plan as one sentence: "The moon behind Großglockner from where I am." Each underlined word
// opens its choices. Pure functions.

import { subjectOf } from "./search";
import type { SubjectId } from "./search";

/** What the user wants to catch. "all" is everything in the sky. */
export type Wanted = SubjectId | "all" | "eclipse";

export interface Plan {
  subject: Wanted;
  /** Behind one landmark, or over the horizon with all its peaks. */
  behind: "landmark" | "horizon";
  /** From one spot, or from each spot where it works. */
  from: "spot" | "anywhere";
  /** The name of the landmark, and of the spot. */
  landmark: string;
  spot: string;
  days: string;
}

export type WordId = "subject" | "behind" | "from" | "days";

/** A part of the sentence: plain text, or a word that the user can change. */
export type Part = string | { word: WordId; text: string };

export function sentence(p: Plan): Part[] {
  const from: Part = {
    word: "from",
    text: p.from === "anywhere" ? "wherever it works" : p.spot || "your spot",
  };
  if (p.subject === "eclipse")
    return [
      "The next ",
      { word: "subject", text: "eclipses" },
      " from ",
      { ...from, text: p.spot },
    ];
  const name = p.subject === "all" ? "" : subjectOf(p.subject).name;
  const planet = ["venus", "jupiter", "saturn", "mars"].includes(p.subject);
  const subject: Part = {
    word: "subject",
    text:
      p.subject === "all"
        ? "Everything"
        : name === "Milky Way"
          ? name
          : planet
            ? name
            : name.toLowerCase(),
  };
  const start: Part[] = planet || p.subject === "all" ? [subject] : ["The ", subject];
  if (p.behind === "landmark")
    return [
      ...start,
      " behind ",
      { word: "behind", text: p.landmark || "a landmark" },
      " from ",
      from,
    ];
  return [
    ...start,
    " over ",
    { word: "behind", text: "the horizon" },
    " from ",
    from,
    " in ",
    { word: "days", text: p.days },
  ];
}

/** A plan that the app can answer: not each combination of the words has a search. */
export function settle(p: Pick<Plan, "subject" | "behind" | "from">, changed: WordId) {
  const next = { subject: p.subject, behind: p.behind, from: p.from };
  if (next.subject === "eclipse" || next.subject === "all") {
    // A landmark needs one subject. The last change of the user wins.
    if (changed === "subject") {
      next.behind = "horizon";
      next.from = "spot";
    } else if (next.behind === "landmark" || next.from === "anywhere") {
      next.subject = "moon";
    }
  }
  // "Wherever it works" needs a landmark, because the line of the spots starts there.
  if (next.from === "anywhere" && next.behind === "horizon") {
    if (changed === "from") next.behind = "landmark";
    else next.from = "spot";
  }
  return next;
}
