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
| `cardId` | Persistent card-store namespace; defaults to `card.log_id`. Set before loading a card. |
| `globalVariables` | Typed global values, e.g. `{ count: { type: "integer", value: 1 } }`. Shared across views on the same SceneGraph screen; local declarations shadow them. |
| `actionHandler` | Optional node implementing `handleAction(args)`; return true to override a default host service. |
| `clipboard` output | Last text/URL copied to the channel clipboard; also available as `m.global.divkitClipboard`. Not an OS-wide clipboard. |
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
| `completeHostAction({id,status,body?,error?})` | Finish an overridden asynchronous download/submit or extension-JSON request. |

Methods above are invoked through SceneGraph `callFunc`. `execAction` / `setVariableValue`
return false if no card is loaded; value-validation errors are reported separately through
`error` / `getErrors`, not by their return value.

`download` and `submit` have default HTTP(S) implementations running in a SceneGraph Task,
not on the render thread. Downloads apply patches before success callbacks. Submissions
serialize the target's visible typed variables as JSON, respect methods and headers, and
reject GET/HEAD bodies. HTTP, timeout, parse and patch failures report errors and execute
failure callbacks. Requests are cancelled on disposal or card replacement.

Remote Lottie JSON uses the same Task transport and cancellation lifecycle. An
`actionHandler` can override these services. It receives `{ action, path, request, id,
callback }` for network operations (`download`, `submit`, or `load_extension_json`);
return true and later invoke
`callback.callFunc("completeHostAction", { id, status: 200, body: responseText })`, or supply
an `error`. Other actions receive `{ action, path }`. Unknown/custom actions remain
observable with `handled: false`; remote URLs are never executed as channel code.

Clipboard actions publish text/URLs to the channel clipboard. Roku exposes no OS-wide
clipboard or haptic API; haptics report an explicit unsupported error unless the host
implements external hardware. Cursor actions set the native keyboard's insertion position
(including positions requested before opening it); native range selection is unavailable.

### Custom divs and extensions

Set `customFactory` to a SceneGraph node exposing
`createCustom({div,width,height})` and `updateCustom({node,div,width,height})`. The first
returns a SceneGraph node. Without one, custom divs render their fallback `items`.

Set `extensionFactory` to a node exposing `attach({extension,node,div,path})`,
`detach({extension,node,div,path})`, and `onAction({action,node,path})`. Bindings are
reattached when their definition changes and detached when their element is removed.
`extension_action` carries `extension_id` and `div_id`. Custom extension parameters remain
uninterpreted JSON. Without an external factory, bundled handlers supply size feedback,
remote gestures, theme/image overrides, Markdown, shimmer and a bounded Lottie renderer.
Bundled parameters are evaluated in the element's variable scope.

## Parity matrix

| Feature | Roku status / difference |
| --- | --- |
| JSON, templates and inheritance | Implemented, including nested divs, states, tabs, tooltips and item-builder prototypes. Not a complete schema validator. |
| Expressions and standard functions | All 2,994 Web-platform shared expression cases pass; 64-bit integers, doubles, colors, collections, date/time, custom functions. URL validation approximates browser behavior. |
| Variables and properties | Typed values, shared global controllers, local shadowing, property getters/setters, declaration expressions, dynamic getter dependencies, stored-value expressions. Global snapshots update atomically before triggers run. |
| Variable triggers | `on_condition` / `on_variable`, action execution-time evaluation, active state/tab scopes, cycle guards. |
| Containers and grids | Vertical/horizontal/overlap, wrap/match/fixed sizing, constraints, margins/padding, weights, alignment, grid spans. `layout_provider` publishes rounded logical dimensions into the nearest integer-variable scope, with bounded recursive-layout diagnostics. |
| Text | Measured multiline ranges, per-line underline/strike/backgrounds, spacing, inline images, styled ellipsis and linked-run focus. Full Unicode segmentation/bidi and advanced typography are incomplete; gradient/shadow effects are approximate. Fonts/shaping need device verification. |
| Image / GIF image | Poster loading, placeholders/previews, scaling and tinting. GIF87a/89a decoding runs in a bounded Task: 12-bit LZW, interlace, transparency, disposal, loops and composited PNG playback. Packaged/HTTP input, cancellation and frame cleanup are covered; configurable `gifLimits` bound resource use. Hardware timing/memory still need device verification. |
| Separator | Solid/gradient decoration and sizing. |
| Gallery / pager | D-pad scrolling/focus/selection, programmatic navigation, mirrored RTL scrolling, visual infinite-page wrapping and page transformations. |
| Tabs / state | Selection, nested state paths, scoped triggers/actions, retained renderer nodes. |
| Indicator | Pager position, supported styles and interpolated indicator transitions. |
| Slider / switch | Remote interaction and scoped variable binding. No touch input. |
| Input / select | Keyboard/list dialogs instead of inline editing. Absolute caret actions update the native TextEditBox; Roku does not expose range selection. |
| Video | SceneGraph Video, sources/previews, start/pause, elapsed binding, event actions and resolution-aware fit/fill/crop geometry. DRM, codec behavior and live playback require device testing. |
| Custom | Host factory with fallback children. |
| Backgrounds / borders / transforms | Per-pixel arbitrary-angle/radial gradients with stable positioned stops and premultiplied sRGB interpolation; analytic rounded coverage and separable Gaussian box shadows with resolved offsets/tint/alpha. True independently cropped nine-slice textures preserve source caps and apply common-factor destination overlap reduction; rounded nine-patches bake alpha into the output instead of requiring OpenGL masks. Solid fills/strokes retain stock masks; general subtree clipping is rectangular. Native cross-platform color/compositor equivalence remains open. |
| Shimmer | Task-generated image/GIF placeholders with Android and iOS geometry profiles, duration, direction, colors and corner radii; frozen phase when animations are disabled. The SDK coalesces requests and retains old texture leases until replacement decoding completes. The iOS profile uses ICC-derived Generic RGB interpolation, checked against 38 macOS Core Animation captures within two premultiplied bytes. A preserved 17x9 native sampling counterexample still differs by up to 11 bytes: exact native iOS parity remains an open implementation gap. |
| Actions | Typed precedence, enabled checks, URL actions, scoped variable/collection mutations, state, storage, timer and animator actions. Default Task-based download/submit, channel clipboard and keyboard caret services; optional host overrides as described above. |
| Patches | Target replacement/removal, multiple replacement siblings, partial or transactional application, template envelope and completion/failure actions. |
| Timers / animators | Deterministic elapsed-time advancement, timer controls/actions, number/color variable animation, delays, repeats and directions. Ease/spring use all 200 samples from each Web lookup table; the undefined final reference interval is clamped instead of producing NaN. |
| Transitions | Sampled in/out/change transitions, bounds interpolation with text reflow/clipping, interruption and zero-size handling. Not proven pixel-equivalent; frame pacing and complex-subtree performance need device verification. |
| Stored values | SDK defaults to flushed Roku registry storage, with shared global keys, isolated card IDs, case-sensitive names, typed JSON and wall-clock expiry across reloads. Global means any card in the channel, not unrestricted cross-channel access. The pure runtime defaults to a deterministic in-memory store or accepts host `get`/`set` adapters. |
| Extensions | Bundled scoped size-provider, remote gestures, theme/image overrides, Markdown, shimmer and Lottie; external lifecycle/action overrides. Markdown is a bounded dialect without HTML or italic fonts. Lottie supports shape/solid/image layers, affine transforms/parenting, paths/morphing/keyframes/easing, fills/strokes, nested precompositions (up to eight levels), repeats and playback actions; inline, packaged or remote JSON. Full Lottie remains an open implementation gap: masks/mattes, 3D, modifiers, text, cross-group styling and antialiasing are not implemented. A Rive binary runtime and alpha-masked shine are also open implementation gaps, not accepted exclusions. Unsupported features report diagnostics rather than fake playback. |
| Focus / accessibility | Spatial D-pad navigation, focus actions/styles, semantics tree and optional Audio Guide. Not an accessibility certification. |

