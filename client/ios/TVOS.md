# DivKit on tvOS

This fork adds tvOS 15+ support, including the Apple TV focus engine, to the DivKit Swift package. It is based on tag 33.13.0. iOS behavior is unchanged: every tvOS change is behind `#if os(tvOS)`, or an existing `#if os(iOS)` guard was widened to `#if os(iOS) || os(tvOS)`.

## What changed

### Build (commit "Build DivKit for tvOS")

- `Package.swift` declares `.tvOS(.v15)`. All library targets build for tvOS: DivKit, LayoutKit, Serialization, DivKitExtensions, DivKitMarkdownExtension, DivKitSVG and DivKitKMP.
- About 170 files had `#if os(iOS)` widened to `#if os(iOS) || os(tvOS)`.
- Code that uses tvOS-unavailable UIKit API (`UISwitch`, `UIPickerView`, `UIPasteboard`, `UIMenuController`, feedback generators, `isExclusiveTouch`, some gestures and materials) is guarded. On tvOS it falls back to a static or no-op version:
  - `SwitchBlock` renders `TVSwitch`, a small focusable drawn toggle. Select toggles it.
  - Haptics and copy-to-clipboard actions do nothing.
  - Text selection and edit menus are off.
  - Select-type and multi-line inputs become single-line `UITextField`s, which open the system keyboard on tvOS.

### Focus engine (commit "Add tvOS focus engine support")

All focus handling sits in `DecoratingView` (`LayoutKit/UI/Blocks/DecoratingBlock+UIViewRenderableBlock.swift`), which wraps every block that has actions. No per-block code is needed.

- **Focusability:** a `DecoratingView` is focusable when it is enabled and has tap, long-tap or double-tap actions, or `focus.on_focus`/`on_blur` actions. Blocks without actions are not focusable.
- **Focus effect:** on focus, the view scales to 1.08 and shows a soft shadow (opacity 0.35, radius 16, y offset 12). The animation runs inside the focus animation coordinator. The shadow is drawn by a sibling view placed below the block, so the block's own `masksToBounds` cannot clip it. `zPosition` is raised on the view and on its collection cell so the scaled view draws over its neighbors.
- **Select:** pressing Select runs the same `actions` path as a tap on iOS (`pressesEnded`). The press shows a highlight state and scales back to 1.0 while held. A cancelled press does nothing. Holding Select runs `longtap_actions`. Other buttons are passed up the responder chain.
- **Touch gestures:** tap recognizers ignore presses and only accept direct touches. Indirect touches from the Siri Remote touch surface are forwarded up the responder chain, so they reach the focus engine and scroll views.
- **`focus.on_focus` / `focus.on_blur`:** these run when the view gains or loses focus. On tvOS, `DivActionsHolder.addActions` passes them to `DecoratingBlock` as `focusActions` and `blurActions`. On iOS they are always nil, so the iOS block tree is unchanged.
- **Galleries and pagers:** `GalleryView` overrides `didUpdateFocus`. It scrolls the focused item into view with half an item of margin on each side, so the next item is visible and loaded before focus moves to it. `PagerView` uses `GalleryView`, so pagers get this too.
- **Collection cells:** `GenericCollectionViewCell.canBecomeFocused` is false on tvOS, so focus goes to the blocks inside the cell instead of the cell.
- **Tabs:** tab title cells stay focusable, scale to 1.1 on focus, and select through `didSelectItemAt`.

## Unsupported or degraded on tvOS

- `focus.border` and `focus.background` are not applied. DivKit applies them when it builds the block tree (`DivBlockStateStorage.isFocused`), so supporting them would mean rebuilding the card on every focus move. That is costly and can recreate views and lose focus. The default scale-and-shadow effect is used instead.
- `action_animation` is not played for Select presses, because it would fight the focus scale.
- Double-tap actions do not work, because tvOS has no double-press gesture.
- Inline text-range actions (`text.ranges[].actions`) cannot get focus. Only the whole text block can.
- Haptics and copy-to-clipboard do nothing.
- There is no text selection or edit menu.
- Select inputs have no picker. Multi-line inputs become single-line fields.
- Hover, pinch-to-zoom and slider drag do not work. Sliders cannot be changed with the remote.
- Context menus need tvOS 17.
- System material blurs use the closest style available on tvOS.
- Swipe-to-page in swipe containers and tab content is turned off. Use the tab bar to change tabs.
- The focus scale can overlap neighboring blocks, or be clipped by a parent that sets `clip_to_bounds`. Leave spacing around focusable items.

## Testing

`DivKitTVOSTests` (tvOS only) renders a card with a gallery of 3 actionable containers in a `DivView`. It checks that:

- the 3 items are focusable, the gallery cells are not, and nothing else is;
- Select runs the item's action, while a cancelled press or a Play/Pause press does not;
- the focus engine focuses an item, scales it to 1.08 and runs `on_focus`, then runs `on_blur` when focus moves away. This test is skipped when the test host has no active focus engine, which is the case for the SwiftPM test runner without an app host.

```sh
xcodebuild test -scheme DivKit-Package \
  -destination 'platform=tvOS Simulator,name=Apple TV' \
  -derivedDataPath divkit-dd/tvos-test
```

## Notes for upstreaming

- Split the work into smaller PRs: (1) the guard widening and API fallbacks, (2) the focus engine, (3) tests and CI.
- Add a tvOS destination to CI, and add `tvos.deployment_target` to the podspecs if CocoaPods is still published.
- Consider a public focus appearance setting (scale, shadow, or a custom closure) on `DivKitComponents` instead of fixed values.
- Consider supporting `focus.border`/`background` by updating the decoration in place instead of rebuilding the block tree.
- Add an app-hosted test target so the focus engine test runs in CI instead of being skipped.
