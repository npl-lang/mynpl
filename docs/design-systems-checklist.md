# NPL UI — Four Design Systems Feature & Verification Checklist

Verification status for **Material Design 3**, **Microsoft Fluent 2**, **IBM Carbon v11**, and **Apple Human Interface Guidelines (HIG)** implemented on top of `npl-ui` (`wgpu-native`, 120Hz GPU backend, zero extra external dependencies).

## 0. Core NPL UI Engine Extensions & Shader Fixes

### Layout Engine (`lib/npl/ui/native/ui_layout.c`, `lib/npl/ui/scene.sld`)
- [x] `flex-wrap #t` (`LAYOUT_FLEX_WRAP`) multi-line row wrapping flow (`ui_design_systems_test.scm`)
- [x] `flex-wrap` ancestor auto-height propagation (`has_wrap` + `measure_height_for_width`), ensuring wrapping cards enclose all rows without overflow (`ui_design_systems_test.scm`, visually verified on M3 Filter Chips)
- [x] `justify space-evenly` (`justify = 5`) equal leading/middle/trailing spacing (`ui_design_systems_test.scm`, visually verified on Apple HIG Floating Toolbar)
- [x] Grid child `col-span` supporting 12-col (M3 / Fluent 2) and 16-col 2x Grid (IBM Carbon) with accurate row/width/height intrinsic measurement (`ui_design_systems_test.scm`, visually verified on Carbon & Fluent 2)

### Surface Geometry & GPU Compositing (`ui_internal.h`, `ui_scene.c`, `ui_gpu_cmds.c`, `ui_gpu_wgpu.c`, `shaders/{quad,glass}.wgsl`)
- [x] Per-corner radii `radius (tl tr br bl)` (`r0..r3`) in 96-byte `NplUiNodeStyle` (`ui_design_systems_test.scm` GPU pixel test, used in M3 Filled Text Field & Apple HIG Inset Grouped List)
- [x] Directional elevation shadow offsets `shadow-ox` / `shadow-oy` (used in Fluent 2 & Apple HIG)
- [x] Continuous squircle corners (`corner-style continuous`) vs circular (`corner-style circular`) (`ui_corner_style_test.scm`, used in Apple HIG)
- [x] In-order `CMD_GLASS` compositing (`glass_batch_split`), allowing Acrylic / Liquid Glass containers to refract/blur the backdrop while rendering nested foreground text and buttons razor-sharp (`ui_glass_test.scm`, `ui_scene_glass_test.scm`, visually verified on Fluent 2 Acrylic Card & Apple HIG Liquid Glass Toolbar)
- [x] **WGSL diagonal seam fix** (`quad.wgsl`, `glass.wgsl`): clamped screen-space derivative `aa` to `[0.5/scale, 1.0/scale]` to prevent `fwidth()` spikes across shared triangle diagonals under software Vulkan/Lavapipe (`ui_design_systems_test.scm` pixel regression test + visually verified across all 4 PNGs)

### Motion & Animation Engine (`ui_scene.c`, `ui_ffi.c`, `anim.sld`)
- [x] 120Hz C-owned `cubic-bezier` timed tween with Newton-Raphson solver (`node-animate-tween!`, `ui_design_systems_test.scm`)
- [x] Apple HIG physics spring conversion `spring-from-response` (`response`, `damping-ratio` → `stiffness`, `damping`) (`ui_design_systems_test.scm`)
- [x] 10 official motion presets (`motion-m3-emphasized-decel/accel`, `motion-m3-standard`, `motion-fluent-decel/fast`, `motion-carbon-productive/expressive`, `motion-apple-snappy/bouncy/smooth`)

### Headless Interaction Primitives (`lib/npl/ui/primitives.sld`, `lib/npl/ui.sld`)
- [x] `disclosure` (collapsible/accordion state primitive, tested in `ui_design_systems_test.scm`, Carbon Accordion, Fluent Dropdown, Apple Disclosure Group)
- [x] `radio-group` (roving-tabindex keyboard navigation + selection signal, tested in `ui_design_systems_test.scm`)
- [x] `sheet-overlay` (top-layer `portal` scrim + reactive `window-size-signal` + Escape dismissal, used in `m3-dialog`, `fluent-dialog`, `carbon-modal`, `hig-sheet`; passes `ui_visual_lint_test.scm`)

## 1. Material Design 3 (`(npl ui ds material3)`)
- [x] Official tonal color roles (`m3-dark-theme`, `m3-light-theme`, dynamic `make-m3-theme` from seed `#6750A4`)
- [x] Navigation Rail (`m3-nav-rail`) with pill active indicator & integrated FAB (`flex-shrink 0` protected)
- [x] Top App Bar (`m3-top-app-bar`) & Primary Tabs (`m3-tabs`) with `layout-id` sliding indicator (`motion-m3-emphasized-decel`)
- [x] Buttons (`m3-button`: `filled`, `tonal`, `outlined`, `text`) with pointer-origin ripple feedback
- [x] Floating Action Button (`m3-fab`: standard 56×56 & extended with vector icon + label)
- [x] Cards (`m3-card`: `elevated`, `filled`, `outlined`)
- [x] Segmented Button (`m3-segmented-button`) with active checkmark icon & outer pill radii
- [x] Wrapping Filter Chips (`m3-chip`, `m3-chip-group`) powered by `flex-wrap #t` with full parent enclosure
- [x] Filled Text Field (`m3-text-field`) with per-corner radius `(4 4 0 0)`
- [x] Pointer-Drag Slider (`m3-slider`) with rounded pill handle & active track fill
- [x] Switch (`m3-switch`) with checkmark icon in active thumb & M3 emphasized motion
- [x] Linear Progress Indicator (`m3-progress-linear`)
- [x] Modal Dialog (`m3-dialog`) built on `sheet-overlay` with 28px XL corners & Escape dismissal
- [x] Snackbar (`m3-snackbar`) with non-clipping action button
- [x] Headless GPU render & visual inspection (`ds_material3.png`)

