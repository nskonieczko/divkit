# DivKit Roku — architecture

The Roku client is written in BrighterScript (`.bs`, transpiled to BrightScript by `bsc`) and
renders DivKit JSON with SceneGraph nodes. Logic that does not need SceneGraph lives in
`src/source/divkit/**` as plain functions so it can be unit-tested headlessly and included in
components with `<script uri="pkg:/source/divkit/...">`.

```
src/
  manifest
  source/
    main.bs                     sample channel entry
    divkit/
      util/                     JSON parse/serialize, number formatting, math helpers   (DK_*)
      expr/                     expression tokenizer, parser, evaluator, functions        (DKE_*)
      runtime/                  templates, variables, actions, triggers, timers, patches  (DKR_*)
      layout/                   pure measure/arrange engine                                (DKL_*)
    tests/                      Rooibos specs (*.spec.bs)
  components/
    divkit/
      DivKitView.xml/.bs        public component
      host/                     asynchronous network/media Tasks
      render/                   SceneGraph renderers per div type                         (DKV_*)
    sample/                     sample channel scene
scripts/                        build + headless test runners (brs-node)
tests/                          known-failure lists for shared test_data suites
```

## Conventions

* Global functions use module prefixes: `DK_` (util), `DKE_` (expressions),
  `DKR_` (runtime), `DKL_` (layout), `DKV*` (view/render), `DKX*` (bundled extensions).
* Pure modules never use `m` globals; state is passed explicitly in AA objects.
* User-data dictionaries must be case-sensitive: create with `DK_Dict()` which calls
  `SetModeCaseSensitive()`.
* Errors inside modules are raised with `throw` and an AA `{ message: "..." }`.

## Values

JSON is parsed with `DK_JsonParse(text)`: numbers that were integers in JSON become
`LongInteger`; numbers with a fraction/exponent become `Double` (recovered from the 32-bit
`ParseJson` float via shortest round-trip). `DK_JsonStringify(value)` serializes in JS style.

Typed expression values are AAs `{ t: <type>, v: <value> }` where `t` is one of
`string number integer boolean color url datetime dict array function error`.

* integer → `LongInteger`; number → `Double`; boolean → `Boolean`
* color → normalized string `#AARRGGBB` (upper case)
* url / string → `String`
* datetime → `{ ms: LongInteger }` (Unix epoch milliseconds, UTC)
* dict → case-sensitive `roAssociativeArray` of plain JSON values; array → `roArray`
* error → `v` is the error message string

## Expressions API (`source/divkit/expr`)

```
DKE_Parse(text as string) as object            ' AST for a JSON string value (may contain @{})
DKE_Evaluate(ast as object, ctx as object) as object
    ' returns { result: <typed value>, warnings: [string] }; result.t = "error" on failure
DKE_EvalString(text as string, ctx as object) as object   ' parse (cached) + evaluate
DKE_HasExpression(text as string) as boolean
DKE_NewContext() as object
```

`ctx` fields:
* `getVariable(name)` → typed value or `invalid` (called as a method; `m` is ctx)
* `customFunctions` → AA name → array of `{ args: [{type}], returnType, body, argNames }`
* `store` → object with `get(name, type, scope)` returning a plain value or `invalid`
* `weekStartDay` (0..6), `now()` override for tests (optional)

## Runtime (`source/divkit/runtime`)

`DKR_CreateCard(divData, host)` resolves templates, registers variables / functions /
triggers / timers / animators, and returns a card object that can
* `resolve()` → a resolved div tree: plain JSON where every `@{}` property is evaluated,
  templates applied, and each div has `__path` (unique, stable) and `__type`.
* `handleActions(actions, sourcePath)` / `handleAction(action, sourcePath)` for every
  `div-action-typed-*` kind and the `div-action://` URL schemes.
* `setVariable(name, value)`, `getVariable(name)`, `getErrors()`.
* `advance(milliseconds)` advances timers, animators and stored-value expiration; the
  component supplies measured elapsed time from a SceneGraph Timer.
* `applyPatch(patch)` replaces each identified div with the supplied sibling list;
  transactional mode rolls back the entire patch on an invalid target/replacement.
* `destroy()` releases scopes and stops runtime activity when a card is replaced.
* Notify the host via `host.invalidate()` when the resolved tree changes, and forward
  view-level actions (focus, scroll, video, tooltip, animator, state transitions) through
  `host.viewAction(action, path)`.

The SDK supplies `host.store` using `DKR_CreatePersistentStore(cardId)`, backed by a flushed
`roRegistrySection`. Expiry uses wall-clock time, not the card's elapsed timer. Global keys
are shared across cards in the channel; card keys include the host-selected card ID. Pure
cards keep an in-memory default and may receive a custom `get`/`set` adapter.

`DKR_CreateGlobalVariables(definitions)` creates a controller that can be shared by pure
cards. Snapshots are validated and imported atomically before subscribers run. Local
declarations shadow shared variables; destroying a card unregisters it. `DivKitView`
bridges these controllers through typed `m.global.divkitVariables` snapshots.

Network preparation/serialization and callback execution are pure runtime functions.
Only `DKNetworkTask` owns `roUrlTransfer`; render-thread code never performs blocking HTTP.
The component tracks requests by monotonic IDs, detaches/stops Tasks on disposal, and
rejects late completions. A host may override transport through `actionHandler`, then
complete the retained ID through `completeHostAction`. Downloads validate/apply patches
before resolving callbacks in the current scope, including scopes recreated by the patch.

## Renderer (`components/divkit/render` + `source/divkit/layout`)

Takes the resolved tree and produces SceneGraph nodes. Layout is computed by the pure
`DKL_` engine (measure/arrange with wrap_content / match_parent / fixed / weights,
margins, paddings, alignment, aspect, constraints), then nodes are created/reused by
`__path` so focus, scroll offsets, and running animations survive re-renders.

The renderer supplies measured rich-text flow to layout through its measurement callback.
Pure layout retains an approximate fallback for hosts without fonts. The SDK performs
bounded convergence passes for `layout_provider` and bundled size feedback, converting
pixel dimensions back to logical units. External updates reset extension feedback guards;
feedback mutations themselves do not reset those guards.

Bundled extensions have preparation, record-sync, post-layout flush, key, tick, action and
detach hooks. An external `extensionFactory` overrides bundled handling. Remote extension
JSON uses the same cancellable Task bridge and can complete synchronously through an
override; render convergence accounts for resource revisions without reentrant rendering.
See the README's parity matrix for format/effect limitations.

Decoration rasterization runs in cancellable `DKVVisualTask` workers. Gradients sample
stable positioned stops in premultiplied sRGB, round corners use analytic area coverage,
and box shadows convolve source alpha with a normalized separable Gaussian. Widths and
radii arrive in device pixels; schema radial dimensions and shadow offsets/blur resolve
their units once in the worker. Results carry unique URI/ownership tokens until the
owning record releases them. Shimmer uses the same Task bridge with explicit frame leases,
retaining old files until replacement Posters decode.

`DKVNinePatchTask` crops independent source textures so their interpolation cannot
sample neighbouring patches. It scales destination caps without changing source insets.
For rounded borders it composites those textures and bakes coverage into the output
alpha; a GPU-only mask is not required. Replacement, disposal and stale completion paths
release only the request's owned files. Pixel-reference tests are separate from the
structural corpus: they do not prove physical-device frame pacing, font shaping or
native Apple compositor/color equivalence.
