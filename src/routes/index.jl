# index.jl — SSR route for the DHW→SST dashboard.
#
# Renders the static page with the interactive MapIsland component.
# The island hydrates on the client via WasmGC.

() -> begin
    Div(
        :class => "max-w-4xl mx-auto px-4 py-8 space-y-8",
        # Header
        Div(
            :class => "space-y-2",
            H1(:class => "text-3xl font-bold tracking-tight", "DHW to Sea Surface Temperature"),
            P(
                :class => "text-sm text-gray-600",
                "Estimate how hot ocean water must get to reach a target Degree Heating Week ",
                "value across the four Great Barrier Reef management regions.",
            ),
        ),
        # Interactive map island
        MapIsland(),
        # Explanation section
        Div(
            :class => "prose prose-sm max-w-none space-y-4",
            H2(:class => "text-xl font-semibold", "Explanation"),
            P(
                "This dashboard assists in determining how hot in terms of sea surface temperature ",
                "(in °C) ocean water has to get on average over a reported period to achieve a ",
                "specified Degree Heating Week (DHW) across the four management regions of the ",
                "Great Barrier Reef. The bleaching threshold methodology as described by NOAA is ",
                "adopted here. The threshold is determined as +1°C an average historic Maximum ",
                "Monthly Mean (MMM) for each Regional Virtual Station. The reference period used ",
                "to determine the historic MMM is 1985 - 1990, plus 1993.",
            ),
            P(
                "Reported annual Maximum DHWs use a 12-week rolling mean. For the target DHW to be ",
                "reached, accumulation of the indicated temperature must be consistently maintained ",
                "for any 12-week period over the year.",
            ),
            P("DHW is the accumulation of heat stress, rather than a duration."),
            P("To give a simplified example:"),
            Ul(
                :class => "list-disc pl-6 space-y-1",
                Li("+1°C above threshold for 8 weeks (within the 12-week window) is 8 DHW"),
                Li("+2°C above threshold for 4 weeks (within the 12-week window) is also 8 DHW"),
                Li("+4°C above threshold for 2 weeks then +0°C for 10 weeks is also 8 DHW"),
            ),
            P("Further detail on the methodology can be found in the links below:"),
            Ul(
                :class => "list-disc pl-6 space-y-1",
                Li(
                    A(
                        :href => "https://coralreefwatch.noaa.gov/product/5km/methodology.php",
                        :class => "text-blue-600 hover:underline",
                        "Section 3 - Climatology in Methodology",
                    ),
                ),
                Li(
                    A(
                        :href => "https://coralreefwatch.noaa.gov/product/vs/description.php#graphs",
                        :class => "text-blue-600 hover:underline",
                        "Time Series",
                    ),
                ),
            ),
            P("Bleaching threshold values were taken directly from NOAA datasets published here:"),
            Ul(
                :class => "list-disc pl-6 space-y-1",
                Li(
                    A(
                        :href => "https://coralreefwatch.noaa.gov/product/vs/timeseries/great_barrier_reef.php",
                        :class => "text-blue-600 hover:underline",
                        "GBR datasets",
                    ),
                ),
            ),
        ),
    )
end