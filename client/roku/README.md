# DivKit for Roku (experimental)

A BrighterScript / SceneGraph client with a sample channel, a reactive card runtime, and
renderers for all 17 DivKit element types. This is a **developer preview, not full
iOS/Android/Web parity or a production-certified Roku SDK**. The parity matrix below
distinguishes implemented behavior, platform adaptations, and remaining gaps.

## Build and run

Requires Node.js 18+, npm, and `zip`.

```sh
cd client/roku
npm ci
npm run build
npm test
```

Sideload `out/divkit-roku.zip` onto a Roku with developer mode enabled. The sample channel
starts with the shared vertical-container example. Press **Options (\*)** to cycle through
container, gallery, state, tabs, input, slider, and pager examples. Use D-pad and OK to
navigate and activate controls; Back closes dialogs/tooltips.

Device sideloading, pixel output, media playback, keyboard behavior, animation target
lookup, and Audio Guide require real-device verification; the headless simulator does
not establish those guarantees. There is no device certification result included here.

## Embed

Copy `src/source/divkit/` and `src/components/divkit/` (including renderer assets) into your
channel, retaining package paths. No npm dependencies are needed in the deployed channel.

```xml
<DivKitView id="card" width="1920" height="1080" />
```

```brightscript
view = m.top.findNode("card")
view.observeField("action", "onDivAction")
view.observeField("error", "onDivError")
view.options = { scale: 1.5, audioGuide: true }
view.json = ReadAsciiFile("pkg:/cards/example.json")
view.setFocus(true)
```

`json` accepts the standard `{ "templates": ..., "card": ... }` document as a string.
Alternatively assign an associative array to `data`. JSON parse errors clear the previous
card and appear on the observable `error` field. Runtime errors are also available through
`callFunc("getErrors")`. Observe errors rather than assuming a card loaded successfully.

| Interface | Meaning |
| --- | --- |
| `width`, `height` | Viewport pixels. Defaults: 1920 x 1080; independent of dp scale. |
| `options` | Renderer configuration: scale, fonts, RTL, Audio Guide, animation/media switches; see [renderer API](src/components/divkit/render/README.md). |
| `action` output | `{ actions, path, kind }` for UI actions; `{ action, path, handled }` for dispatched view/host actions. |
| `event` output | `{ name, path, data }` for focus, scroll, tabs, media, dialogs, etc. |
| `error` output | `{ message }`, always notified. |
| `patch` input | A `div-patch` or `{ templates, patch }` envelope. |
| `execAction(action)` | Execute an action; optional envelope `{ action, path }` selects its source scope. |
| `setVariableValue({name,value,path?})` | Change a declared variable. |
| `getVariableValue({name,path?})` | Returns `{ t, v }`, or `invalid` if absent. |
| `applyPatch(patch)` | Apply replacements and return whether all changes succeeded. |
| `handleKey({key,press})` | Forward remote keys if the host handles input itself. |
| `getStats()`, `accessibilityTree()` | Renderer diagnostics and semantic tree. |
| `dispose()` | Stop timers/media, detach extensions, remove nodes, and release card scopes. Call before permanently removing a view. |

Methods above are invoked through SceneGraph `callFunc`. `execAction` / `setVariableValue`
return false if no card is loaded; value-validation errors are reported separately through
`error` / `getErrors`, not by their return value.

Host-owned actions (`download`, `submit`, clipboard, haptic, custom URLs/actions, cursor
position) are emitted with `handled: false`. **The embedding channel must implement them**,
including networking in a Task, download callbacks/patch application, submission scope,
and any platform-specific behavior. Do not execute arbitrary remote URLs as channel code.
Network response JSON can be passed back to `applyPatch`.

### Custom divs and extensions

Set `customFactory` to a SceneGraph node exposing
`createCustom({div,width,height})` and `updateCustom({node,div,width,height})`. The first
returns a SceneGraph node. Without one, custom divs render their fallback `items`.

Set `extensionFactory` to a node exposing `attach({extension,node,div,path})`,
`detach({extension,node,div,path})`, and `onAction({action,node,path})`. Bindings are
reattached when their definition changes and detached when their element is removed.
`extension_action` carries `extension_id` and `div_id`; extension parameters remain
uninterpreted JSON. Built-in Android/iOS effects are not supplied automatically.

## Parity matrix