All div types have a renderer; this does **not** mean every property, gesture, effect,
or platform integration has parity. In particular, headless structural smoke tests
cannot assert visual equivalence to the reference screenshots.

## Validation

`npm test` runs lint, all Rooibos unit tests, shared expression/integration/render suites,
asynchronous network/media checks and pixel-reference checks. `npm run build` additionally
packages the sample.

| Suite | Coverage |
| --- | --- |
| `npm run test:unit` | 381 Rooibos tests: utilities, parser/functions, templates/runtime, layout, renderer, platform services, bundled extensions, GIF decoding and independent gradient/Gaussian/rounded-coverage references. |
| `npm run test:expressions` | 2,994 cases tagged `web` in `test_data/expression_test_data`. |
| `npm run test:integration` | 325 cases tagged `web` in `test_data/integration_test_data`; typed values and exact error lists. Also rejects missing or duplicate case output. iOS/Android-only expectations are not claimed. |
| `npm run test:render` | 1,052 shared sample/snapshot cards after template/expression resolution, plus three component/sample checks. Bounds, no crashes, rerender/node reuse and D-pad navigation; no pixel assertions. Runs bounded simulations to limit emulator heap use. |
| `npm run test:network` | Eight real asynchronous SDK checks: HTTP patch download, typed/scoped JSON submission with headers, painted remote Lottie, packaged/HTTP GIF decoding into PNGs, frame cleanup and action/asset/media failure diagnostics. Terminal media events are checked for duplicates. |
| `npm run test:visuals` | 81 real BrightScript shimmer PNGs / 40,287 exact mathematical RGBA references, 38 native Core Animation captures (18 full-resolution, 20 dense point references; two-byte premultiplied tolerance), and the explicitly reported native sampling counterexample. Native nine-patch crop readback, eight complete SceneGraph reference regions for normal/tiny/DPR/rounded/transparent slices and SDK gradients/shadow placement, texture ownership and canceled/reloaded SDK Tasks are also checked. This is not a physical-device or exact native Apple compositor equivalence claim. |

All shared-corpus known-failure lists are empty. The visual runner separately preserves
and reports the unresolved native shimmer sampling counterexample; passing its regression
ceiling does not establish parity. Native captures are checked in for Linux CI; regenerate
them on macOS with `node scripts/tests/DKXShimmerPixels.js --refresh-native`.
Targeted runners support `--file` (expression/integration) or `--filter` (render);
use `--verbose` for per-card expression/render output.

The headless toolchain is BrighterScript, Rooibos, `brs-node`, and bslint. See
[architecture](docs/ARCHITECTURE.md) and [renderer API](src/components/divkit/render/README.md)
for the pure/runtime/SceneGraph boundaries.

The visual runner starts independent writing Tasks sequentially because `brs-node 2.7.3`
allocates colliding shared-filesystem inode IDs across pre-mounted workers. An isolated
non-SceneGraph reproduction confirms file corruption even for distinct filenames and
directories. Production Task scheduling is unchanged; concurrent writing and device memory
remain hardware-validation items, not claims made by these simulator pixel checks.
