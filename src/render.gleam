//// Convert each shape into a list of points called a RenderPath.


import gleam/int
import gleam/list
import shape.{
  type Path, type Point, type Shape, Arc, Circle, ColorLine, Line, Point, Rainbow,
  }

/// One path as canvas.mjs setDrawing consumes it (field by field): the
/// polyline, stroke colour/width, and the start and end times (in tenths of a second)
/// between which the reveal runs — so the renderer's clock needs no shape
/// knowledge.
pub type RenderPath {
  RenderPath(
    points: List(Point),
    thickness: Float,
    color: String,
    start: Float,
    end: Float,
  )
}

// ── The canvas (canvas.mjs) ───────────────────────────────────────────────────

/// Replace the drawing being animated in the page's
/// `<canvas id="animation-canvas">` element. If that element doesn't appear within
/// about 10 seconds, this logs an error to the browser console. This keeps the
/// current time, so a drawing that replaces a finished one appears complete. To
/// animate it from the start, also call reset_clock.
@external(javascript, "./canvas.mjs", "setDrawing")
pub fn set_drawing(paths: List(RenderPath)) -> Nil

/// Set the animation's speed, as a multiple of its normal speed: 1.0 is normal and
/// is where it starts, 0.0 pauses, and a negative rate plays it backward.
/// Time stops at the start of the drawing and when its last path finishes, so
/// playing a finished drawing again takes a call to reset_clock.
@external(javascript, "./canvas.mjs", "setSpeed")
pub fn set_speed(rate: Float) -> Nil

/// Jump the animation back to its start, where the canvas is empty.
@external(javascript, "./canvas.mjs", "resetClock")
pub fn reset_clock() -> Nil

@external(javascript, "./trig_ffi.mjs", "sin")
fn sin(x: Float) -> Float

@external(javascript, "./trig_ffi.mjs", "cos")
fn cos(x: Float) -> Float

// How many pieces a curve (or a rainbow line) gets split into.
const pieces = 60

pub fn render_path(path: Path, color: String) -> RenderPath {
  RenderPath(
    points(path.shape),
    path.thickness,
    color_of(path.shape, color),
    path.start,
    path.end,
  )
}

/// Like render_path, but a Rainbow gets split into short pieces (each with its
/// own color and its own slice of the time).
pub fn render_paths(path: Path, color: String) -> List(RenderPath) {
  case path.shape {
    Rainbow(inner) -> {
      let pts = case inner {
        Line(a, b) -> line_points(a, b)
        _ -> points(inner)
      }
      rainbow(pts, path, 0, list.length(pts) - 1)
    }
    _ -> [render_path(path, color)]
  }
}

fn points(shape: Shape) -> List(Point) {
  case shape {
    Line(a, b) -> [a, b]
    ColorLine(a, b, _) -> line_points(a, b)
    Circle(c, r, _) -> arc_points(c, r, 0.0, 360.0)
    Arc(c, r, from, to, _) -> arc_points(c, r, from, to)
    Rainbow(inner) -> points(inner)
  }
}

// (a plain Line keeps the app's color, and the new shapes use their hue)
fn color_of(shape: Shape, color: String) -> String {
  case shape {
    Line(_, _) -> color
    ColorLine(_, _, hue) | Circle(_, _, hue) | Arc(_, _, _, _, hue) -> hsl(hue)
    Rainbow(inner) -> color_of(inner, color)
  }
}

fn hsl(hue: Int) -> String {
  "hsl(" <> int.to_string(hue) <> ", 90%, 60%)"
}

fn line_points(a: Point, b: Point) -> List(Point) {
  steps(0, fn(t) {
    Point(a.x +. { b.x -. a.x } *. t, a.y +. { b.y -. a.y } *. t)
  })
}

// sin and cos need radians so the degrees will get converted first
fn arc_points(c: Point, r: Float, from: Float, to: Float) -> List(Point) {
  steps(0, fn(t) {
    let angle = { from +. { to -. from } *. t } *. 3.14159265 /. 180.0
    Point(c.x +. r *. cos(angle), c.y +. r *. sin(angle))
  })
}

// The points f(0.0) up to f(1.0), in equal steps.
fn steps(i: Int, f: fn(Float) -> Point) -> List(Point) {
  case i > pieces {
    True -> []
    False -> [f(int.to_float(i) /. int.to_float(pieces)), ..steps(i + 1, f)]
  }
}

fn rainbow(pts: List(Point), path: Path, i: Int, n: Int) -> List(RenderPath) {
  case pts {
    [a, b, ..rest] -> {
      let time = fn(k) {
        path.start
        +. { path.end -. path.start } *. int.to_float(k) /. int.to_float(n)
      }
      [
        RenderPath([a, b], path.thickness, hsl(i * 360 / n), time(i), time(i + 1)),
        ..rainbow([b, ..rest], path, i + 1, n)
      ]
    }
    _ -> []
  }
}
