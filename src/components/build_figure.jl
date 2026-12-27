# build_figure.jl — Pure figure construction for the DHW→SST dashboard.
#
# This file is included into the app module (components_dir) and loaded by
# BOTH the SSR route (server) and the @island compiler (WasmTarget).
# It must only use constructs that compile to WasmGC:
#   - typed arrays / tuples / matrices of Float64
#   - while-loops (no for-over-abstract-iterators with closure capture issues)
#   - no string parsing (parse(Float64, ::String) is unsupported in WasmTarget)
#   - no broadcast over tuples in hot paths where avoidable

import WasmMakie as WM
using WasmMakie: poly!, text!, limits!, xlims!, ylims!, hidedecorations!, hidespines!

include(joinpath(@__DIR__, "..", "dhw_logic.jl"))
using .DhwLogic: estimate_exceedance_value, MMM_THRESHOLDS

include(joinpath(@__DIR__, "..", "generated_geometry.jl"))

const FIG_W = 900
const FIG_H = 640

# Label anchor offsets in data coordinates (lon, lat).
# Labels are placed just to the east (right) of each region's eastern edge,
# computed as (max_region_lon + margin) - centroid_lon.
const LABEL_OFFSETS = (
    (1.9, 0.0),    # Far North  — centroid 144.17, edge 145.65 → +1.9
    (1.7, 0.0),    # North      — centroid 146.02, edge 147.28 → +1.7
    (2.7, 0.0),    # Central    — centroid 148.33, edge 150.58 → +2.7
    (2.8, 0.0),    # South      — centroid 151.66, edge 154.00 → +2.8
)

"""
    sst_exceedance_matrix(dhw::Float64) -> Matrix{Float64}

4×3 matrix of absolute SST values (°C) needed to reach `dhw`,
rows = regions north→south, columns = [12wk, 8wk, 4wk].
Thin wrapper so the island closure only sees Float64.
"""
function sst_exceedance_matrix(dhw::Float64)::Matrix{Float64}
    return estimate_exceedance_value(dhw)
end

"""
    build_figure(dhw::Float64) -> WM.Figure

Build the full GBR management-area map with per-region SST labels.
Pure function of `dhw` — no signals, no I/O.
"""
function build_figure(dhw::Float64)::WM.Figure
    fig = WM.Figure(size=(Float64(FIG_W), Float64(FIG_H)))
    ax = WM.Axis(
        fig[1, 1];
        title="SST accumulation by region",
        xlabel="Longitude (°)",
        ylabel="Latitude (°)",
        aspect=WM.DataAspect(),
    )

    matrix = sst_exceedance_matrix(dhw)

    nregions = length(REGION_RINGS)
    i = Int64(1)
    while i <= Int64(nregions)
        ring = REGION_RINGS[i]
        # poly! with a vector-of-points creates one closed ring per call.
        poly!(ax, ring; color=(0.2, 0.4, 0.6, 0.15), strokecolor=:black, strokewidth=2)
        i = i + Int64(1)
    end

    # Per-region labels: 12/8/4-week SST values + threshold.
    i = Int64(1)
    while i <= Int64(nregions)
        c = CENTROIDS[i]
        off = LABEL_OFFSETS[i]
        x = Float64(c[1]) + Float64(off[1])
        y = Float64(c[2]) + Float64(off[2])

        thr = Float64(MMM_THRESHOLDS[i])
        # matrix columns are [12wk, 8wk, 4wk]
        v12 = Float64(matrix[i, 1])
        v08 = Float64(matrix[i, 2])
        v04 = Float64(matrix[i, 3])

        label = string(
            "12 wk: ", string(round(v12; digits=1)), "°C\n",
            "8 wk: ", string(round(v08; digits=1)), "°C\n",
            "4 wk: ", string(round(v04; digits=1)), "°C\n",
            "Threshold: ", string(round(thr; digits=1)), "°C",
        )

        text!(
            ax, x, y;
            text=label,
            align=(:left, :center),
            fontsize=13,
            color=:black,
        )
        i = i + Int64(1)
    end

    # Fixed geographic extent with a little padding.
    WM.limits!(ax, 140.0, 156.0, -24.5, -10.0)

    return fig
end