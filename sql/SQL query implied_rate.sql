SELECT TOP 5
    date_key, fare_total_usd, fare_total_eur,
    fare_total_usd / NULLIF(fare_total_eur, 0) AS implied_rate
FROM dbo.FactTaxiDaily
WHERE fare_total_eur > 0;

SELECT
    (SELECT SUM(trip_count) FROM dbo.FactTaxiDaily) AS gold_trips,
    (SELECT COUNT(*) FROM dbo.FactTaxiDaily f
     LEFT JOIN dbo.DimZone z ON z.zone_key = f.zone_key
     WHERE z.zone_key IS NULL) AS orphan_zones,
    (SELECT COUNT(*) FROM dbo.FactAirQualityDaily f
     LEFT JOIN dbo.DimStation s ON s.station_key = f.station_key
     WHERE s.station_key IS NULL) AS orphan_stations,
    (SELECT COUNT(*) FROM dbo.FactTaxiDaily
     WHERE date_key IS NULL OR zone_key IS NULL) AS null_keys,
    (SELECT COUNT(*) FROM dbo.DimDate d
     LEFT JOIN (SELECT DISTINCT date_key FROM dbo.FactTaxiDaily) t ON t.date_key = d.date_key
     WHERE t.date_key IS NULL) AS missing_taxi_days;

SELECT s.station_name, COUNT(*) AS days
FROM dbo.FactAirQualityDaily f
JOIN dbo.DimStation s ON s.station_key = f.station_key
GROUP BY s.station_name
ORDER BY days;