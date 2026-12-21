// The strip: a drawn control for a value, for example the time on the shape of the day. The user
// drags it. For the keyboard and the screen reader it is a slider with steps.

import { roundRect } from "./canvas";

export interface StripOptions {
  label: string;
  min: number;
  max: number;
  /** The step of the arrow keys, and of Page Up and Page Down. */
  step: number;
  bigStep: number;
  /** The smallest step of a drag. The default is `step`. */
  dragStep?: number;
  /** The value in words, for the screen reader. */
  text(value: number): string;
  /** Draws the strip into `width` x `height` CSS pixels. `x` gives the place of a value. */
  draw(
    ctx: CanvasRenderingContext2D,
    width: number,
    height: number,
    x: (value: number) => number,
    value: number,
  ): void;
  onInput(value: number): void;
  /** For a dial, the scale moves under a fixed mark: a drag to the left increases the value. */
  dial?: boolean;
}

/** The value after a key, or null if the key is not for the strip. */
export function keyValue(
  key: string,
  value: number,
  o: Pick<StripOptions, "min" | "max" | "step" | "bigStep">,
): number | null {
  const clamp = (v: number) => Math.min(o.max, Math.max(o.min, v));
  switch (key) {
    case "ArrowRight":
    case "ArrowUp":
      return clamp(value + o.step);
    case "ArrowLeft":
    case "ArrowDown":
      return clamp(value - o.step);
    case "PageUp":
      return clamp(value + o.bigStep);
    case "PageDown":
      return clamp(value - o.bigStep);
    case "Home":
      return o.min;
    case "End":
      return o.max;
    default:
      return null;
  }
}

/** A finger moves this far before it is a drag or a pull. */
const SLOP_PX = 7;

/** A sideways drag changes the strip. A vertical pull belongs to the dock or to the page. */
export function gestureOf(dx: number, dy: number): "drag" | "pull" | null {
  if (Math.hypot(dx, dy) < SLOP_PX) return null;
  return Math.abs(dx) > Math.abs(dy) ? "drag" : "pull";
}

/** The space at both ends, so the handle does not leave the canvas. */
const PAD = 9;

export class Strip {
  /** True while the user drags the strip. */
  dragging = false;
  private value: number;
  private key = "";

  constructor(
    private readonly canvas: HTMLCanvasElement,
    private options: StripOptions,
    value: number,
  ) {
    this.value = value;
    canvas.tabIndex = 0;
    canvas.setAttribute("role", "slider");
    this.aria();
    let start: { x: number; y: number; value: number } | null = null;
    const perPixel = () =>
      (this.options.max - this.options.min) / Math.max(1, this.canvas.clientWidth - 2 * PAD);
    const take = (raw: number) => {
      const o = this.options;
      const step = o.dragStep ?? o.step;
      this.input(Math.min(o.max, Math.max(o.min, Math.round(raw / step) * step)));
    };
    /** The value below the finger. */
    const valueAt = (e: PointerEvent) => {
      const x = e.clientX - this.canvas.getBoundingClientRect().left;
      return this.options.dial
        ? this.value + (x - this.canvas.clientWidth / 2) * perPixel()
        : this.options.min + (x - PAD) * perPixel();
    };
    canvas.addEventListener("pointerdown", (e) => {
      start = { x: e.clientX, y: e.clientY, value: this.value };
      this.dragging = false;
    });
    canvas.addEventListener("pointermove", (e) => {
      if (!start) return;
      if (!this.dragging) {
        const gesture = gestureOf(e.clientX - start.x, e.clientY - start.y);
        if (gesture === "pull") start = null;
        if (gesture !== "drag") return;
        this.dragging = true;
        canvas.setPointerCapture(e.pointerId);
      }
      take(this.options.dial ? start!.value - (e.clientX - start!.x) * perPixel() : valueAt(e));
    });
    canvas.addEventListener("pointerup", (e) => {
      if (start && !this.dragging) take(valueAt(e));
      start = null;
      this.dragging = false;
    });
    canvas.addEventListener("pointercancel", () => {
      start = null;
      this.dragging = false;
    });
    canvas.addEventListener("keydown", (e) => {
      const next = keyValue(e.key, this.value, this.options);
      if (next === null) return;
      e.preventDefault();
      e.stopPropagation();
      this.input(next);
    });
  }

  private input(value: number) {
    if (value === this.value) return;
    this.value = value;
    this.options.onInput(value);
    this.key = "";
  }

  /** Changes the limits, the texts, or the drawing. */
  configure(options: Partial<StripOptions>) {
    this.options = { ...this.options, ...options };
    this.key = "";
  }

  private aria() {
    const { label, min, max, text } = this.options;
    const set = (name: string, v: string) => this.canvas.setAttribute(name, v);
    set("aria-label", label);
    set("aria-valuemin", String(min));
    set("aria-valuemax", String(max));
    set("aria-valuenow", String(Math.round(this.value)));
    set("aria-valuetext", text(this.value));
  }

