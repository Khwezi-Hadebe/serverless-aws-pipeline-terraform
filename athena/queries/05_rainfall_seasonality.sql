-- Total rainfall and when it falls. Most of South Africa gets summer rain, but the
-- south-western Cape gets winter rain, which is why Cape Town's dams fill in winter.
-- winter_share is the fraction of the year's rain that fell from April to September.
SELECT
    city_name,
    ROUND(SUM(precipitation_mm), 0) AS total_rain_mm,
    ROUND(
        SUM(CASE WHEN month(observation_date) BETWEEN 4 AND 9 THEN precipitation_mm ELSE 0 END)
        / NULLIF(SUM(precipitation_mm), 0),
        2
    ) AS winter_share,
    SUM(CASE WHEN precipitation_mm >= 1 THEN 1 ELSE 0 END) AS rain_days,
    ROUND(MAX(precipitation_mm), 0) AS wettest_day_mm
FROM daily_city_weather
GROUP BY city_name
ORDER BY total_rain_mm DESC
