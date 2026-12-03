# DivKit on Apple TV (tvOS)

DivKit renders the same cards on Apple TV as on iPhone and iPad. The tvOS client is the iOS client
in `client/ios`, built for tvOS 15 and later. The focus engine and the Siri Remote replace touch.

iOS behavior is unchanged. tvOS code is behind `#if os(tvOS)`, or an existing `#if os(iOS)` guard
was widened to `#if os(iOS) || os(tvOS)`.

## Setup

`Package.swift` declares `.tvOS(.v15)`. Every library product builds for tvOS: `DivKit`,
`LayoutKit`, `LayoutKitInterface`, `Serialization`, `DivKitExtensions`, `DivKitMarkdownExtension`,
`DivKitSVG` and `DivKitKMP`. Add the package to a tvOS target exactly as you would on iOS:

```swift
let components = DivKitComponents(urlHandler: MyUrlHandler())
let divView = DivView(divKitComponents: components)
divView.setSource(DivViewSource(kind: .json(json), cardId: "main"))
```

When the app links DivKit through an Xcode project, also link the `LayoutKit` and `VGSL`
products. They are shared frameworks on tvOS, and an app that links only `DivKit` fails with
undefined symbols. `Samples/TVOSSample/project.yml` shows a working setup.

Leave room around focusable items. A focused item scales up, so give galleries `paddings`, and
avoid `clip_to_bounds` on parents of focusable items.

## Remote interaction model

| Remote input | What DivKit does |
| --- | --- |
| Swipe or arrow keys | The focus engine moves focus between focusable elements. Galleries, pagers and tab bars scroll to keep the focused item visible, with half an item of look-ahead. |
| Select (click) | Performs `actions`, the same path as a tap on iOS. `action_animation` and `press_start_actions`/`press_end_actions` run. |
| Select twice quickly | Performs `doubletap_actions`. A single press waits for the double-press interval only when the element has double-tap actions. |
| Hold Select | Performs `longtap_actions`. The following release does not also run `actions`. |
| Menu / Back | Passed to the app, so dismissal and navigation stay with the host. |
| Play/Pause and other buttons | Passed up the responder chain to the host. |

An element is focusable when it is enabled (`is_enabled`) and has `actions`, `longtap_actions`,
`doubletap_actions` or `focus.on_focus`/`on_blur`. Inputs, selects, sliders, switches, tab titles
and text with range actions are also focusable. Other elements are not.

The default focus effect scales the element to 1.08 and adds a soft shadow, inside the focus
animation coordinator. The element is raised above its neighbors while focused. Tab titles scale to
1.1. Text with range actions shows a glow instead of a scale, so the text keeps its frame.

## Parity matrix

Statuses:

- ✅ Same behavior as iOS.
- 🔁 Works through a tvOS replacement, described in the Notes column.
- ⚠️ Partial.
- ➖ Not applicable on Apple TV.

### Div elements

