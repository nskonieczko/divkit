# DivKit Roku renderer (`DKV_*`)

Renders an already **resolved** div tree (templates applied, display properties evaluated) into
SceneGraph nodes. Layout is computed by the pure engine in `source/divkit/layout` (`DKL_*`).
Nodes are reused across renders by `__path` (falls back to `<parent path>/<index>`).

## Script dependencies (in this order, all in one component scope)

```
pkg:/source/divkit/util/DKEasing.bs
pkg:/source/divkit/layout/DKLCommon.bs
pkg:/source/divkit/layout/DKLContext.bs
pkg:/source/divkit/layout/DKLFocus.bs
pkg:/source/divkit/layout/DKLLayout.bs
pkg:/components/divkit/render/DKVCore.bs
pkg:/components/divkit/render/DKVShapes.bs
pkg:/components/divkit/render/DKVText.bs
pkg:/components/divkit/render/DKVCollections.bs
pkg:/components/divkit/render/DKVMedia.bs
pkg:/components/divkit/render/DKVInputs.bs
pkg:/components/divkit/render/DKVFocus.bs
pkg:/components/divkit/render/DKVAnim.bs
pkg:/components/divkit/render/DKVOverlay.bs
```

Assets: `pkg:/components/divkit/render/assets/*.png` (rounded masks, circles, shadow), generated
by `test-runners/render/gen-assets.js`.

**Important:** the including component must keep the renderer state in `m.dkv`; SceneGraph
observer callbacks (`DKV_On*`: timers, poster loads, animations, dialogs, video) look it up there.

## Library API

| Call | Description |
| --- | --- |
| `r = DKV_Create(parent, host, options)` | Creates the state and appends its root Group to `parent`. Assign `m.dkv = r`. |
| `DKV_Render(r, tree)` | Renders / updates the resolved root div. |
| `DKV_Relayout(r)` / `DKV_RequestRelayout(r)` | Re-render the current tree now / on the next tick. |
| `DKV_SetSize(r, w, h)` | Viewport size in px (call `DKV_Relayout` afterwards). |
| `DKV_HandleKey(r, key, press) as boolean` | Remote keys: D-pad focus navigation, `OK` (tap, long press, double tap), `options` (longtap), `back` (close top tooltip), `play`. |
| `DKV_ViewAction(r, name, args) as boolean` | See below. |
| `DKV_AccessibilityTree(r)` | `[{ path, id, type, role, text, rect, focusable, focused, children }]`. |
| `DKV_Stats(r)` | `{ records, types, width, height, sgNodes, focusables }`. |
| `DKV_FocusPath(r, path)` / `DKV_ClearFocus(r)` | Focus control. `r.focusPath` holds the current path. |
| `DKV_Destroy(r)` | Stops media / timers and removes all nodes. |

### View actions (`DKV_ViewAction(r, name, args)`)

`args.id` is the div `id`; `animated` defaults to true.

- `scroll_to` `{ id, destination: { type: index|offset|start|end, value | item_index }, animated }`
- `scroll_by` `{ id, item_count, offset, overflow: clamp|ring, animated }`
- `set_current_item` `{ id, item }`, `set_next_item` / `set_previous_item` `{ id, step, overflow }`
  (gallery, pager, tabs)
- `focus_element` `{ id }`, `clear_focus`
- `video` `{ id, action: start|pause|stop }`
- `show_tooltip` `{ id, multiple }`, `hide_tooltip` `{ id }`
- `relayout`

### Options (`DKV_Create` third argument)

`width` (1920), `height` (1080), `scale` (1.5 px per dp), `fontScale` (1.0), `rtl` (false),
`fonts` (`{ "<family>": "pkg:/x.ttf" | { light, regular, medium, bold }, default: ... }`),
`autoFocus` (true), `defaultFocusBorder` (`{ color, width }`), `disableMedia`, `loadImages` (true),
`animations` (true), `audioGuide` (false; speaks focused elements via `roAudioGuide`),
`visibilityInterval` (0.25 s), `longPressDuration` (0.5 s), `doubleTapInterval` (0.3 s),
`sliderSteps` (20).

### Host interface (AA of functions, all optional; called with `m` = host)

