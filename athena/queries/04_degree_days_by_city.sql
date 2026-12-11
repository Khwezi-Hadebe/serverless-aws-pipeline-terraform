-- Heating and cooling degree days (base 18 C), a standard proxy for how much energy
-- people use to heat or cool buildings. A day with a mean of 12 C adds 6 heating
-- degree days; a day with a mean of 25 C adds 7 cooling degree days.
SELECT
    city_name,
    ROUND(SUM(GREATEST(18 - mean_temperature_c, 0)), 0) AS heating_degree_days,
    ROUND(SUM(GREATEST(mean_temperature_c - 18, 0)), 0) AS cooling_degree_days,
    ROUND(
        SUM(GREATEST(18 - mean_temperature_c, 0))
        / NULLIF(
            SUM(GREATEST(18 - mean_temperature_c, 0)) + SUM(GREATEST(mean_temperature_c - 18, 0)),
            0
        ),
        2
    ) AS heating_share,
    SUM(CASE WHEN min_temperature_c <= 0 THEN 1 ELSE 0 END) AS frost_days,
    SUM(CASE WHEN max_temperature_c >= 35 THEN 1 ELSE 0 END) AS days_35c_or_hotter,
    ROUND(MIN(min_temperature_c), 1) AS coldest_c,
    ROUND(MAX(max_temperature_c), 1) AS hottest_c
FROM daily_city_weather
GROUP BY city_name
ORDER BY heating_degree_days DESC
