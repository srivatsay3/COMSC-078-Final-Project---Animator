//// Animator -- an application for program-generated drawings.

import builtins
import drawing
import editor
import errors
import gleam/float
import gleam/int
import gleam/list
import gleam/option.{type Option, None, Some}
import gleam/result
import lustre
import lustre/attribute as attr
import lustre/effect.{type Effect}
import lustre/element.{type Element}
import lustre/element/html
import lustre/event
import parser
import render
import shape.{type Path}

/// Your app's public address, once you've deployed it in Problem 13, such as
/// "https://your-username.github.io/animator/".
pub const public_url = ""

/// Set to True if you would like your app's URL included in the course gallery.
pub const include_app_in_gallery = False

/// A link to your video from Problem 14, which anyone with the link can watch.
pub const video_url = ""

/// Set to True if you would like your video included in the course gallery.
pub const include_video_in_gallery = False

const default_code =
  "fn draw(shape_slider: Int) -> List(Path) {\n  [Path(Line(Point(0, 0), Point(100, 100)), 0, 10, 2)]\n}\n"

// ── Model ──────────────────────────────────────────────────────────────────────

pub type Model {
  Model(
    // The code in the editor.
    source: String,
    // Whether the code editor is shown.
    code_open: Bool,
    // The message from the most recent run of the code, if it failed. The canvas
    // keeps showing the last drawing that worked.
    error: Option(String),
    // The value passed to draw as shape_slider.
    shape: Int,
    // The animation's speed: 1.0 is normal, 0.0 paused, negative plays backward.
    speed: Float,
  )
}

pub type Msg {
  SetCode(String)

  // Slider controls (each carries the slider's new value as text)
  SetShape(String)
  SetSpeed(String)

  // Layout controls
  ToggleCode
}

// ── Init ───────────────────────────────────────────────────────────────────────

pub fn init(_flags: Nil) -> #(Model, Effect(Msg)) {
  #(
    Model(source: "", code_open: True, error: None, shape: 10, speed: 1.0),
    // Effects that happen automatically at the start go here.
    effect.batch([
      editor.mount(default_code, SetCode),
      effect.from(fn(dispatch) { dispatch(SetCode(default_code)) }),
    ]),
  )
}

// Parse and evaluate a draw function at the given shape-slider value, returning
// the rendered paths on success, or a human-readable message on failure.
fn run_source(shape_slider: Int, source: String) -> Result(List(Path), String) {
  case parser.parse_program(source, builtins.global_frame()) {
    Error(msg) -> Error(msg)
    Ok(program) ->
      drawing.try_draw(shape_slider, program)
      // Convert Error(EvalError) to Error(String) with a useful error message.
      |> result.map_error(errors.error_message)
  }
}

// ── Update ─────────────────────────────────────────────────────────────────────

pub fn update(model: Model, msg: Msg) -> #(Model, Effect(Msg)) {
  case msg {
    ToggleCode -> #(Model(..model, code_open: !model.code_open), effect.none())

    // After each keystroke in the editor, evaluate user code and report errors.
    // A code change plays the new drawing from the start.
    SetCode(text) -> redraw(Model(..model, source: text), True)

    // Moving the shape slider re-runs draw but keeps the clock where it is, so
    // dragging it shows the drawing change at the current point in time.
    SetShape(value) ->
      case int.parse(value) {
        Ok(shape) -> redraw(Model(..model, shape: shape), False)
        Error(Nil) -> #(model, effect.none())
      }

    SetSpeed(value) ->
      case parse_number(value) {
        Ok(speed) -> #(
          Model(..model, speed: speed),
          effect.from(fn(_dispatch) { render.set_speed(speed) }),
        )
        Error(Nil) -> #(model, effect.none())
      }
  }
}

/// Run the current code at the current shape_slider value. On success, show its
/// drawing (restarting the clock if reset is True); on failure, keep the last
/// drawing and show the error.
fn redraw(model: Model, reset: Bool) -> #(Model, Effect(Msg)) {
  case run_source(model.shape, model.source) {
    Ok(paths) -> #(Model(..model, error: None), animate(paths, reset))
    Error(msg) -> #(Model(..model, error: Some(msg)), effect.none())
  }
}

