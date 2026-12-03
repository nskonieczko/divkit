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
      render/                   SceneGraph renderers per div type                         (DKV_*)
    sample/                     sample channel scene
scripts/                        build + headless test runners (brs-node)
tests/                          known-failure lists for shared test_data suites
```

## Conventions

* All global functions are prefixed by module: `DK_` (util), `DKE_` (expressions),
  `DKR_` (runtime), `DKL_` (layout), `DKV_` (view/render). No other global names.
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

## Renderer (`components/divkit/render` + `source/divkit/layout`)

Takes the resolved tree and produces SceneGraph nodes. Layout is computed by the pure
`DKL_` engine (measure/arrange with wrap_content / match_parent / fixed / weights,
margins, paddings, alignment, aspect, constraints), then nodes are created/reused by
`__path` so focus, scroll offsets, and running animations survive re-renders.