```brightscript
host.onActions(actions as object, path as string, kind as string)
    ' kind: tap | longtap | doubletap | focus | blur | visibility | disappear | selected (pager
    '       item selected_actions) | enter (input enter_key_actions) | slider_press_start |
    '       slider_press_end | tooltip_outside | video_resume | video_pause | video_buffering |
    '       video_end | video_fatal
    ' actions are passed raw (as found in the resolved div) for execution-time evaluation.
host.setVariable(name as string, value as dynamic)   ' slider, switch, input, select, video elapsed time
host.getVariable(name as string) as dynamic          ' current values for slider / switch / input / select
host.setScopedVariable(name as string, value as dynamic, path as string)
host.getScopedVariable(name as string, path as string) as dynamic
    ' Optional scoped variants take precedence over setVariable/getVariable.
host.onViewEvent(name as string, path as string, data as dynamic) as dynamic
    ' focus, scroll, gallery_item / pager_item / tabs_item, tab_selected, tooltip_shown,
    ' tooltip_hidden, dialog_open, dialog_close, image_loaded, image_failed, video_state
    ' If the host publishes the event, return its target node to avoid notifying that
    ' same node twice. A distinct renderer eventNode still receives its notification.
host.createCustom(div as object, width, height) as object   ' roSGNode or invalid (renders `items`)
host.updateCustom(node as object, div as object, width, height)
host.resolveDiv(div as object, path as string) as object    ' resolves raw tooltip divs on show
host.onExtension(kind as string, extension as object, node as object, div as object, path as string)
    ' attach/detach lifecycle for enabled extensions; implementation belongs to the host.
host.prepareDiv(tree as object) as object
    ' Optional pre-layout transformation; r.tree retains the untransformed tree.
host.syncRecord(record as object)
host.detachRecord(record as object)
host.flushExtensions()
    ' Per-render synchronization, cleanup, and post-layout feedback.
host.onExtensionKey(key as string, press as boolean) as boolean
    ' Return true to consume a remote key before focus/navigation handling.
```

Without `setVariable` the renderer stores values in `r.variables` and re-renders itself.
The public `DivKitView` installs the runtime, bundled-extension and platform-service adapters;
the low-level renderer does not execute actions or supply those services by itself. Feedback
adapters must bound repeated layout passes and must not feed pixel dimensions into logical
variables without converting by `options.scale`.

## `DKRenderer` component

`DKRenderer.xml` (extends Group) wraps the library:

- fields: `options` (assocarray, set before the first tree), `tree` (assocarray, renders on set),
  `viewAction` (`{ name, args }`), `customFactory` (node with `createCustom({div,width,height})` /
  `updateCustom({node,div,width,height})` functions), output `event`
  (`{ type: "actions", actions, path, kind }` | `{ type: "variable", name, value }` |
  `{ type: "view", name, path, data }`) and `focusedPath`.
- `callFunc`: `render(tree)` → stats, `handleKey({ key, press })`, `viewActionCall({ name, args })`,
  `accessibilityTree()`, `getStats()`; `onKeyEvent` forwards keys when it has focus.

## Rendering approach notes

- Roku Rectangles have no corner radius: solid fills/strokes retain generated masks tinted
  with `blendColor`. Gradient backgrounds use `DKVVisualTask`: positioned premultiplied
  sRGB stops, arbitrary angles/radial extents and analytic rounded pixel coverage. Box shadows
  use a normalized separable Gaussian, not a scaled stock shadow. Corner overlap reduction
  uses a common CSS factor, preserving valid asymmetric radii larger than half the short side.
- Nine-patch backgrounds use `DKVNinePatchTask` to crop independent PNG textures before
  filtering/scaling, preventing neighbouring source patches bleeding into the edges.
  Insets are source pixels; destination caps scale with the renderer. Rounded output
  composites the slices offscreen and bakes analytic alpha into a PNG, including on
  non-OpenGL Roku models where `MaskGroup` is ignored.
- `DKV_StartVisual` owns each Task and output until replacement/disposal. Cancel cooperatively
  and observe through completion; stale results must release their validated ownership token.
  Failures emit `visual_error`, without low-resolution or stock-effect fallbacks.
  Default raster limits are 8,192 pixels per dimension, 4,194,304 output pixels and a
  512-pixel Gaussian kernel radius; oversized work reports an error instead of downsampling.
- `clip_to_bounds` uses `Group.clippingRect` (rectangular).
- Inputs use `StandardKeyboardDialog` (fallback `KeyboardDialog`), selects use a dialog list.
- Base64 / data-url previews are decoded to `tmp:/` and shown until the image / video is ready.