/// Parse a range input's value, which may be written as "2" or "2.5".
fn parse_number(text: String) -> Result(Float, Nil) {
  case float.parse(text) {
    Ok(x) -> Ok(x)
    Error(Nil) -> int.parse(text) |> result.map(int.to_float)
  }
}

/// The colour every path is drawn in.
const path_color = "#e8d8b0"

/// Replace the canvas's drawing with these paths, and if reset is True, restart
/// the animation from the beginning.
fn animate(paths: List(Path), reset: Bool) -> Effect(Msg) {
  effect.from(fn(_dispatch) {
    paths
    |> list.map(render.render_path(_, path_color))
    |> render.set_drawing
    case reset {
      True -> render.reset_clock()
      False -> Nil
    }
  })
}

// ── View ──────────────────────────────────────────────────────────────────
//
// Two side-by-side panes: the code editor on the left and its rendered output on
// the right. The code column can be hidden to expand the right pane.

pub fn view(model: Model) -> Element(Msg) {
  let app_class = case model.code_open {
    True -> "app"
    False -> "app code-hidden"
  }
  // The code column still exists even when hidden (CSS collapses it) so the
  // mounted CodeMirror editor keeps its state across show/hide.
  html.div([attr.class(app_class)], [
    html.div([attr.class("code-col")], [
      editor.view_panel(ToggleCode),
    ]),
    view_anim(model),
  ])
}

fn view_anim(model: Model) -> Element(Msg) {
  html.div([attr.class("canvas-area")], [
    view_reveal_code(model),
    view_controls(model),
    html.canvas([attr.id("animation-canvas"), attr.class("canvas")]),
    view_error(model.error),
  ])
}

// The sliders, overlaid on the bottom-right of the animation pane.
fn view_controls(model: Model) -> Element(Msg) {
  html.div([attr.class("controls")], [
    view_slider(
      label: "shape",
      test_id: "shape-slider",
      min: "0",
      max: "100",
      step: "1",
      value: int.to_string(model.shape),
      shown: int.to_string(model.shape),
      on_input: SetShape,
    ),
    view_slider(
      label: "speed",
      test_id: "speed-slider",
      min: "-3",
      max: "3",
      step: "0.1",
      value: float.to_string(model.speed),
      shown: float.to_string(float.to_precision(model.speed, 1)) <> "×",
      on_input: SetSpeed,
    ),
  ])
}

fn view_slider(
  label label: String,
  test_id test_id: String,
  min min: String,
  max max: String,
  step step: String,
  value value: String,
  shown shown: String,
  on_input on_input: fn(String) -> Msg,
) -> Element(Msg) {
  html.label([attr.class("slider")], [
    html.span([attr.class("slider-label")], [html.text(label)]),
    html.input([
      attr.type_("range"),
      attr.min(min),
      attr.max(max),
      attr.step(step),
      attr.value(value),
      attr.attribute("data-test-id", test_id),
      event.on_input(on_input),
    ]),
    html.span([attr.class("slider-value")], [html.text(shown)]),
  ])
}

// A banner over the bottom of the animation pane while the code is broken.
fn view_error(error: Option(String)) -> Element(Msg) {
  case error {
    None -> element.none()
    Some(msg) ->
      html.pre([attr.class("error"), attr.attribute("role", "alert")], [
        html.text(msg),
      ])
  }
}

// The button that brings the code column back, overlaid on the top-left of the
// right pane. Nothing is rendered while the column is already showing (its own
// header holds the button that hides it).
fn view_reveal_code(model: Model) -> Element(Msg) {
  case model.code_open {
    True -> element.none()
    False ->
      html.button(
        [
          attr.class("icon-btn reveal-code"),
          attr.attribute("title", "Show code"),
          event.on_click(ToggleCode),
        ],
        [html.text("⟩")],
      )
  }
}

// ── Main ───────────────────────────────────────────────────────────────────────

pub fn main() -> Nil {
  let app = lustre.application(init, update, view)
  let assert Ok(_) = lustre.start(app, "#app", Nil)
  Nil
}
