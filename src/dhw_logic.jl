"""
    dhw_logic.jl — Pure DHW→SST calculation logic (Step 3 extraction).

Shared by:
- SSR route (`src/routes/index.jl`) — server-side rendering
- Island component (`src/components/MapIsland.jl`) — compiled to WASM via WasmTarget
- Build-time scripts

This module has NO dependencies on WasmMakie, Therapy, or Bonito.
"""
module DhwLogic

export estimate_sst_exceedance, estimate_exceedance_value, MMM_THRESHOLDS

"""
    MMM_THRESHOLDS

Maximum Monthly Mean (MMM) bleaching thresholds for the four GBR management regions.
Values from NOAA CRW datasets (1985-1990 + 1993 reference period).
Order: north to south (Far North, North, Central, South).
"""
const MMM_THRESHOLDS = (
    gbr_farnorth=28.7694,
    gbr_north=28.7041,
    gbr_central=28.3422,
    gbr_south=27.6570
)

"""
    estimate_sst_exceedance(dhw::Real) -> Vector{Float64}

Calculate SST exceedance above bleaching threshold for 4, 8, and 12 week periods.
Returns a 3-element vector [12wk, 8wk, 4wk] with values rounded to 2 decimals.
"""
function estimate_sst_exceedance(dhw::Real)
    return round.(dhw ./ [4, 8, 12]; digits=2)
end

"""
    estimate_exceedance_value(dhw::Real) -> Matrix{Float64}

Calculate a 4×3 matrix of SST values needed to achieve the target DHW.
Rows: four regions (north to south). Columns: [12wk, 8wk, 4wk] accumulation periods.
Each cell is the absolute SST (MMM + 1°C + exceedance) required.
"""
function estimate_exceedance_value(dhw::Real)
    tmp = zeros(Float64, 4, 3)
    for (i, threshold) in enumerate(MMM_THRESHOLDS)
        # Bleaching threshold = MMM + 1°C
        tmp[i, :] = reverse((threshold + 1.0) .+ estimate_sst_exceedance(dhw))
    end
    return tmp
end

end # module DhwLogic