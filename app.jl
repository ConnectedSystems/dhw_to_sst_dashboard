#!/usr/bin/env julia
# app.jl — Therapy.jl application entry point for the DHW→SST dashboard.
#
# Usage (from project root):
#   julia --project=. app.jl dev      # Development server with HMR
#   julia --project=. app.jl build    # Static build to dist/
#   julia --project=. app.jl preview  # Serve built dist/ locally

if !haskey(ENV, "JULIA_PROJECT")
    using Pkg
    Pkg.activate(@__DIR__)
end

using Therapy
using WasmMakie

# Register WasmMakie as the Canvas2D provider so @island plots compile
# against its WasmGC import surface and pages embed the replayer glue.
Therapy.register_canvas_provider!(
    name = "WasmMakie",
    import_specs = WasmMakie.import_specs,
    js_glue = WasmMakie.js_glue,
)

cd(@__DIR__)

app = App(
    routes_dir = "src/routes",
    components_dir = "src/components",
    title = "DHW to SST — Great Barrier Reef",
    output_dir = "dist",
    tailwind = true,
    dark_mode = false,
)

Therapy.run(app)