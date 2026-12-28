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
using WasmMakie: poly!, text!, lines!, scatter!, limits!, xlims!, ylims!,
    hidedecorations!, hidespines!

include(joinpath(@__DIR__, "..", "dhw_logic.jl"))
using .DhwLogic: estimate_exceedance_value, MMM_THRESHOLDS

include(joinpath(@__DIR__, "..", "generated_geometry.jl"))
include(joinpath(@__DIR__, "..", "generated_coastline.jl"))
include(joinpath(@__DIR__, "..", "generated_basemap.jl"))

# ── Colour palette ────────────────────────────────────────────────────────
# Subtle, low-saturation tones so region fills and labels stay legible.
const LAND_COL  = (0.88, 0.85, 0.80, 0.75)  # warm beige landmass
const COAST_COL = (0.45, 0.40, 0.35, 0.35)  # translucent brown coastline
const REEF_FILL = (0.20, 0.40, 0.60, 0.15)  # management-area fill
const GHOST_COL = (0.55, 0.62, 0.65, 0.18)  # non-Australian land ghost

# "au_strict": only rings that are predominantly Australian longitude.
# "au_ghost":  draw non-Australian rings (PNG etc.) in faint ghost grey.
const LAND_STYLE = 2  # 1 = strict Australia-only, 2 = ghost others

const FIG_W = 900
const FIG_H = 640

# ── Map rotation ─────────────────────────────────────────────────────────
# The GBR coast runs NE–SW (~35° off vertical). Rotating the data ~35°
# clockwise about the map centre makes the coastline run vertically down
# the screen. Applied at build time to ring points, centroids, and cities.
const ROT_COS = 0.8192   # cos(35°)
const ROT_SIN = 0.5736   # sin(35°)
const ROT_LON0 = 148.0   # rotation centre, lon
const ROT_LAT0 = -17.25  # rotation centre, lat

function rot_point(lon::Float64, lat::Float64)::NTuple{2,Float64}
    dl = lon - ROT_LON0
    dt = lat - ROT_LAT0
    return (dl * ROT_COS + dt * ROT_SIN + ROT_LON0,
        -dl * ROT_SIN + dt * ROT_COS + ROT_LAT0)
end


# ── Label anchors (rotated coordinates) ──────────────────────────────────
# Text stays HORIZONTAL, but the anchor where each block starts follows a
# gentle curve parallel to the coastline: the rotated QNW coast runs
# NE–SW, so anchors drift east as they go south, staying a constant offset
# west of the shore. Each block is ~2.9° wide × ~1.7° tall (4 lines at
# fontsize 11). Rotated region western edges: Far North 146.18, North
# 146.09, Central 145.66, South 146.43 — anchor + 2.9° stays clear of all.
const LABEL_ANCHORS = (
    (142.2, -11.2),   # Far North  (block ends ≈145.1 < 146.18)
    (141.8, -15.4),   # North      (block ends ≈144.7 < 146.09)
    (142.0, -19.4),   # Central    (block ends ≈144.9 < 145.66)
    (142.8, -23.4),   # South      (block ends ≈145.7 < 146.43)
)

