-- Is the data complete? Every city should have 24 hours for every day, with no gaps
-- in the measurements. Run this first after a load.
SELECT
    city_name,
    MIN(observation_date) AS first_day,
    MAX(observation_date) AS last_day,
    COUNT(DISTINCT observation_date) AS days,
    COUNT(*) AS hourly_rows,
    COUNT(DISTINCT observation_date) * 24 - COUNT(*) AS missing_hours,
    SUM(CASE WHEN temperature_c IS NULL THEN 1 ELSE 0 END) AS null_temperatures,
    SUM(CASE WHEN shortwave_radiation_wm2 IS NULL THEN 1 ELSE 0 END) AS null_radiation,
    COUNT(*) - COUNT(DISTINCT observed_at) AS duplicate_hours
FROM hourly_weather
GROUP BY city_name
ORDER BY city_name
