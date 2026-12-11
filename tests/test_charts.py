"""Smoke tests: each chart draws from rows shaped like the query results."""

from charts import degree_days_chart, rainfall_chart, solar_chart
from theme import AQUA_GREEN

CITIES = ["Cape Town", "Johannesburg", "Upington"]


def test_solar_chart_highlights_the_sunniest_city() -> None:
    rows = [
        {"city_name": city, "peak_sun_hours": 5.0 + i, "winter_peak_sun_hours": 3.0}
        for i, city in enumerate(CITIES)
    ]
    ax = solar_chart(rows).axes[0]
    yearly_bars = ax.patches[: len(CITIES)]
    assert [bar.get_width() for bar in yearly_bars] == [5.0, 6.0, 7.0]
    assert yearly_bars[-1].get_facecolor()[:3] == tuple(
        int(AQUA_GREEN[i : i + 2], 16) / 255 for i in (1, 3, 5)
    )


def test_rainfall_chart_has_twelve_months_per_city() -> None:
    rows = [
        {"city_name": city, "month_num": month, "rain_mm": float(month)}
        for city in ("Cape Town", "Johannesburg")
        for month in range(1, 13)
    ]
    assert len(rainfall_chart(rows).axes[0].patches) == 24


def test_degree_days_chart_draws_heating_to_the_left() -> None:
    rows = [
        {"city_name": city, "heating_degree_days": 100.0, "cooling_degree_days": 50.0}
        for city in CITIES
    ]
    widths = [bar.get_width() for bar in degree_days_chart(rows).axes[0].patches]
    assert widths == [-100.0] * 3 + [50.0] * 3
