// Small additions to the canvas of the browser.

type Path = Pick<CanvasRenderingContext2D, "moveTo" | "arcTo" | "closePath"> &
  Partial<Pick<CanvasRenderingContext2D, "roundRect">>;

/** Adds a rectangle with round corners to the path. Safari before 16 has no `roundRect`. */
export function roundRect(
  ctx: Path,
  x: number,
  y: number,
  width: number,
  height: number,
  radius: number,
): void {
  if (ctx.roundRect) return ctx.roundRect(x, y, width, height, radius);
  const r = Math.min(radius, Math.abs(width) / 2, Math.abs(height) / 2);
  const [right, bottom] = [x + width, y + height];
  ctx.moveTo(x + width / 2, y);
  ctx.arcTo(right, y, right, bottom, r);
  ctx.arcTo(right, bottom, x, bottom, r);
  ctx.arcTo(x, bottom, x, y, r);
  ctx.arcTo(x, y, right, y, r);
  ctx.closePath();
}
