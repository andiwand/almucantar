// The selected time of a sky view: now, or a day and a minute on the wall clock of the place.

import { fromWallTime, startOfDay, wallTime } from "./zone";

export class Clock {
  /** The chosen date in days since 1970, or null for today. It does not move at midnight. */
  private date0: number | null = null;
  private minute0: number | null = null;
  private saved: { date0: number | null; minute0: number | null } | null = null;

  constructor(public zone: string) {}

  /** The date of today at the place, in days since 1970. */
  private today(unixMs = Date.now()): number {
    const w = wallTime(this.zone, unixMs);
    return Date.UTC(w.year, w.month - 1, w.day) / 86_400_000;
  }

  /** The chosen day as an offset to today. */
  get dayOffset(): number {
    return this.date0 === null ? 0 : this.date0 - this.today();
  }
  set dayOffset(days: number) {
    this.date0 = days === 0 && this.minute0 === null ? null : this.today() + days;
  }

  /** The chosen minute of the day. null: the time of day of now. */
  get minuteOfDay(): number | null {
    return this.minute0;
  }
  set minuteOfDay(minute: number | null) {
    // A chosen time belongs to its date.
    if (minute !== null) this.date0 ??= this.today();
    this.minute0 = minute;
  }

  get isNow(): boolean {
    return this.minuteOfDay === null && this.dayOffset === 0;
  }

  /** The minute of the day that shows, from 0 to 1439. */
  get minute(): number {
    if (this.minuteOfDay !== null) return this.minuteOfDay;
    const now = wallTime(this.zone, Date.now());
    return now.hour * 60 + now.minute;
  }

  /** The selected time in Unix seconds. */
  get time(): number {
    return this.isNow ? Date.now() / 1000 : this.at(this.dayOffset, this.minute);
  }

  /** A minute of the wall clock on the day `offsetDays` after today, in Unix seconds. */
  at(offsetDays: number, minute: number): number {
    const now = wallTime(this.zone, Date.now());
    // The wall clock time, not midnight + minutes, because a day with a DST change has 23 or 25 h.
    const [hour, min] = [Math.floor(minute / 60), minute % 60];
    return fromWallTime(this.zone, now.year, now.month, now.day + offsetDays, hour, min) / 1000;
  }

  /** The start of the day `offsetDays` after today, in Unix seconds. */
  startOfDay(offsetDays = this.dayOffset): number {
    return startOfDay(this.zone, Date.now(), offsetDays);
  }

  setNow(): void {
    this.date0 = null;
    this.minute0 = null;
  }

  /** Selects a time, for example the best time of a star. */
  select(unixS: number): void {
    const then = wallTime(this.zone, unixS * 1000);
    this.date0 = this.today(unixS * 1000);
    this.minute0 = then.hour * 60 + then.minute;
  }

  /** Goes to now for the alignment, and back to the selected time afterwards. */
  pause(): void {
    this.saved = { date0: this.date0, minute0: this.minute0 };
    this.setNow();
  }
  resume(): void {
    if (this.saved) Object.assign(this, this.saved);
    this.saved = null;
  }

  hhmm(unixS: number): string {
    return new Date(unixS * 1000).toLocaleTimeString([], {
      hour: "numeric",
      minute: "2-digit",
      timeZone: this.zone,
    });
  }

  date(unixS: number, options: Intl.DateTimeFormatOptions = {}): string {
    return new Date(unixS * 1000).toLocaleDateString([], {
      weekday: "short",
      day: "numeric",
      month: "short",
      timeZone: this.zone,
      ...options,
    });
  }
}