  /** Draws the strip if the value, the size, or `key` (all other data of the drawing) changed. */
  render(value: number, key = "") {
    const width = this.canvas.clientWidth;
    const height = this.canvas.clientHeight;
    if (!width || !height) return;
    const dpr = window.devicePixelRatio || 1;
    const next = `${value}:${width}:${height}:${dpr}:${key}`;
    if (next === this.key) return;
    this.key = next;
    this.value = value;
    this.aria();
    this.canvas.width = Math.round(width * dpr);
    this.canvas.height = Math.round(height * dpr);
    const ctx = this.canvas.getContext("2d")!;
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    const { min, max, dial } = this.options;
    const k = (width - 2 * PAD) / (max - min || 1);
    const x = dial
      ? (v: number) => width / 2 + (v - value) * k
      : (v: number) => PAD + (v - min) * k;
    this.options.draw(ctx, width, height, x, value);
  }
}

const FONT = "12px system-ui, sans-serif";

/** The white handle of a strip: a line with a knob at the base line. */
export function drawHandle(
  ctx: CanvasRenderingContext2D,
  x: number,
  top: number,
  bottom: number,
  color = "#fff",
) {
  ctx.fillStyle = color;
  ctx.beginPath();
  roundRect(ctx, x - 1.5, top, 3, bottom - top, 1.5);
  ctx.fill();
  ctx.beginPath();
  ctx.arc(x, bottom, 6.5, 0, 2 * Math.PI);
  ctx.fill();
}

/** The labels under a strip. A label that would touch an earlier one is left out. */
export function drawLabels(
  ctx: CanvasRenderingContext2D,
  width: number,
  y: number,
  labels: { x: number; text: string }[],
  color = "rgba(255, 255, 255, 0.78)",
) {
  ctx.font = FONT;
  ctx.fillStyle = color;
  ctx.textAlign = "center";
  const used: [number, number][] = [];
  for (const l of labels) {
    const half = ctx.measureText(l.text).width / 2;
    const x = Math.min(width - half - 1, Math.max(half + 1, l.x));
    if (used.some(([a, b]) => x + half + 6 > a && x - half - 6 < b)) continue;
    used.push([x - half, x + half]);
    ctx.fillText(l.text, x, y);
  }
}

export interface CurveStyle {
  /** The fill before and after the handle. */
  past: string;
  future: string;
  handle?: string;
  label?: string;
  /** The handle ends at the curve, and not at the top of the strip. */
  handleToCurve?: boolean;
}

/** The shortest line of a handle to the curve, in CSS pixels. */
const HANDLE_MIN = 12;

/** The altitude of `points` (value and altitude, sorted by value) at `value`, linear between them. */
export function altitudeAt(points: [number, number][], value: number): number {
  if (!points.length) return 0;
  if (value <= points[0][0]) return points[0][1];
  for (let i = 1; i < points.length; i++) {
    const [v1, a1] = points[i];
    if (value <= v1) {
      const [v0, a0] = points[i - 1];
      return v1 === v0 ? a1 : a0 + ((a1 - a0) * (value - v0)) / (v1 - v0);
    }
  }
  return points[points.length - 1][1];
}

/**
 * Draws the height of a body over the time: `points` are the value and the altitude. Only the part
 * over the horizon shows.
 */
export function drawCurve(
  ctx: CanvasRenderingContext2D,
  width: number,
  height: number,
  x: (value: number) => number,
  value: number | null,
  points: [number, number][],
  labels: { at: number; text: string }[],
  style: CurveStyle,
) {
  const base = height - (labels.length ? 24 : 2);
  const top = 6;
  const highest = Math.max(20, ...points.map(([, a]) => a));
  const y = (altitude: number) => base - (Math.max(0, altitude) / highest) * (base - top - 4);
  const shape = new Path2D();
  shape.moveTo(x(points[0][0]), base);
  for (const [v, a] of points) shape.lineTo(x(v), y(a));
  shape.lineTo(x(points[points.length - 1][0]), base);
  shape.closePath();
  ctx.fillStyle = style.future;
  ctx.fill(shape);
  if (value !== null) {
    ctx.save();
    ctx.beginPath();
    ctx.rect(0, 0, x(value), height);
    ctx.clip();
    ctx.fillStyle = style.past;
    ctx.fill(shape);
    ctx.restore();
  }
  ctx.fillStyle = "rgba(255, 255, 255, 0.35)";
  ctx.fillRect(x(points[0][0]), base, x(points[points.length - 1][0]) - x(points[0][0]), 1.2);
  drawLabels(
    ctx,
    width,
    height - 4,
    labels.map((l) => ({ x: x(l.at), text: l.text })),
    style.label,
  );
  if (value === null) return;
  // A handle to the curve ends at the height of the curve at the value, and has a short line also
  // below the horizon.
  const handleTop = style.handleToCurve
    ? Math.max(top - 4, Math.min(base - HANDLE_MIN, y(altitudeAt(points, value))))
    : top - 4;
  drawHandle(ctx, x(value), handleTop, base, style.handle);
}
