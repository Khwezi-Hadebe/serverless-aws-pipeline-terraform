-- One row per city per day, built from the hourly table. Later queries use this view.
-- Solar: Open-Meteo radiation is the mean W/m2 over each hour, so summing 24 hours
-- gives Wh/m2 for the day; divided by 1000 that is kWh/m2, also called "peak sun hours".
CREATE OR REPLACE VIEW daily_city_weather AS
SELECT
    city,
    city_name,
    province,
    CAST(observation_date AS DATE) AS observation_date,
    COUNT(*) AS hours_recorded,
    MIN(temperature_c) AS min_temperature_c,
    MAX(temperature_c) AS max_temperature_c,
    AVG(temperature_c) AS mean_temperature_c,
    SUM(precipitation_mm) AS precipitation_mm,
    AVG(relative_humidity_pct) AS mean_relative_humidity_pct,
    AVG(cloud_cover_pct) AS mean_cloud_cover_pct,
    MAX(wind_speed_kmh) AS max_wind_speed_kmh,
    SUM(shortwave_radiation_wm2) / 1000.0 AS solar_irradiation_kwh_m2
FROM hourly_weather
GROUP BY city, city_name, province, observation_date
