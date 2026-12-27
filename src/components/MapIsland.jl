# MapIsland.jl — Interactive DHW→SST map island.
#
# An @island component compiled to WasmGC via WasmTarget.
# Contains a Float64 signal bound to a number input, an Update button,
# and a create_effect that rebuilds and renders the WasmMakie figure.

import WasmMakie as WM
using WasmMakie: render!, WasmCtx

# build_figure() is defined in build_figure.jl (same components_dir).
# Therapy loads all component files alphabetically, so build_figure.jl
# is already in scope when MapIsland.jl is loaded.

@island function MapIsland()
    # Two signals: `dhw_input` tracks the text field live; `dhw` is the
    # committed value the figure reads. The Update button copies input→committed.
    # This mirrors the original dashboard's type-then-Update workflow.
    dhw_input, set_dhw_input = create_signal(Float64(20.0))
    dhw, set_dhw = create_signal(Float64(20.0))

    # Reactive effect: rebuild and render whenever the committed DHW changes.
    create_effect(
        () -> begin
            fig = build_figure(dhw())
            render!(fig, WasmCtx())
        end,
    )

    return Div(
        :class => "flex flex-col gap-4 w-full",
        # Control bar: number input + Update button
        Form(
            :class => "flex flex-wrap items-center gap-3",
            :on_submit => () -> set_dhw(dhw_input()),
            Label(:class => "text-sm font-medium", "Target DHW (°C-weeks):"),
            Input(
                :type => "number",
                :min => "0",
                :max => "100",
                :step => "0.5",
                :value => "20.0",
                :on_input => set_dhw_input,
                :class => "border rounded px-3 py-1.5 w-28 text-sm",
                Symbol("aria-label") => "Target DHW",
            ),
            Button(
                :type => "submit",
                :class => "px-4 py-1.5 rounded bg-blue-600 text-white text-sm font-medium hover:bg-blue-700",
                "Update",
            ),
        ),
        # Canvas container
        Div(
            :class => "w-full bg-white rounded shadow overflow-hidden",
            Canvas(
                :width => 900,
                :height => 640,
                :style => "display:block;width:100%;height:auto;",
                Symbol("aria-label") => "Great Barrier Reef management areas map with SST labels",
            ),
        ),
    )
end