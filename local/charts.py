"""Draw the README charts from the local query results.

    PYTHONPATH=glue:local uv run python local/charts.py   (or: make charts)

Runs the Athena SQL through DuckDB (see athena_local.py) and saves PNGs to docs/images/.
Uses matplotlib's Figure API directly, so no display or GUI backend is needed.
"""

import logging
from pathlib import Path
from typing import Any

import matplotlib as mpl
from matplotlib.axes import Axes
from matplotlib.figure import Figure

from athena_local import DEFAULT_CURATED, QueryResult, connect, query_files, run_queries
from theme import AQUA_GREEN, FONT_STACK, ICE_BLUE, ICE_BLUE_DEEP, OCEAN, OCEAN_SOFT

PROJECT_ROOT = Path(__file__).resolve().parent.parent
IMAGE_DIR = PROJECT_ROOT / "docs/images"
MONTHS = ["J", "F", "M", "A", "M", "J", "J", "A", "S", "O", "N", "D"]

Row = dict[str, Any]


def apply_theme() -> None:
    logging.getLogger("matplotlib.font_manager").setLevel(logging.ERROR)
    mpl.rcParams.update(
        {
            "font.family": "sans-serif",
            "font.sans-serif": FONT_STACK,
            "font.size": 11,
            "figure.facecolor": ICE_BLUE,
            "axes.facecolor": ICE_BLUE,
            "axes.edgecolor": ICE_BLUE_DEEP,
            "axes.labelcolor": OCEAN,
            "axes.titlecolor": OCEAN,
            "axes.titlesize": 15,
            "axes.titleweight": "semibold",
            "axes.titlelocation": "left",
            "axes.titlepad": 26,
            "axes.spines.top": False,
            "axes.spines.right": False,
            "axes.grid": True,
            "axes.axisbelow": True,
            "grid.color": ICE_BLUE_DEEP,
            "grid.linewidth": 0.8,
            "xtick.color": OCEAN,
            "ytick.color": OCEAN,
            "legend.frameon": False,
            "legend.labelcolor": OCEAN,
            "savefig.dpi": 160,
            "savefig.bbox": "tight",
            "savefig.pad_inches": 0.3,
        }
    )


def records(result: QueryResult) -> list[Row]:
    return [dict(zip(result.columns, row, strict=True)) for row in result.rows]


def new_chart(title: str, note: str, height: float = 5.2) -> tuple[Figure, Axes]:
    fig = Figure(figsize=(9, height))
    ax = fig.subplots()
    ax.set_title(title)
    ax.text(0, 1.02, note, transform=ax.transAxes, color=OCEAN_SOFT, fontsize=10)
    return fig, ax


def solar_chart(solar: list[Row]) -> Figure:
    """Average and midwinter peak sun hours per city; the sunniest city in the accent."""
    rows = sorted(solar, key=lambda r: r["peak_sun_hours"])
    names = [r["city_name"] for r in rows]
    yearly = [r["peak_sun_hours"] for r in rows]
    winter = [r["winter_peak_sun_hours"] for r in rows]
    colours = [OCEAN] * (len(rows) - 1) + [AQUA_GREEN]

    fig, ax = new_chart(
        "Peak sun hours per day, 2025",
        "Wide bar: year average. Thin bar: June and July. kWh per m² per day.",
    )
    ax.barh(names, yearly, color=colours, height=0.6)
    ax.barh(names, winter, color=ICE_BLUE_DEEP, height=0.25)
    for index, value in enumerate(yearly):
        ax.text(value + 0.08, index, f"{value:.1f}", va="center", color=OCEAN, fontsize=10)
    ax.set_xlim(0, 6.8)
    ax.grid(axis="y", visible=False)
    ax.tick_params(axis="y", length=0)
    return fig


def monthly_rain(monthly: list[Row], city: str) -> list[float]:
    city_rows = sorted((r for r in monthly if r["city_name"] == city), key=lambda r: r["month_num"])
    return [r["rain_mm"] for r in city_rows]


def rainfall_chart(monthly: list[Row]) -> Figure:
    """Monthly rain in Johannesburg (summer rainfall) against Cape Town (winter rainfall)."""
    fig, ax = new_chart(
        "Two rainfall seasons, 2025",
        "Monthly rainfall. Cape Town's rain comes in winter, Johannesburg's in summer.",
        height=4.8,
    )
    width = 0.4
    series = [("Johannesburg", OCEAN, -width / 2), ("Cape Town", AQUA_GREEN, width / 2)]
    for city, colour, offset in series:
        positions = [month + offset for month in range(12)]
        ax.bar(positions, monthly_rain(monthly, city), width=width, color=colour, label=city)
    ax.set_xticks(range(12), MONTHS)
    ax.set_ylabel("Rain (mm)")
    ax.grid(axis="x", visible=False)
    ax.legend(loc="upper center", ncols=2)
    return fig


def degree_days_chart(degree_days: list[Row]) -> Figure:
    """Heating degree days to the left, cooling degree days to the right, per city."""
    rows = sorted(degree_days, key=lambda r: r["heating_degree_days"] - r["cooling_degree_days"])
    names = [r["city_name"] for r in rows]
    heating = [-r["heating_degree_days"] for r in rows]
    cooling = [r["cooling_degree_days"] for r in rows]

    fig, ax = new_chart(
        "Heating or cooling? Degree days in 2025",
        "Base 18 °C. Left: need for heating. Right: need for cooling.",
    )
    ax.barh(names, heating, color=OCEAN, height=0.6, label="Heating degree days")
    ax.barh(names, cooling, color=AQUA_GREEN, height=0.6, label="Cooling degree days")
    ax.axvline(0, color=OCEAN, linewidth=1)
    ticks = [-1000, -500, 0, 500, 1000, 1500]
    ax.set_xticks(ticks, [str(abs(tick)) for tick in ticks])
    ax.grid(axis="y", visible=False)
    ax.tick_params(axis="y", length=0)
    ax.legend(loc="upper right")
    return fig


def main() -> None:
    apply_theme()
    results = {r.name: records(r) for r in run_queries(connect(DEFAULT_CURATED), query_files())}
    IMAGE_DIR.mkdir(parents=True, exist_ok=True)
    charts = {
        "solar_potential.png": solar_chart(results["03_solar_potential_by_city"]),
        "rainfall_seasons.png": rainfall_chart(results["06_monthly_city_climate"]),
        "degree_days.png": degree_days_chart(results["04_degree_days_by_city"]),
    }
    for name, fig in charts.items():
        fig.savefig(IMAGE_DIR / name)
        print(f"Saved docs/images/{name}")


if __name__ == "__main__":
    main()
