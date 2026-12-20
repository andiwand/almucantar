// The kept shots and places, in localStorage. A kept eclipse has only its time: JSON cannot hold the
// data of the core (NaN), so the app calculates the eclipse again.

import type { Shot } from "./search";

export interface KeptPlace {
  latitudeDeg: number;
  longitudeDeg: number;
  name: string;
  groundM: number | null;
}

type KeptShot = Omit<Shot, "eclipse"> & { eclipsePeakUtc?: number };

interface Stored {
  shots: KeptShot[];
  places: KeptPlace[];
}

const KEY = "alidade-kept-v1";
type Storage = Pick<globalThis.Storage, "getItem" | "setItem">;

export const shotKey = (s: Shot | KeptShot) =>
  `${s.subject}:${Math.round(s.unixUtc / 60)}:${placeKey(s.spot)}`;
export const placeKey = (p: { latitudeDeg: number; longitudeDeg: number }) =>
  `${p.latitudeDeg.toFixed(4)},${p.longitudeDeg.toFixed(4)}`;

export class Kept {
  private data: Stored = { shots: [], places: [] };

  /** `eclipseOf` gives the eclipse at a time, as the spot sees it. */
  constructor(
    private readonly storage: Storage,
    private readonly eclipseOf: (peakUtc: number, shot: KeptShot) => Shot["eclipse"],
  ) {
    try {
      const saved = JSON.parse(storage.getItem(KEY) ?? "null") as Partial<Stored> | null;
      this.data = { shots: saved?.shots ?? [], places: saved?.places ?? [] };
    } catch {
      // A damaged entry: start again.
    }
  }

  private save() {
    this.storage.setItem(KEY, JSON.stringify(this.data));
  }

  /** The shots: the next ones first, then the past ones, the newest first. */
  shots(nowS: number): Shot[] {
    const past = (s: KeptShot) => s.pathEndUtc < nowS;
    return [...this.data.shots]
      .sort(
        (a, b) =>
          Number(past(a)) - Number(past(b)) ||
          (past(a) ? b.unixUtc - a.unixUtc : a.unixUtc - b.unixUtc),
      )
      .map(({ eclipsePeakUtc, ...shot }) =>
        eclipsePeakUtc === undefined
          ? shot
          : { ...shot, eclipse: this.eclipseOf(eclipsePeakUtc, shot) },
      );
  }

  hasShot(shot: Shot): boolean {
    return this.data.shots.some((s) => shotKey(s) === shotKey(shot));
  }

  /** Keeps a shot, or removes it. */
  setShot(shot: Shot, keep: boolean) {
    const { eclipse, ...plain } = shot;
    this.data.shots = this.data.shots.filter((s) => shotKey(s) !== shotKey(shot));
    if (keep)
      this.data.shots.push(eclipse ? { ...plain, eclipsePeakUtc: eclipse.event.peakUtc } : plain);
    this.save();
  }

  get places(): readonly KeptPlace[] {
    return this.data.places;
  }

  hasPlace(place: KeptPlace): boolean {
    return this.data.places.some((p) => placeKey(p) === placeKey(place));
  }

  setPlace(place: KeptPlace, keep: boolean) {
    this.data.places = this.data.places.filter((p) => placeKey(p) !== placeKey(place));
    const { latitudeDeg, longitudeDeg, name, groundM } = place;
    if (keep) this.data.places.push({ latitudeDeg, longitudeDeg, name, groundM });
    this.save();
  }
}