| Element | tvOS | Notes |
| --- | --- | --- |
| `text` | ✅ | Ranges, images, gradients, truncation, `autoEllipsize` and markdown all render. |
| `text` range actions (`ranges[].actions`) | 🔁 | The text becomes focusable. Select performs the action if there is one range action. If there are several, Select opens an action sheet listing the range texts. |
| `text` selection (`selectable`) | ➖ | tvOS has no text selection or edit menu. The text renders normally. |
| `image`, `gif` | ✅ | Includes `preview`, `placeholder_color`, tint, filters, `appearance_animation` and nine-patch backgrounds. |
| `separator` | ✅ | |
| `container` | ✅ | Vertical, horizontal and overlap orientations, `layout_mode: wrap`, `separator`, `aspect` and `clip_to_bounds`. |
| `grid` | ✅ | |
| `gallery` | ✅ | Focus scrolls the gallery to the focused item, and all `scroll_mode` values work. Collection cells are not focusable themselves; their contents are. |
| `pager` | ✅ | Focus moves between pages, and `scroll_to`/`set_current_item` actions work. |
| `tabs` | 🔁 | Focus a tab title and press Select to change tabs. Swiping tab content is off, because swipes move focus. |
| `state` | ✅ | `set_state`, transitions (`transition_in`/`out`/`change`) and `state_id_variable` work. |
| `state` `swipe_out_actions` | ➖ | Needs a touch swipe. Use an action on a focusable element instead. |
| `custom` | ✅ | Host-provided. `DivCustomBlockFactory` works unchanged. |
| `indicator` | ✅ | |
| `slider` | 🔁 | Focusable. Left and right change the value by `max(step, range / 20)`, like Android's `keyProgressIncrement`. On a range slider, Select switches between the thumbs. Dragging is not available. |
| `switch` | 🔁 | `UISwitch` doesn't exist on tvOS, so the switch is drawn by `TVSwitch`, a focusable 80×48 control. Select toggles it, and `is_enabled` is respected. |
| `input` | 🔁 | A `UITextField` in the native tvOS floating platter. Select opens the system keyboard. `text_variable`, masks, validators, `filters`, `on_focus`/`on_blur`, `keyboard_type`, `max_length` and `enter_key_actions` work. |
| `input` (multi-line) | ⚠️ | Becomes a single-line field, because the tvOS keyboard edits one line. |
| `select` | 🔁 | `UIPickerView` doesn't exist on tvOS. Select opens an action sheet of the options, with the current value preselected. |
| `video` | ✅ | AVPlayer playback: `autostart`, `repeatable`, `muted`, `preview`, `scale`, `player_settings_payload`, `elapsed_time_variable`, the `start`/`pause` video actions and the `resume`/`pause`/`end`/`fatal` callbacks. The remote's Play/Pause button is left to the host app. |

### Element properties

| Property | tvOS | Notes |
| --- | --- | --- |
| `actions`, `longtap_actions`, `doubletap_actions` | 🔁 | Select, hold Select and double Select. See the remote interaction model. |
| `press_start_actions`, `press_end_actions` | 🔁 | Run when Select is pressed and released, on elements that also have `actions`, `longtap_actions` or `doubletap_actions`. |
| `hover_start_actions`, `hover_end_actions` | ➖ | Apple TV has no pointer. Use `focus.on_focus`/`on_blur`. |
| `action_animation` | ✅ | Plays while Select is held. |
| `focus.on_focus`, `focus.on_blur` | ✅ | Run when the focus engine moves focus. |
| `focus.border`, `focus.background` | ✅ | Applied in place on focus, without rebuilding the card. |
| `focus.next_focus_ids` | ✅ | Arrow presses go to the given element ids. The schema still lists this property as Android-only. |
| `visibility`, `visibility_actions`, `disappear_actions` | ✅ | |
| `transform`, `alpha`, `border`, `shadow`, `background` (all types), `paddings`, `margins` | ✅ | |
| `transition_in`/`out`/`change`, `animators` | ✅ | |
| `tooltips` | ✅ | Modal and non-modal tooltips. tvOS has no device rotation, so orientation tracking is off. |
| `accessibility` | ✅ | VoiceOver labels, hints, traits and `mode` are exported as on iOS. |
| `extensions` | ✅ | Every `DivKitExtensions` handler builds. Pinch-to-zoom is a no-op, because there are no pinch gestures. |
| `layout_provider`, `variables`, `variable_triggers`, `functions` | ✅ | |
| `reuse_id` | ✅ | |

### Actions

| Action | tvOS | Notes |
| --- | --- | --- |
| `set_variable`, `array_*`, `dict_set_value`, `copy_*` variable actions | ✅ | |
| `set_state`, `set_stored_value`, `timer`, `video`, `download`, `submit` | ✅ | |
| `scroll_to`, `scroll_by`, `set_current_item`, `animator_start`/`stop` | ✅ | |
| `show_tooltip`, `hide_tooltip` | ✅ | |
| `focus_element`, `clear_focus` | ✅ | Same as iOS: they focus or blur `input` elements. |
| `custom`, URL actions (`div-action://…` and any host URL) | ✅ | |
| `copy_to_clipboard` | ➖ | tvOS has no pasteboard. The action does nothing. |
| Haptic feedback | ➖ | Apple TV has no haptics. The action does nothing. |
| `menu` (context menu) | ⚠️ | Needs tvOS 17. |

### Expressions, variables and data

