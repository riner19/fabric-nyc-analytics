CREATE OR ALTER VIEW dbo.vw_DailyCity AS
SELECT
    d.date_key,
    d.day_name,
    d.is_weekend,
    d.is_us_holiday,
    t.trip_count,
    t.fare_total_usd,
    t.fare_total_eur,
    bg.pm25_background,
    nr.pm25_nearroad,
    nr.no2_nearroad,
    nr.pm25_nearroad - bg.pm25_background AS pm25_delta
FROM dbo.DimDate d
LEFT JOIN (
    SELECT date_key,
           SUM(trip_count)     AS trip_count,
           SUM(fare_total_usd) AS fare_total_usd,
           SUM(fare_total_eur) AS fare_total_eur
    FROM dbo.FactTaxiDaily
    GROUP BY date_key
) t ON t.date_key = d.date_key
LEFT JOIN (
    SELECT f.date_key, AVG(f.pm25_avg) AS pm25_background
    FROM dbo.FactAirQualityDaily f
    JOIN dbo.DimStation s ON s.station_key = f.station_key
    WHERE s.is_background = 1
    GROUP BY f.date_key
) bg ON bg.date_key = d.date_key
LEFT JOIN (
    SELECT f.date_key,
           MAX(f.pm25_avg) AS pm25_nearroad,
           MAX(f.no2_avg)  AS no2_nearroad
    FROM dbo.FactAirQualityDaily f
    JOIN dbo.DimStation s ON s.station_key = f.station_key
    WHERE s.is_near_road = 1
    GROUP BY f.date_key
) nr ON nr.date_key = d.date_key;