## 2. Microsoft Fluent 2 (`(npl ui ds fluent2)`)
- [x] Neutral & Microsoft Brand Blue token ramps (`fluent-dark-theme`, `fluent-light-theme`)
- [x] Command Bar (`fluent-command-bar`) with primary/secondary/subtle actions
- [x] Pivot Tabs (`fluent-pivot-tabs`) with bottom brand indicator bar
- [x] Acrylic Glass Card (`fluent-acrylic-card`) with real GPU backdrop blur, specular rim, directional shadow, and razor-sharp foreground text/buttons
- [x] Neutral Elevated Card (`fluent-card`) with 4px/8px geometry & `shadow-oy`
- [x] 12-column responsive layout (`display grid grid-cols 12` with `col-span 7` + `col-span 5`)
- [x] Buttons (`fluent-button`: `primary`, `secondary`, `outline`, `subtle`) with Fast-Out Decelerate motion
- [x] Text Input (`fluent-input`) with 2px bottom brand focus bar
- [x] Dropdown Picker (`fluent-dropdown`) built on `disclosure` with interactive option list
- [x] Pointer-Drag Slider (`fluent-slider`) with brand accent track & circular ring thumb
- [x] Switch (`fluent-switch`) & Checkbox (`fluent-checkbox`)
- [x] Badges (`fluent-badge`: `brand`, `success`, `warning`, `danger`)
- [x] InfoBar (`fluent-info-bar`: `info`, `success`, `warning`, `error`)
- [x] Progress Bar (`fluent-progress-bar`) & Persona (`fluent-persona`)
- [x] Modal Dialog (`fluent-dialog`) built on `sheet-overlay` with 8px corners & directional shadow
- [x] Headless GPU render & visual inspection (`ds_fluent2.png`)

## 3. IBM Carbon Design System v11 (`(npl ui ds carbon)`)
- [x] Official Gray 100 / Gray 10 / White layer themes (`carbon-g100-theme`, `carbon-g10-theme`, `carbon-white-theme`)
- [x] Strict `0px` sharp architectural geometry & zero drop shadows across all containers
- [x] Global 48px UI Shell (`carbon-ui-shell`) with compact 32px header actions & SideNav with 3px Blue 60 active rail
- [x] 16-column Carbon 2x Grid (`display grid grid-cols 16`) with `carbon-tile` (`col-span` 4+4+4+4 KPI row & 10+6 workspace split)
- [x] Breadcrumb (`carbon-breadcrumb`) & High-Contrast Tags (`carbon-tag`: `blue`, `teal`, `purple`)
- [x] Tabs (`carbon-tabs`) with 2px top Blue 60 active indicator
- [x] Multi-Step Progress Indicator (`carbon-progress-indicator`) with completed/current/incomplete step rails
- [x] Inline Notification (`carbon-inline-notification`) with 3px left severity rail
- [x] Structured Data Table (`carbon-data-table`) with monospace cells, interactive row selection & Pagination (`carbon-pagination`)
- [x] Buttons (`carbon-button`: `primary`, `secondary`, `tertiary`, `ghost`, `danger`, plus `'sm` header size)
- [x] Text Input (`carbon-text-input`) with helper text & Toggle (`carbon-toggle`)
- [x] Accordion (`carbon-accordion`) built on `disclosure` primitive
- [x] Sharp Architectural Modal (`carbon-modal`) built on `sheet-overlay` with 0px corners & full-bleed split footer
- [x] Headless GPU render & visual inspection (`ds_carbon.png`)

## 4. Apple Human Interface Guidelines (`(npl ui ds apple-hig)`)
- [x] Semantic system color tokens (`apple-dark-theme`, `apple-light-theme`)
- [x] macOS Window Chrome (`hig-window-chrome`) with traffic lights, Search Field (`hig-search-field`), and toolbar actions
- [x] NavigationSplitView Vibrant Sidebar (`hig-sidebar`) with continuous squircle active selection pill
- [x] Segmented Control (`hig-segmented-control`) with elevated active pill contrast & spring transition
- [x] Inset Grouped Settings List (`hig-inset-group`, `hig-list-row`) using per-corner continuous squircle radii
- [x] Pointer-Drag Slider (`hig-slider`) with shadowed circular knob & blue active fill
- [x] Circular iOS/macOS Toggle (`hig-toggle`) with bouncy spring physics
- [x] Stepper (`hig-stepper`) with live value readout & `- / +` controls
- [x] Disclosure Group (`hig-disclosure-group`) built on `disclosure` with continuous squircle card container
- [x] Continuous Squircle Cards (`hig-card`), Pill Badges (`hig-badge`), and Buttons (`hig-button`: `filled`/`prominent`, `tinted`, `gray`, `plain`)
- [x] Floating Liquid Glass Toolbar (`hig-glass-toolbar`) with real GPU backdrop refraction, `space-evenly` distribution, and sharp foreground buttons
- [x] Modal Sheet (`hig-sheet`) built on `sheet-overlay` with 20px continuous squircle & `motion-apple-smooth` spring
- [x] Headless GPU render & visual inspection (`ds_apple_hig.png`)

## 5. Automated Test & Build Verification
- [x] `npl --locked test`: **24 / 24** unit & integration test suites passing (zero regressions)
- [x] `ui_visual_lint_test.scm`: zero ASCII glyphs, zero hardcoded window dimensions
- [x] `nplc` native shared-link build of `design-systems-showcase` passing cleanly across all 4 design systems
