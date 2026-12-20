import { expect, test, vi } from "vitest";
import { roundRect } from "../src/canvas";

test("without roundRect of the browser, arcs draw the corners", () => {
  const path = { moveTo: vi.fn(), arcTo: vi.fn(), closePath: vi.fn() };
  roundRect(path, 10, 20, 3, 40, 8);
  expect(path.moveTo).toHaveBeenCalledWith(11.5, 20);
  // The radius is at most half of the shorter side.
  expect(path.arcTo.mock.calls).toEqual([
    [13, 20, 13, 60, 1.5],
    [13, 60, 10, 60, 1.5],
    [10, 60, 10, 20, 1.5],
    [10, 20, 13, 20, 1.5],
  ]);
  expect(path.closePath).toHaveBeenCalledOnce();
});

test("the roundRect of the browser comes first", () => {
  const path = { moveTo: vi.fn(), arcTo: vi.fn(), closePath: vi.fn(), roundRect: vi.fn() };
  roundRect(path, 1, 2, 3, 4, 1);
  expect(path.roundRect).toHaveBeenCalledWith(1, 2, 3, 4, 1);
  expect(path.moveTo).not.toHaveBeenCalled();
});
