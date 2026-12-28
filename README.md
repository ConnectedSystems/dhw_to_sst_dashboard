# DHW to SST Dashboard

A dashboard to help assist how hot (in terms of sea surface temperature; °C)
ocean water has to get to achieve a specified DHW in the Great Barrier Reef.

As noted by NOAA:

> There is a risk of coral bleaching when the DHW value reaches 4 °C-weeks.
> By the time the DHW value reaches 8 °C-weeks, reef-wide coral bleaching with mortality of
> heat-sensitive corals is likely. If the accumulated heat stress continues to build further
> and exceeds a DHW value of 12 °C-weeks, multi-species mortality becomes likely. At a DHW
> greater than or equal to 16 °C-weeks, there is a risk of severe, multi-species mortality
> (in >50% of corals), and at a DHW greater than or equal to 20 °C-weeks, near complete
> mortality (in >80% of corals) is likely.
\- https://coralreefwatch.noaa.gov/product/5km/index_5km_dhw.php

This dashboard assists in determining how hot (in terms of sea surface temperature;
degrees celcius) ocean water has to get to achieve a specified DHW across the
four management regions of the Great Barrier Reef. The bleaching threshold
methodology as described by NOAA is adopted here.

The baseline reference period is 1985 - 1990 plus 1993. The Maximum of the Monthly Mean
SST climatology is then defined as the warmest of the 12 monthly mean climatology values
for each pixel around the world, indicating the upper limit of "usual" temperature.

The bleaching threshold is determined as +1°C an average historic Maximum Monthly
Mean (MMM) for a particular Regional Virtual Station.

The thresholds for each region are specified in the datasets downloaded from NOAA on
2025-06-12 (18:10 AEDT), available [here](https://coralreefwatch.noaa.gov/product/vs/timeseries/great_barrier_reef.php)

Further detail on the bleaching threshold methodology can be found in the links
below:
- [Methodology](https://coralreefwatch.noaa.gov/product/5km/methodology.php)
- [Time Series](https://coralreefwatch.noaa.gov/product/vs/description.php#graphs)

Bleaching threshold values were taken directly from NOAA datasets published here:
- [GBR datasets](https://coralreefwatch.noaa.gov/product/vs/timeseries/great_barrier_reef.php)

## Setup

Requires Julia 1.13 or later.

```bash
julia --project=. -e 'using Pkg; Pkg.instantiate()'
```

## Usage

### Development server (with hot module replacement)

```bash
julia --project=. app.jl dev
```

Open the printed URL in a browser. Changes to files under `src/` trigger
surgical HMR — no full page reload. **Use this for all iteration**: islands
compile in the background without `wasm-opt` (`optimize_wasm=false` by
default), so figure changes appear in seconds-to-minutes instead of the
10–30 minute full `build`.

### Static build (zero-server deployment)

```bash
julia --project=. app.jl build
```

This produces a `dist/` directory containing:
- `index.html` — fully rendered page with embedded WasmGC module
- `wasm/` — compiled WebAssembly modules for each island
- `styles.css` — generated Tailwind CSS

Deploy `dist/` to any static host (Netlify, S3, nginx, etc.).
No Julia runtime is needed at request time.

### Deployment (release-driven)

The public site is deployed from **GitHub Releases**, not from a branch push:

1. Push to `main`, then create/publish a GitHub release (e.g. `v1.2.0`).
2. The [Release Build](.github/workflows/release-build.yml) CI workflow
   builds the site (full `wasm-opt` optimisation) and attaches `dist.zip`
   to that release.
3. On the server, run [`scripts/update_site.sh`](scripts/update_site.sh),
   which pulls the most recent released `dist.zip` and installs it into the
   web root (cron-friendly; only swaps in after download+unzip succeed):

   ```bash
   scripts/update_site.sh --repo ConnectedSystems/dhw_to_sst_dashboard \
       --dest /var/www/dhw-dashboard
   ```

   Requires the GitHub CLI (`gh`, authenticated) and `unzip`.

#### Fast local builds

```bash
julia --project=. app.jl build --no-optim
```

Skips the Binaryen `wasm-opt` optimisation pass (which is deliberately
single-threaded, `BINARYEN_CORES=1`). Useful for local verification builds;
keep the default optimised build for CI/releases. Note the whole island is
recompiled on any `src/` change — the WasmTarget cache is file-granular, so
there is no per-function incremental compilation.

### Preview built site locally

```bash
julia --project=. app.jl preview --port 4177
```

### Regenerate geometry data

The GBR management area polygons are pre-processed from a GeoPackage into
typed Julia arrays (`src/generated_geometry.jl`) so they can cross the
WasmGC boundary. To regenerate after updating the source data:

```bash
julia --project=.agents/toolenv bin/prepare_geometry.jl
```

(The `.agents/toolenv` environment contains GeoDataFrames.jl, a build-time
dependency only.)

## Architecture

- **`app.jl`** — Therapy.jl application entry point; registers WasmMakie as
  the Canvas2D provider and starts the dev/build/preview server.
- **`src/dhw_logic.jl`** — Pure DHW→SST calculation logic (no UI dependencies).
- **`src/generated_geometry.jl`** — Auto-generated typed arrays of GBR
  management area polygons, centroids, and labels.
- **`src/components/build_figure.jl`** — Pure WasmMakie figure construction
  function (`build_figure(dhw::Float64)`).
- **`src/components/MapIsland.jl`** — `@island` component compiled to
  WasmGC: number input for DHW, Update button, reactive canvas rendering.
- **`src/routes/index.jl`** — SSR route: static HTML page with the interactive
  island and explanation text.
- **`bin/prepare_geometry.jl`** — Build-time script to flatten GeoPackage
  polygons into typed Julia arrays.
- **`src/generated_coastline.jl`** — Auto-generated typed arrays of the
  Natural Earth 110m coastline clipped to the GBR area of interest
  (regenerate with `.agents/extract_coastline.jl`).

## Deployment (GitHub CI + release artifact)

The static build is produced via GitHub Actions (`.github/workflows/deploy.yml`).
It does **not** deploy to GitHub Pages — instead, the build is attached as an
artifact on a rolling release, and a separate workflow pulls the most recent
artifact from this repo.

1. On push to `main`, the workflow sets up Julia 1.13, instantiates the
   project, and runs `app.jl build`.
2. The `~/.julia/therapy-wasm-cache` directory is cached between runs —
   this holds the WasmGC compilation artifacts, turning 10–30 minute cold
   compiles into fast incremental rebuilds when only non-figure code changes.
3. The resulting `dist/` is zipped and attached to a `latest-build` release
   (previous `latest-build` releases are deleted, so exactly one artifact
   holding the most recent build always exists).

A downstream workflow can pull the latest build with:

```bash
gh release download latest-build --repo <owner>/dhw_to_sst_dashboard --pattern 'dist.zip'
```

and then serve the unzipped contents from any static host.

To enable: push the repo to GitHub, then in the repository settings set
**Settings → Pages → Source → GitHub Actions**. Every push to `main` will
then build and deploy automatically.
