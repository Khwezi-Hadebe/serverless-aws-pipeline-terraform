-- Which cities get the most sun, and what would a typical 5 kW rooftop system produce?
-- Rough estimate: daily yield (kWh) = peak sun hours x 5 kWp x 0.75 performance ratio.
-- The 0.75 covers panel temperature, inverter and wiring losses; it is a rule of thumb,
-- not a design figure.
WITH by_city AS (
    SELECT
        city_name,
        province,
        AVG(solar_irradiation_kwh_m2) AS peak_sun_hours,
        MIN(solar_irradiation_kwh_m2) AS worst_day_kwh_m2,
        COUNT(*) AS days
    FROM daily_city_weather
    GROUP BY city_name, province
),
winter AS (
    -- June and July: the shortest days, when a system's output is lowest.
    SELECT city_name, AVG(solar_irradiation_kwh_m2) AS winter_peak_sun_hours
    FROM daily_city_weather
    WHERE month(observation_date) IN (6, 7)
    GROUP BY city_name
)
SELECT
    RANK() OVER (ORDER BY b.peak_sun_hours DESC) AS solar_rank,
    b.city_name,
    b.province,
    ROUND(b.peak_sun_hours, 2) AS peak_sun_hours,
    ROUND(w.winter_peak_sun_hours, 2) AS winter_peak_sun_hours,
    ROUND(b.worst_day_kwh_m2, 2) AS worst_day_kwh_m2,
    ROUND(b.peak_sun_hours * 5 * 0.75, 1) AS est_5kw_daily_kwh,
    ROUND(b.peak_sun_hours * 5 * 0.75 * 365, 0) AS est_5kw_annual_kwh
FROM by_city AS b
JOIN winter AS w ON w.city_name = b.city_name
ORDER BY solar_rank
