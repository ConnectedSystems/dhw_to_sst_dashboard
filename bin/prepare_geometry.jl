"""
bin/prepare_geometry.jl — build-time geometry preparation (Step 4).

Reads the GBR Marine Park Management Areas GeoPackage and emits
`src/generated_geometry.jl` containing fully-typed Julia constants:

- `REGION_NAMES::Vector{String}`  — region labels (N -> S), from AREA_DESCR
- `REGION_RINGS::Vector{Tuple{Float64, Float64}}[]`
      One exterior ring per region (flattened to 2-tuples)
- `REGION_HOLES::Vector{Vector{Tuple{Float64, Float64}}}`
      All interior rings (holes) across regions
- `CENTROIDS::Vector{Tuple{Float64, Float64}}`

Rings are flattened to 2-tuples so they can cross the WasmGC boundary
into @island components (GeoInterface objects cannot).

Run with the tool environment (has GeoDataFrames):
    julia --project=.agents/toolenv bin/prepare_geometry.jl
"""

module PrepareGeometry

import GeoDataFrames
using GeoInterface

const GDF = GeoDataFrames

const GPKG_PATH = joinpath(
    @__DIR__, "..", "data", "spatial", "GDA-2020",
    "Great_Barrier_Reef_Marine_Park_Management_Areas_20_1685154518472315942.gpkg"
)

const OUTPUT_PATH = joinpath(@__DIR__, "..", "src", "generated_geometry.jl")

"""
    flatten_ring(geom) -> (exterior::Vector{Tuple{Float64, Float64}},
                           holes::Vector{Vector{Tuple{Float64, Float64}}})

Extract exterior ring and interior rings (holes) of a single polygon as 2-tuple vectors.
"""
function flatten_ring(geom)
    exterior = [(Float64(p[1]), Float64(p[2]))
                for p in GeoInterface.getpoint(GeoInterface.getring(geom, 1))]
    holes = Vector{Tuple{Float64,Float64}}[]
    for i in 2:GeoInterface.nring(geom)
        ring = [(Float64(p[1]), Float64(p[2]))
                for p in GeoInterface.getpoint(GeoInterface.getring(geom, i))]
        push!(holes, ring)
    end
    return exterior, holes
end

"""
    flatten_polygon(geom) -> (exterior_rings::Vector{Tuple{...}}, all_holes::Vector{Vector{...}})

Flatten a Polygon or MultiPolygon. Returns the first (primary) exterior ring
plus all interior holes, matching the original WGLMakie rendering which drew
one outline per region.
"""
function flatten_polygon(geom)
    exterior_ring = Tuple{Float64,Float64}[]
    all_holes = Vector{Vector{Tuple{Float64,Float64}}}[]

    # npolygon/getpolygon work for both Polygon (n=1) and MultiPolygon
    for i in 1:GeoInterface.npolygon(geom)
        poly = GeoInterface.getpolygon(geom, i)
        ext, holes = flatten_ring(poly)
        if isempty(exterior_ring)
            exterior_ring = ext
        end
        append!(all_holes, holes)
    end
    return exterior_ring, all_holes
end

function main()
    println("Reading spatial data...")
    management_areas = GDF.read(GPKG_PATH)
    println("Columns: ", propertynames(management_areas))

    # Sort by centroid latitude, descending (north to south)
    lat_order = sortperm(
        [GDF.centroid(geom)[2] for geom in management_areas.SHAPE]; rev=true
    )
    management_areas = management_areas[lat_order, :]

    region_names = String[]
    all_rings = Vector{Tuple{Float64,Float64}}[]
    all_holes = Vector{Vector{Tuple{Float64,Float64}}}[]
    centroids = Vector{Tuple{Float64,Float64}}()

    for (row_idx, geom) in enumerate(management_areas.SHAPE)
        name = ""
        for col in (:AREA_DESCR, :AREA_TYPE, :PREFACE)
            if hasproperty(management_areas, col) && management_areas[row_idx, col] isa String &&
                !isempty(strip(String(management_areas[row_idx, col])))
                name = strip(String(management_areas[row_idx, col]))
                break
            end
        end
        push!(region_names, isempty(name) ? "Region $(length(region_names)+1)" : name)

        ext_ring, holes = flatten_polygon(geom)
        push!(all_rings, ext_ring)
        append!(all_holes, holes)

        c = GDF.centroid(geom)
        push!(centroids, (Float64(c[1]), Float64(c[2])))
    end

    println("Emitting $(length(region_names)) regions to $OUTPUT_PATH ...")

    # Round coordinates to 5 decimal places (~1 m precision) to keep the
    # emitted Julia file small — full float64 text is ~19 digits per vertex.
    all_rings = [[(round(x; digits=5), round(y; digits=5)) for (x, y) in ring] for ring in all_rings]
    all_holes = [[(round(x; digits=5), round(y; digits=5)) for (x, y) in hole] for hole in all_holes]
    centroids = [(round(x; digits=5), round(y; digits=5)) for (x, y) in centroids]

    open(OUTPUT_PATH, "w") do io
        println(
            io,
            """
#=
generated_geometry.jl — AUTO-GENERATED, do not edit.
Regenerate with: julia --project=.agents/toolenv bin/prepare_geometry.jl
Source: GBR Marine Park Management Areas (GDA-2020) GeoPackage
=#
\"\"\"
Geometry data for GBR Marine Park Management Areas, flattened to typed
arrays so it can cross the WasmGC boundary into @island components.
\"\"\"
"""
        )

        println(io, "const REGION_NAMES::Vector{String} = ")
        show(io, region_names)
        println(io)

        println(io, "const REGION_RINGS::Vector{Vector{Tuple{Float64, Float64}}} = ")
        show(io, all_rings)
        println(io)

        println(io, "const REGION_HOLES::Vector{Vector{Tuple{Float64, Float64}}} = ")
        show(io, all_holes)
        println(io)

        println(io, "const CENTROIDS::Vector{Tuple{Float64, Float64}} = ")
        show(io, centroids)
        println(io)
    end

    println("Done. Regions: ", join(region_names, ", "))
end

end # module

# Run main when executed as a script
if abspath(PROGRAM_FILE) == @__FILE__
    PrepareGeometry.main()
end