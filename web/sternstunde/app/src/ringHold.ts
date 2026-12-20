// The thing that the dock shows: calm, also while the hand shakes, the time changes, or the dock is
// open. `pickFocus` gives the best thing in the ring for one frame, and this class decides when the
// dock takes it (design/2026-12-20-implementation.md, section 8). Pure, without a clock.

/** Another thing must be the better one for this time. */
const OTHER_S = 0.25;
/** The name goes away when the ring is empty for this time. */
const EMPTY_S = 0.6;
/** The ring takes no new thing for this time after a drag of a strip. */
const AFTER_DRAG_S = 0.8;

export interface Held<T> {
  key: string;
  target: T;
}

export interface RingUpdate<T> {
  /** Seconds. */
  time: number;
  /** The best thing in the ring now (`pickFocus`), or null. */
  pick: Held<T> | null;
  /** True while the dock is open. */
  open: boolean;
  /** True while the app shows another time than now. */
  otherTime: boolean;
  /** True while the user changes the time. */
  dragging: boolean;
}

export class RingHold<T> {
  /** The thing that the user tapped or found. It stays until the cross. */
  private pinned: Held<T> | null = null;
  /** The thing that the dock follows while it is open, or while the app shows another time. */
  private followed: Held<T> | null = null;
  private ring: Held<T> | null = null;
  private rival: Held<T> | null = null;
  private rivalSince = 0;
  private emptySince: number | null = null;
  private quietUntil = -Infinity;
  private last = { open: false, otherTime: false, dragging: false };

  /** The thing that the dock shows. */
  get shown(): Held<T> | null {
    return this.pinned ?? this.followed ?? this.ring;
  }

  /** The thing that the user chose, and not one that the dock follows by itself. */
  get chosen(): T | null {
    return this.pinned?.target ?? null;
  }

  /** True if only the user can let the thing go: then the dock has a cross. */
  get held(): boolean {
    return !!(this.pinned ?? this.followed);
  }

  pin(thing: Held<T>): void {
    this.pinned = thing;
    this.followed = null;
  }

  /** The cross, or a tap on the empty sky: the ring is free until the next change of the time. */
  letGo(): void {
    this.pinned = this.followed = this.ring = null;
    this.calm();
  }

  update({ time, pick, open, otherTime, dragging }: RingUpdate<T>): Held<T> | null {
    const { last } = this;
    const follow = open || otherTime;
    const begins =
      (open && !last.open) || (otherTime && !last.otherTime) || (dragging && !last.dragging);
    this.last = { open, otherTime, dragging };
    if (dragging) this.quietUntil = time + AFTER_DRAG_S;
    // The ring still has the thing from before the change.
    if (follow && begins && !this.pinned) this.followed ??= this.ring;
    if (!follow) this.followed = null;
    if (this.held) {
      // After the hold, the name goes or stays by the same rules as each other one.
      this.ring = this.shown;
      this.calm();
    } else if (time >= this.quietUntil) this.look(time, pick);
    else this.calm();
    return this.shown;
  }

  private calm() {
    this.rival = null;
    this.emptySince = null;
  }

  private look(time: number, pick: Held<T> | null) {
    if (!this.ring || pick?.key === this.ring.key) {
      // The first name comes at once.
      this.ring = pick;
      this.calm();
    } else if (!pick) {
      this.rival = null;
      this.emptySince ??= time;
      if (time - this.emptySince >= EMPTY_S) this.ring = null;
    } else {
      this.emptySince = null;
      if (this.rival?.key !== pick.key) this.rivalSince = time;
      this.rival = pick;
      if (time - this.rivalSince < OTHER_S) return;
      this.ring = pick;
      this.calm();
    }
  }
}
