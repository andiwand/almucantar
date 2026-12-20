// The strip of the light: the color of the sky from the start to the end of the path of a shot.

import type { Almucantar, Observer } from "@almucantar/core";
import { roundRect } from "@almucantar/web-shared/canvas";
import { css, skyColors } from "@almucantar/web-shared/panorama";
import { Strip, drawHandle, drawLabels } from "@almucantar/web-shared/strip";

export interface LightRange {
  startUtc: number;
  endUtc: number;
  /** The time of the shot: a small mark on the strip. */
  markUtc: number;
  at: Observer;
  format(unixS: number): string;
}

export class LightStrip {
  private readonly strip: Strip;
  /** False if the time is before or after the strip: then it has no handle. */
  private inside = true;

  constructor(
    almucantar: Pick<Almucantar, "sunPosition">,
    canvas: HTMLCanvasElement,
    private range: LightRange,
    onInput: (unixS: number) => void,
  ) {
    const minutes = () => Math.max(1, Math.round((this.range.endUtc - this.range.startUtc) / 60));
    this.strip = new Strip(
      canvas,
      {
        label: "Time",
        min: 0,
        max: minutes(),
        step: 1,
        bigStep: 15,
        text: (m) => this.range.format(this.range.startUtc + m * 60),
        draw: (ctx, width, height, x, value) => {
          const r = this.range;
          const bottom = height - 24;
          const gradient = ctx.createLinearGradient(x(0), 0, x(minutes()), 0);
          for (let i = 0; i <= 12; i++) {
            const t = r.startUtc + ((r.endUtc - r.startUtc) * i) / 12;
            const sun = almucantar.sunPosition(t, r.at, { refraction: false }).altitudeDeg;
            gradient.addColorStop(i / 12, css(skyColors(sun)[1]));
          }
          ctx.fillStyle = gradient;
          ctx.strokeStyle = "rgba(255, 236, 214, 0.35)";
          ctx.beginPath();
          roundRect(ctx, x(0), 12, x(minutes()) - x(0), bottom - 12, 11);
          ctx.fill();
          ctx.stroke();
          const mark = (r.markUtc - r.startUtc) / 60;
          if (mark >= 0 && mark <= minutes()) {
            ctx.fillStyle = "#ffcf9c";
            ctx.beginPath();
            roundRect(ctx, x(mark) - 1.5, 1, 3, 8, 1.5);
            ctx.fill();
          }
          drawLabels(ctx, width, height - 4, [
            { x: 0, text: r.format(r.startUtc) },
            { x: width, text: r.format(r.endUtc) },
          ]);
          if (this.inside) drawHandle(ctx, x(value), 8, bottom);
        },
        onInput: (m) => onInput(this.range.startUtc + m * 60),
      },
      0,
    );
  }

  set(range: LightRange) {
    this.range = range;
    this.strip.configure({
      max: Math.max(1, Math.round((range.endUtc - range.startUtc) / 60)),
    });
  }

  render(unixS: number) {
    const { startUtc, endUtc } = this.range;
    this.inside = unixS >= startUtc - 60 && unixS <= endUtc + 60;
    this.strip.render(Math.round((unixS - startUtc) / 60), String(this.inside));
  }
}
