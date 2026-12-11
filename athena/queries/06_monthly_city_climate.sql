-- Month-by-month profile per city: the table behind the README charts.
SELECT
    city_name,
    year(observation_date) AS year_num,
    month(observation_date) AS month_num,
    ROUND(AVG(mean_temperature_c), 1) AS mean_temperature_c,
    ROUND(SUM(precipitation_mm), 0) AS rain_mm,
    ROUND(AVG(solar_irradiation_kwh_m2), 2) AS peak_sun_hours
FROM daily_city_weather
GROUP BY city_name, year(observation_date), month(observation_date)
ORDER BY city_name, year_num, month_num
