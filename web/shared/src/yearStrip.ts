// The strip of the date: the next 12 months, with the length of the day or of the night as a band.

import { DayKind } from "@almucantar/core";
import type { Almucantar, Observer } from "@almucantar/core";
import type { Clock } from "./clock";
import { Strip, drawHandle, drawLabels } from "./strip";
import { wallTime } from "./zone";

export interface YearStripDeps {
  almucantar: Pick<Almucantar, "sunEvents">;
  canvas: HTMLCanvasElement;
  clock: Clock;
  observer(): Observer;
  /** The band is the length of the night in place of the day. */
  night?: boolean;
  color: string;
}

export interface YearStrip {
  /** True while the user drags the strip. */
  readonly dragging: boolean;
  render(): void;
}

export function setupYearStrip(deps: YearStripDeps): YearStrip {
  const { almucantar, clock } = deps;
  // The strip starts with this month. Each date of the next 12 months is on it.
  const firstDay = () => 1 - wallTime(clock.zone, Date.now()).day;
  let min = firstDay();
  const max = 365;
  type Band = { key: string; points: [number, number][]; months: { at: number; text: string }[] };
  let cache: Band | null = null;

  function band(): Band {
    const observer = deps.observer();
    const key = `${clock.startOfDay(0)}:${observer.latitudeDeg}:${observer.longitudeDeg}`;
    if (cache?.key === key) return cache;
    const points: Band["points"] = [];
    const months: Band["months"] = [];
    let before = "";
    for (let day = min; day <= max; day++) {
      const start = clock.startOfDay(day);
      const month = clock.date(start + 43200, {
        month: "short",
        weekday: undefined,
        day: undefined,
      });
      if (month !== before) months.push({ at: day, text: month });
      before = month;
      if ((day - min) % 10 && day !== max) continue;
      const e = almucantar.sunEvents(observer, start, start + 86400);
      const [rise, set] = [true, false].map(
        (r) => e.crossings.find((c) => c.rising === r)?.unixUtc,
      );
      const hours =
        e.kind === DayKind.polarDay
          ? 24
          : e.kind === DayKind.polarNight || rise === undefined || set === undefined
            ? 0
            : ((((set - rise) / 3600) % 24) + 24) % 24;
      points.push([day, deps.night ? 24 - hours : hours]);
    }
    cache = { key, points, months };
    return cache;
  }

  const strip = new Strip(
    deps.canvas,
    {
      label: "Date",
      min,
      max,
      step: 1,
      bigStep: 30,
      text: () => clock.date(clock.time, { month: "long", weekday: "long" }),
      draw: (c, w, h, x, value) => {
        const { points, months } = band();
        const middle = (h - 20) / 2 + 2;
        const half = (hours: number) => 2 + (hours / 24) * (middle - 4);
        c.fillStyle = deps.color;
        c.beginPath();
        points.forEach(([day, hours]) => c.lineTo(x(day), middle - half(hours)));
        [...points].reverse().forEach(([day, hours]) => c.lineTo(x(day), middle + half(hours)));
        c.closePath();
        c.fill();
        drawLabels(
          c,
          w,
          h - 3,
          months.filter((_, i) => i % 2 === 0).map((m) => ({ x: x(m.at + 14), text: m.text })),
        );
        drawHandle(c, x(value), 1, h - 22);
      },
      onInput: (value) => (clock.dayOffset = value),
    },
    0,
  );
  return {
    get dragging() {
      return strip.dragging;
    },
    render() {
      const { latitudeDeg, longitudeDeg } = deps.observer();
      // The app can stay open over midnight.
      const first = firstDay();
      if (first !== min) {
        min = first;
        strip.configure({ min });
      }
      strip.render(clock.dayOffset, `${latitudeDeg}:${longitudeDeg}`);
    },
  };
}
