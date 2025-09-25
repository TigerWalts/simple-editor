import gleam/bit_array
import gleam/javascript/array
import gleam/javascript/promise
import lustre
import lustre/effect.{type Effect}
import lustre/element/html
import lustre/event
import lustre/vdom/vnode
import plinth/browser/file
import plinth/browser/file_system

type Model {
  Model(content: String, error: String)
}

type Msg {
  TextChange(content: String)
  LoadClick
  Load(file_handle: file_system.Handle(file_system.F))
  LoadCancel(reason: String)
  LoadFile(content: String)
  SaveClick
  Save(file_handle: file_system.Handle(file_system.F))
  SaveCancel(reason: String)
  SaveSuccess(reason: String)
}

pub fn main() -> Nil {
  let state = get_initial_state()

  let app = lustre.application(init, update, view)
  let assert Ok(_) = lustre.start(app, "#app", state)

  Nil
}

fn get_initial_state() {
  ""
}

fn init(state) -> #(Model, Effect(Msg)) {
  #(Model(content: state, error: ""), effect.none())
}

fn update(model: Model, msg: Msg) -> #(Model, Effect(Msg)) {
  case msg {
    Load(file_handle:) -> handle_load(model, file_handle)
    LoadCancel(reason:) -> handle_load_save_cancel(model, reason)
    LoadClick -> handle_load_click(model)
    LoadFile(content:) -> handle_load_file(model, content)
    Save(file_handle:) -> handle_save(model, file_handle)
    SaveCancel(reason:) -> handle_load_save_cancel(model, reason)
    SaveSuccess(reason:) -> handle_save_success(model, reason)
    SaveClick -> handle_save_click(model)
    TextChange(content:) -> #(Model(..model, content:), effect.none())
  }
}

fn handle_load_click(model: Model) -> #(Model, Effect(Msg)) {
  let fx = fn(dispatch) {
    promise.await(file_system.show_open_file_picker(), fn(r) {
      case r {
        Error(err) -> promise.resolve(dispatch(LoadCancel(err)))
        Ok(files) ->
          case files |> array.to_list {
            [] -> promise.resolve(dispatch(LoadCancel("")))
            [file_handle, ..] -> promise.resolve(dispatch(Load(file_handle)))
          }
      }
    })
    Nil
  }

  #(model, effect.from(fx))
}

fn handle_load(
  model: Model,
  file_handle: file_system.Handle(file_system.F),
) -> #(Model, Effect(Msg)) {
  let fx = fn(dispatch) {
    promise.await(file_system.get_file(file_handle), fn(r) {
      case r {
        Error(err) -> promise.resolve(dispatch(LoadCancel(err)))
        Ok(f) -> {
          promise.await(f |> file.text, fn(content) {
            promise.resolve(dispatch(LoadFile(content:)))
          })
        }
      }
    })
    Nil
  }

  #(model, effect.from(fx))
}

fn handle_load_file(model: Model, content: String) -> #(Model, Effect(Msg)) {
  #(Model(..model, content:, error: "Loaded!"), effect.none())
}

fn handle_save_click(model: Model) -> #(Model, Effect(Msg)) {
  let fx = fn(dispatch) {
    promise.await(file_system.show_save_file_picker(), fn(r) {
      case r {
        Error(reason) -> promise.resolve(dispatch(SaveCancel(reason:)))
        Ok(file_handle) -> promise.resolve(dispatch(Save(file_handle)))
      }
    })
    Nil
  }

  #(model, effect.from(fx))
}

fn handle_save(
  model: Model,
  file_handle: file_system.Handle(file_system.F),
) -> #(Model, Effect(Msg)) {
  let fx = fn(dispatch) {
    promise.await(file_system.create_writable(file_handle), fn(r) {
      case r {
        Error(reason) -> promise.resolve(dispatch(SaveCancel(reason:)))
        Ok(wr) -> {
          let p = file_system.write(wr, bit_array.from_string(model.content))
          use r <- promise.await(p)
          case r {
            Error(reason) -> {
              let p = file_system.close(wr)
              use r <- promise.await(p)
              case r {
                Error(reason2) ->
                  promise.resolve(
                    dispatch(SaveCancel(reason: reason <> ". " <> reason2)),
                  )
                Ok(_) -> promise.resolve(dispatch(SaveCancel(reason:)))
              }
            }
            Ok(Nil) -> {
              let p = file_system.close(wr)
              use r <- promise.await(p)
              case r {
                Error(reason2) ->
                  promise.resolve(
                    dispatch(SaveSuccess(reason: "Saved? " <> reason2)),
                  )
                Ok(_) ->
                  promise.resolve(dispatch(SaveSuccess(reason: "Saved!")))
              }
              promise.resolve(dispatch(SaveSuccess(reason: "Saved!")))
            }
          }
        }
      }
    })

    Nil
  }

  #(model, effect.from(fx))
}

fn handle_load_save_cancel(
  model: Model,
  reason: String,
) -> #(Model, Effect(Msg)) {
  case reason {
    "" -> #(model, effect.none())
    error -> #(Model(..model, error:), effect.none())
  }
}

fn handle_save_success(model: Model, reason: String) -> #(Model, Effect(Msg)) {
  case reason {
    "" -> #(model, effect.none())
    error -> #(Model(..model, error:), effect.none())
  }
}

fn view(model: Model) -> vnode.Element(Msg) {
  html.html([], [
    html.head([], [html.title([], "Simple Editor")]),
    view_body(model),
  ])
}

fn view_body(model: Model) -> vnode.Element(Msg) {
  html.body([], [
    html.div([], [html.h1([], [html.text("Simple Editor")])]),
    html.div([], [
      html.textarea(
        [event.on_change(fn(content) { TextChange(content:) })],
        model.content,
      ),
    ]),
    html.div([], [
      html.button([event.on_click(LoadClick)], [html.text("Load")]),
      html.button([event.on_click(SaveClick)], [html.text("Save")]),
      html.text(model.error),
    ]),
  ])
}
