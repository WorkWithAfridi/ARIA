# Component contracts

Use these contracts when building or changing shared UI. Map the existing primitives and product states before adding a variant. The product's platform conventions determine the control implementation.

| Component | Implementation contract | Verify at runtime |
| --- | --- | --- |
| Button and link | Use a link for a destination and a button for an action. Name icon-only actions. Reserve the inverse fill for the primary action. Preserve the name or progress meaning in pending states. | Focus remains visible on filled and outlined treatments. The pending action cannot submit twice. A failure gives the user a retry or next step. |
| Navigation and filters | Use route semantics for navigation. Choose toggle buttons, tabs, or a selection group according to behavior. Show the current state using labels, shape, position, or glyphs alongside tone. | Back and deep links still work. Active route and selected filter are distinguishable. Focus remains usable when results change or labels wrap. |
| Field and form | Keep a persistent label, associate relevant instructions and errors, and preserve entered data on recoverable errors. Express required, invalid, pending and disabled states through both visible UI and semantics. | At narrow width or large type, the input, error, and action remain reachable. Keyboard submission and repeated submissions behave as intended. |
| Switch and slider | Keep a visible label and expose checked state or range/value through native semantics. Pair switch tone with thumb position and show meaningful units where the value needs interpretation. | Keyboard or remote operation and touch work. On and off, bounds, and disabled states remain clear in both themes. |
| Cards and metrics | Use a surface when it signals a meaningful group. Keep figures aligned with their labels and use tabular numbers for shared comparisons. Preserve real links and actions when a card contains nested actions. | Long content wraps or reflows. Main and secondary actions each have a clear target. Reading order follows the task at every layout. |
| Dialog, sheet, popover | Use the appropriate native primitive. Provide a clear title and dismissal where applicable, assign initial focus, and restore it to a suitable target on close. Use readable controls over scrims. | Keyboard, back, escape, and outside interactions match the product contract. Content and actions remain reachable with a keyboard or at large type. |
| Status and recovery | Name the condition, explain what the user can still do, and give a useful next action. Use status semantics where the update needs announcement. Keep hue out of state signaling. | Loading, empty, error and offline states are driven by real state or fixtures. Retry preserves useful context and the announcement is understandable. |
| Media control and chart | Keep controls, axes and labels on grayscale roles. Bound artwork and any media-derived backdrop to the content region. Use text, patterns, strokes, or signed values for series and directions. | The control stays readable on real media. Keyboard or platform semantics expose playback or data values. Scrubbing, zoom, and selection preserve their behavior. |

## Choose the smallest useful state set

Use the states the component can actually reach. For an async action, check progress, success, failure and retry. For a read-only control, focus on hierarchy, semantics and reflow. Verify changed variants in context with the [QA guide](qa.md) and record the state, viewport, and theme that reproduced any issue.
