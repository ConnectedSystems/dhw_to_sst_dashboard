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
# Northern regions: back to the original placements from 1c448e5
# (the right-aligned lines extend leftward, so these anchors put the
# block just east of the region, where it looked right before).
# Central/South: original placement (west of centroid) — verified optimal.
const LABEL_OFFSETS = (
    (6.0, 0.0),    # Far North  — original position
    (4.0, 0.5),    # North      — original position
    (-4.0, -1.0),  # Central    — original position
    (-5.0, -1.0),  # South      — original position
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

    # Per-region labels: 12/8/4-week SST values + threshold + delta.
    # Each line is a separate right-aligned text! call so the numbers line up.
    LINE_H = 0.55  # line spacing in degrees latitude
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

        # 4 lines, each right-aligned at (x, y - k*LINE_H)
        lines = (
            string("12 wk: ", string(round(v12; digits=1)), "°C (+", string(round(v12 - thr; digits=1)), ")"),
            string("8 wk: ", string(round(v08; digits=1)), "°C (+", string(round(v08 - thr; digits=1)), ")"),
            string("4 wk: ", string(round(v04; digits=1)), "°C (+", string(round(v04 - thr; digits=1)), ")"),
            string("Threshold: ", string(round(thr; digits=1)), "°C"),
        )

        k = Int64(0)
        while k < Int64(4)
            line = lines[k+Int64(1)]
            text!(
                ax, x, y - Float64(k) * LINE_H;
                text=line,
                align=(:right, :center),
                fontsize=13,
                color=:black,
            )
            k = k + Int64(1)
        end
        i = i + Int64(1)
    end

    # Fixed geographic extent with a little padding.
    WM.limits!(ax, 140.0, 156.0, -24.5, -10.0)

    return fig
end