| Feature | tvOS | Notes |
| --- | --- | --- |
| Expressions and built-in functions | ✅ | Calculation is platform-independent, and the full expression test suite runs on tvOS. |
| Card, global and local variables, stored values | ✅ | |
| Templates and `$` references | ✅ | |
| Patches and `download` | ✅ | |
| Timers | ✅ | |

### Extensions and host abstractions

| Extension | tvOS | Notes |
| --- | --- | --- |
| `DivKitMarkdownExtension` | ✅ | The default font is the body text style. |
| `DivKitSVG` | ✅ | |
| `DivKitKMP` | ✅ | |
| Lottie and Rive | ✅ | Host-provided through `DivKitExtensions` abstractions, which build on tvOS. |
| `DivKitExtensions` animations, shimmers, size provider and extension handlers | ✅ | Pinch-to-zoom is ➖. |

### Debugging and tools

| Feature | tvOS | Notes |
| --- | --- | --- |
| `ErrorListView` debug overlay | ⚠️ | Shows errors. It has no copy button, because tvOS has no pasteboard. |
| Logging, reporters and `DivActionHandler` callbacks | ✅ | |

## Tests

All iOS test schemes run on tvOS. The same JSON test data covers both platforms.

| Suite | iOS | tvOS |
| --- | --- | --- |
| `UnitTests` XCTest bundles | 5,115 | 5,092 (the 23 fewer are LayoutKit tests of iOS-only APIs) |
| `UnitTests` Swift Testing suites | 700 | 700 |
| `DivKitTVOSTests` (SwiftPM, no host app) | – | 53 (7 skipped) |
| `DivKitTVOSTests` (hosted in the tvOS sample) | – | 53 |

`IntegrationTests/action_before_bind.json` fails on iOS too, including on unmodified upstream
`main`, so it is not tvOS-specific.

`DivKitTVOSTests` covers the tvOS behavior:

- **Focus:** which elements are focusable, the focus engine moving between items, the focus scale
  and shadow, and `on_focus`/`on_blur`.
- **Focus appearance:** `focus.border` and `focus.background`.
- **Next focus:** `next_focus_ids` for every direction.
- **Presses:** Select, hold Select, double Select, `action_animation` and ignored buttons.
- **Select element:** the action sheet.
- **Slider:** stepping and range thumbs.
- **Switch:** size, focusability and toggling.
- **Text ranges:** focusability, the action sheet and the focus glow.

The focus engine and `UIControl` target-action only run inside an application, so 7 tests skip
under SwiftPM and run in the hosted sample.

```sh
# SwiftPM, no host app
xcodebuild test -scheme DivKit-Package -only-testing:DivKitTVOSTests \
  -destination 'platform=tvOS Simulator,name=Apple TV'

# Hosted in the tvOS sample, with a live focus engine
cd Samples/TVOSSample
xcodebuild test -project DivKitTVOSSample.xcodeproj -scheme DivKitTVOSSample \
  -destination 'platform=tvOS Simulator,name=Apple TV'

# The full iOS unit test plan, on tvOS
xcodebuild test -scheme UnitTests -destination 'platform=tvOS Simulator,name=Apple TV'
```

`SnapshotTests` must run on an iPhone 14 simulator (`iPhone14,7`). Its reference images are
iOS-only.

## Sample app

`Samples/TVOSSample` is a tvOS app that renders `Sample.json`. The card shows:

- focusable tiles that report the focused and selected item;
- an inline text action;
- a slider, a select, a switch and an input, each bound to a variable;
- a state switched by `set_state`.

The app also hosts `DivKitTVOSTests`. The Xcode project is generated with
[XcodeGen](https://github.com/yonaskolb/XcodeGen). Run `xcodegen generate` in `Samples/TVOSSample`
after you add or remove test files.

## Known limitations

- Hover, pinch-to-zoom, text selection, `copy_to_clipboard`, haptics and `swipe_out_actions` have
  no Apple TV counterpart.
- Multi-line inputs edit a single line.
- Inputs and selects use the native tvOS text-field platter, which ignores the text field's border
  style.
- The remote's Play/Pause button is not mapped to `video`. Handle it in the host app if needed.
- System material blurs use the closest style that tvOS has.
- Context menus need tvOS 17.
- The focus scale can overlap neighbors or be clipped by a parent with `clip_to_bounds`.
