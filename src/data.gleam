//// The library of saved drawings. A drawing is a name and the source of its draw
//// function.

import examples
import gleam/dynamic/decode
import gleam/json
import gleam/list
import gleam/result

// ── The library ───────────────────────────────────────────────────────────────

/// Every drawing (in menu order, as name and source) and the name of the one open
/// in the editor.
pub type Library {
  Library(drawings: List(#(String, String)), current: String)
}

/// The code a new drawing starts with.
pub const new_drawing_source =
  "fn draw(shape_slider: Int) -> List(Path) {
  []
}
"

/// The library that a browser with nothing saved starts with: the examples, with
/// the first one open.
pub fn default_library() -> Library {
  let current = case examples.all {
    [#(name, _), ..] -> name
    [] -> ""
  }
  Library(drawings: examples.all, current: current)
}

/// The source of the open drawing.
pub fn current_source(library: Library) -> String {
  list.key_find(library.drawings, library.current) |> result.unwrap("")
}

/// Replace the open drawing's source.
pub fn set_source(library: Library, source: String) -> Library {
  Library(
    ..library,
    drawings: list.key_set(library.drawings, library.current, source),
  )
}

/// Open the drawing with this name (if there is one).
pub fn select(library: Library, name: String) -> Library {
  case list.key_find(library.drawings, name) {
    Ok(_) -> Library(..library, current: name)
    Error(Nil) -> library
  }
}

/// Add an empty drawing with this name to the end of the menu and open it. If a
/// drawing already has that name, open that one instead.
pub fn add(library: Library, name: String) -> Library {
  case list.key_find(library.drawings, name) {
    Ok(_) -> Library(..library, current: name)
    Error(Nil) ->
      Library(
        drawings: list.append(library.drawings, [#(name, new_drawing_source)]),
        current: name,
      )
  }
}

// ── Saving and loading ────────────────────────────────────────────────────────
//
// The index (the drawing names in order, and which is open) is stored as JSON
// under index_key. Each drawing's source is stored as-is, under drawing_key(name),
// so the text the user typed appears in localStorage exactly as written.

const index_key = "animator:library"

fn drawing_key(name: String) -> String {
  "animator:drawing:" <> name
}

/// Write the whole library to localStorage.
pub fn save(library: Library) -> Nil {
  list.each(library.drawings, fn(drawing) {
    storage_set(drawing_key(drawing.0), drawing.1)
  })
  save_index(library)
}

/// Write just the open drawing's source and the index, which is all that changes
/// as the user types or switches drawings.
pub fn save_current(library: Library) -> Nil {
  storage_set(drawing_key(library.current), current_source(library))
  save_index(library)
}

fn save_index(library: Library) -> Nil {
  json.object([
    #("names", json.array(library.drawings, fn(d) { json.string(d.0) })),
    #("current", json.string(library.current)),
  ])
  |> json.to_string
  |> storage_set(index_key, _)
}

/// The library saved in localStorage, or the default library if nothing (readable)
/// is saved there.
pub fn load() -> Library {
  let index_decoder = {
    use names <- decode.field("names", decode.list(decode.string))
    use current <- decode.field("current", decode.string)
    decode.success(#(names, current))
  }
  case
    storage_get(index_key)
    |> result.try(fn(text) {
      json.parse(text, index_decoder) |> result.replace_error(Nil)
    })
  {
    Ok(#(names, current)) -> {
      let drawings =
        list.map(names, fn(name) {
          #(name, storage_get(drawing_key(name)) |> result.unwrap(""))
        })
      // Keep the saved choice only if it names a drawing that still exists.
      let library = Library(drawings: drawings, current: "")
      case list.key_find(drawings, current), drawings {
        Ok(_), _ -> Library(..library, current: current)
        Error(Nil), [#(first, _), ..] -> Library(..library, current: first)
        Error(Nil), [] -> default_library()
      }
    }
    Error(Nil) -> default_library()
  }
}

// ── localStorage (data_ffi.mjs) ───────────────────────────────────────────────

/// The string stored in localStorage under key, or an Error if there isn't one.
@external(javascript, "./data_ffi.mjs", "storageGet")
pub fn storage_get(key: String) -> Result(String, Nil)

/// Store value in localStorage under key, replacing anything already there. If that
/// isn't possible, this logs the reason to the browser console.
@external(javascript, "./data_ffi.mjs", "storageSet")
pub fn storage_set(key: String, value: String) -> Nil

// ── The new-drawing prompt (data_ffi.mjs) ─────────────────────────────────────

/// Prompt the user to name a new drawing; "" (empty string) means they
/// cancelled or left it blank.
@external(javascript, "./data_ffi.mjs", "promptDrawingName")
pub fn prompt_drawing_name() -> String
