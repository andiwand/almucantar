// The selected time of a sky view: now, or a day and a minute on the wall clock of the place.

import { fromWallTime, startOfDay, wallTime } from "./zone";

export class Clock {
  dayOffset = 0;
  /** null: the time of day of now. */
  minuteOfDay: number | null = null;
  private saved: { dayOffset: number; minuteOfDay: number | null } | null = null;

  constructor(public zone: string) {}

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
    this.dayOffset = 0;
    this.minuteOfDay = null;
  }

  /** Selects a time, for example the best time of a star. */
  select(unixS: number): void {
    const now = wallTime(this.zone, Date.now());
    const then = wallTime(this.zone, unixS * 1000);
    const days = (w: typeof now) => Date.UTC(w.year, w.month - 1, w.day) / 86_400_000;
    this.dayOffset = days(then) - days(now);
    this.minuteOfDay = then.hour * 60 + then.minute;
  }

  /** Goes to now for the alignment, and back to the selected time afterwards. */
  pause(): void {
    this.saved = { dayOffset: this.dayOffset, minuteOfDay: this.minuteOfDay };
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