# ── City markers (approx WGS84 coords) ────────────────────────────────────
const CITIES = (
    ("Cairns", 145.77, -16.92),
    ("Townsville", 146.82, -19.26),
    ("Brisbane", 153.03, -27.47),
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
        xlabel="",
        ylabel="",
        aspect=WM.DataAspect(),
    )
    hidedecorations!(ax)
    hidespines!(ax)

    matrix = sst_exceedance_matrix(dhw)

    # ── Basemap layer 1: land masses (Natural Earth 110m) ────────────────
    # Filled polygons under the region overlays. Australia is drawn fully
    # opaque; Papua New Guinea and other non-Australian rings are drawn in
    # a fainter grey-blue ghost (no label, no emphasis) so the map still
    # reads as continuous geography without distracting from Australia.
    nland = length(LAND_RINGS)
    li = Int64(1)
    while li <= Int64(nland)
        ring = LAND_RINGS[li]
        n = length(ring)
        # Ring bounding box (unrotated) — same PNG test as the coast loop.
        mnx = 1e9; mxx = -1e9; mny = 1e9; mxy = -1e9
        k = Int64(1)
        while k <= Int64(n)
            lx = Float64(ring[k][1]); ly = Float64(ring[k][2])
            if lx < mnx mnx = lx end
            if lx > mxx mxx = lx end
            if ly < mny mny = ly end
            if ly > mxy mxy = ly end
            k = k + Int64(1)
        end
        is_png_region = (mny >= -12.0) && (mnx >= 143.0) && (mxx > 152.0)
        # A ring counts as "Australian" if its eastern edge reaches at least
        # into the Gulf of Papua (>141°) and its northern edge stays south of
        # -10°, i.e. it's the continent itself rather than a PNG island.
        is_au_ring = !(mny >= -10.0) && (mxx > 141.0)
        skip_ring = (LAND_STYLE == 1) && !is_au_ring
        if !skip_ring
            pts = Vector{NTuple{2,Float64}}(undef, n)
            k = Int64(1)
            while k <= Int64(n)
                pts[k] = rot_point(Float64(ring[k][1]), Float64(ring[k][2]))
                k = k + Int64(1)
            end
            if !is_au_ring && LAND_STYLE == 2
                poly!(ax, [pts]; color=GHOST_COL, strokewidth=0)
            else
                poly!(ax, [pts]; color=LAND_COL, strokewidth=0)
            end
        end
        li = li + Int64(1)
    end

    # ── Basemap layer 2: coastline (rotated, drawn OVER the land fill) ───
    # Natural Earth 110m coastline clipped to the AOI. Only segments that
    # are NOT the PNG mainland/Big Island are drawn, in a muted translucent
    # brown so the top-most label block can sit over the coast without
    # heavy visual collision.
    nseg = length(COAST_SEGMENTS)
    i = Int64(1)
    while i <= Int64(nseg)
        seg = COAST_SEGMENTS[i]
        n = length(seg)
        # Segment bounding box (unrotated) to identify the landmass.
        mnx = 1e9; mxx = -1e9; mny = 1e9; mxy = -1e9
        k = Int64(1)
        while k <= Int64(n)
            lx = Float64(seg[k][1]); ly = Float64(seg[k][2])
            if lx < mnx mnx = lx end
            if lx > mxx mxx = lx end
            if ly < mny mny = ly end
            if ly > mxy mxy = ly end
            k = k + Int64(1)
        end
        # Segment belongs to PNG mainland/Big Island: mostly north of -12°,
        # east of 143°, and extending beyond the QLD border lon (~153.5°).
        # The Australian coast stays below -10.7°, so mny >= -12.0 is safe.
        is_png_region = (mny >= -12.0) && (mnx >= 143.0) && (mxx > 152.0)
        if !is_png_region
            xs = Vector{Float64}(undef, n)
            ys = Vector{Float64}(undef, n)
            k = Int64(1)
            while k <= Int64(n)
                (px, py) = rot_point(Float64(seg[k][1]), Float64(seg[k][2]))
                xs[k] = px
                ys[k] = py
                k = k + Int64(1)
            end
            lines!(ax, xs, ys; color=COAST_COL, linewidth=2)
        end
        i = i + Int64(1)
    end

    # Region polygons (rotated). poly! takes a vector of point-tuples.
    nregions = length(REGION_RINGS)
    i = Int64(1)
    while i <= Int64(nregions)
        ring = REGION_RINGS[i]
        n = length(ring)
        pts = Vector{NTuple{2,Float64}}(undef, n)
        k = Int64(1)
        while k <= Int64(n)
            pts[k] = rot_point(Float64(ring[k][1]), Float64(ring[k][2]))
            k = k + Int64(1)
        end
        poly!(ax, [pts]; color=REEF_FILL, strokecolor=:black, strokewidth=2)
        i = i + Int64(1)
    end

    # Per-region labels: 12/8/4-week SST values + threshold + delta.
    # Text is HORIZONTAL; only the block anchor follows the coastline's
    # curvature (see LABEL_ANCHORS). Lines stack vertically.
    LINE_H = 0.45  # line spacing in degrees (rotated frame)
    i = Int64(1)
    while i <= Int64(nregions)
        anchor = LABEL_ANCHORS[i]
        x = Float64(anchor[1])
        y = Float64(anchor[2])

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
                align=(:left, :center),
                fontsize=11,
                color=:black,
            )
            k = k + Int64(1)
        end
        i = i + Int64(1)
    end

    # ── City markers: red dot + label. Cities are rotated with the map. ──
    # Brisbane is off the rotated-frame view, so clamp it to the lower-left
    # corner with a pointer; Cairns and Townsville land in view naturally.
    nc = length(CITIES)
    j = Int64(1)
    while j <= Int64(nc)
        city = CITIES[j]
        (cx, cy) = rot_point(Float64(city[2]), Float64(city[3]))
        # clamp to view (139.8..156.0, -29.8..-8.2); if clamped, nudge marker
        if cy < -29.3
            cx = 140.6
            cy = -29.3
        end
        scatter!(ax, [cx], [cy]; markersize=10, color=:red, strokewidth=1)
        text!(ax, cx + 0.25, cy; text=city[1], align=(:left, :center),
            fontsize=12, color=:red)
        j = j + Int64(1)
    end

    # ── Scalebar (bottom-left of the rotated frame) ──────────────────────
    # The rotated frame is an equiangular projection of lon/lat degrees, so
    # 1° of the frame ≈ 1° of great-circle distance ≈ 111 km. Use a 2° bar.
    SB_X = 140.8
    SB_Y = -28.9
    lines!(ax, [SB_X, SB_X + 2.0], [SB_Y, SB_Y]; color=:black, linewidth=3)
    lines!(ax, [SB_X, SB_X], [SB_Y - 0.15, SB_Y + 0.15]; color=:black, linewidth=2)
    lines!(ax, [SB_X + 2.0, SB_X + 2.0], [SB_Y - 0.15, SB_Y + 0.15]; color=:black, linewidth=2)
    text!(ax, SB_X + 1.0, SB_Y + 0.3; text="≈ 220 km", align=(:center, :bottom),
        fontsize=11, color=:black)

    # ── North arrow (offshore between Cairns and Townsville) ─────────────
    # The map is rotated 35° clockwise (data point d maps to screen
    # direction R(-35°)·d). True north is data direction (0, +1); its
    # screen direction is R(-35°)·(0,1) = (sin 35°, cos 35°), i.e. tilted
    # 35° to the RIGHT of screen-up. The arrowhead is a filled triangle.
    # Placement: open ocean EAST (offshore) of the region outlines, in the
    # gap between the Cairns/Cooktown region (rotated x ≤ 147.77) and the
    # Townsville/Whitsunday region (rotated x ≤ 148.74), vertically between
    # the two city markers. The whole glyph (tip ~0.6° up-right, "N" ~0.55°
    # right of base) stays clear: base x=149.3 keeps the tip at ≈149.9,
    # clear of region 3's eastern edge (148.74) plus margin.
    TH = 35.0 * pi / 180.0
    NA_X = 149.3
    NA_Y = -17.6
    NA_LEN = 1.0
    ux = sin(TH)    # unit vector along the arrow (screen: up and to the right)
    uy = cos(TH)
    px = cos(TH)    # perpendicular unit vector
    py = -sin(TH)
    tipx = NA_X + ux * NA_LEN
    tipy = NA_Y + uy * NA_LEN
    HW = 0.16  # half-width of the arrowhead base
    BL = 0.40  # how far back from the tip the head base sits
    # Shaft stops at the head base so the filled triangle caps it cleanly.
    bx = tipx - ux * BL
    by = tipy - uy * BL
    lines!(ax, [NA_X, bx], [NA_Y, by]; color=:black, linewidth=2)
    # Solid triangular arrowhead (poly!), much cleaner than line "wings".
    # poly! requires explicitly typed point tuples under WasmGC.
    head = Vector{NTuple{2,Float64}}(undef, 3)
    head[1] = (tipx, tipy)
    head[2] = (bx + px * HW, by + py * HW)
    head[3] = (bx - px * HW, by - py * HW)
    poly!(ax, [head]; color=:black, strokewidth=0)
    text!(ax, NA_X + 0.55, NA_Y + 0.45; text="N",
        align=(:left, :bottom), fontsize=13, color=:black)

    # Rotated-frame extent: cover all regions + clamped Brisbane marker.
    WM.limits!(ax, 139.8, 156.0, -30.2, -8.2)

    return fig
end