| Feature | Roku status / difference |
| --- | --- |
| JSON, templates and inheritance | Implemented, including nested divs, states, tabs, tooltips and item-builder prototypes. Not a complete schema validator. |
| Expressions and standard functions | All 2,994 Web-platform shared expression cases pass; 64-bit integers, doubles, colors, collections, date/time, custom functions. URL validation approximates browser behavior. |
| Variables and properties | Typed values, local scopes, property getters/setters, declaration expressions, dynamic getter dependencies, stored-value expressions. |
| Variable triggers | `on_condition` / `on_variable`, action execution-time evaluation, active state/tab scopes, cycle guards. |
| Containers and grids | Vertical/horizontal/overlap, wrap/match/fixed sizing, constraints, margins/padding, weights, alignment, grid spans. `layout_provider` feedback is not implemented. |
| Text | Fonts, wrapping, ellipsis, ranges and inline decorations. Letter spacing is missing. Underline, strike-through, range backgrounds and inline images only work on a single line. Gradient/shadow approximations. |
| Image / GIF image | Poster loading, placeholders/previews, scaling and tinting. GIF shows the first frame; format/codec support depends on Roku OS/hardware. |
| Separator | Solid/gradient decoration and sizing. |
| Gallery / pager | D-pad scrolling, focus, selection, programmatic navigation. RTL scrolling is not mirrored; infinite paging does not wrap visually; page transformations are missing. |
| Tabs / state | Selection, nested state paths, scoped triggers/actions, retained renderer nodes. |
| Indicator | Pager position and supported styles; animated indicator transitions are missing. |
| Slider / switch | Remote interaction and scoped variable binding. No touch input. |
| Input / select | Keyboard/list dialogs instead of inline editing. Cursor-position action is host-owned. |
| Video | SceneGraph Video, sources/previews, start/pause, elapsed binding and event actions. Video scale is not mapped. DRM, codec behavior and live playback require device testing. |
| Custom | Host factory with fallback children. |
| Backgrounds / borders / transforms | Solid/linear gradients, rounded masks, strokes, alpha and transforms. Angled/radial gradients and nine-patch backgrounds are approximate. Clipping is rectangular; shadow blur is fixed. |
| Actions | Typed precedence, enabled checks, URL actions, scoped variable/collection mutations, state, storage, timer and animator actions. View-level actions are routed to renderer; host actions require implementation as described above. |
| Patches | Target replacement/removal, multiple replacement siblings, partial or transactional application, template envelope and completion/failure actions. |
| Timers / animators | Deterministic elapsed-time advancement, timer controls/actions, number/color variable animation, delays, repeats and directions. Cubic easing implemented; ease/spring curves approximate Web lookup tables. |
| Transitions | SceneGraph-based in/out/change transitions; not pixel-equivalent to other clients. Animation target resolution needs device verification. |
| Stored values | Typed, scoped, lifetime-aware in-memory card store. Durable/global cross-channel persistence is **not** provided; applications can supply a store through the core runtime host API. |
| Extensions | Host lifecycle and action hooks. No bundled platform-specific extension implementations. |
| Focus / accessibility | Spatial D-pad navigation, focus actions/styles, semantics tree and optional Audio Guide. Not an accessibility certification. |

All div types have a renderer; this does **not** mean every property, gesture, effect,
or platform integration has parity. In particular, headless structural smoke tests
cannot assert visual equivalence to the reference screenshots.

## Validation

`npm test` runs lint, all Rooibos unit tests, shared expression and integration tests,
and the resolved-card render smoke suite. `npm run build` additionally packages the sample.

| Suite | Coverage |
| --- | --- |
| `npm run test:unit` | 205 Rooibos tests: utilities, parser/functions, templates/runtime, layout, renderer. |
| `npm run test:expressions` | 2,994 cases tagged `web` in `test_data/expression_test_data`. |
| `npm run test:integration` | 325 cases tagged `web` in `test_data/integration_test_data`; typed values and exact error lists. Also rejects missing or duplicate case output. iOS/Android-only expectations are not claimed. |
| `npm run test:render` | 1,052 shared sample/snapshot cards after template/expression resolution, plus three component/sample checks. Bounds, no crashes, rerender/node reuse and D-pad navigation; no pixel assertions. Runs bounded simulations to limit emulator heap use. |

All checked-in known-failure lists are empty. They exist to document future upstream
incompatibilities, not to turn skipped behavior into a parity claim.
Targeted runners support `--file` (expression/integration) or `--filter` (render);
use `--verbose` for per-card expression/render output.

The headless toolchain is BrighterScript, Rooibos, `brs-node`, and bslint. See
[architecture](docs/ARCHITECTURE.md) and [renderer API](src/components/divkit/render/README.md)
for the pure/runtime/SceneGraph boundaries.
