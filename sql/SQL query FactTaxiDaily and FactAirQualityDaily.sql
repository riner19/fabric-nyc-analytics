DROP TABLE IF EXISTS dbo.FactTaxiDaily;
CREATE TABLE dbo.FactTaxiDaily AS
SELECT
    a.date_key,
    a.zone_key,
    a.trip_count,
    a.passenger_total,
    a.distance_total_mi,
    a.fare_total_usd,
    a.fare_total_usd / f.rate_usd_per_eur AS fare_total_eur,
    a.fare_avg_usd,
    a.duration_avg_min,
    a.cbd_fee_total_usd
FROM (
    SELECT
        pickup_date           AS date_key,
        pickup_zone_id        AS zone_key,
        COUNT(*)              AS trip_count,
        SUM(passenger_count)  AS passenger_total,
        SUM(trip_distance_mi) AS distance_total_mi,
        SUM(total_usd)        AS fare_total_usd,
        AVG(total_usd)        AS fare_avg_usd,
        AVG(duration_min)     AS duration_avg_min,
        SUM(cbd_fee_usd)      AS cbd_fee_total_usd
    FROM LH_Silver.dbo.silver_taxi
    GROUP BY pickup_date, pickup_zone_id
) a
JOIN dbo.DimFX f ON f.date_key = a.date_key;

DROP TABLE IF EXISTS dbo.FactAirQualityDaily;
CREATE TABLE dbo.FactAirQualityDaily AS
SELECT
    obs_date   AS date_key,
    station_id AS station_key,
    pm25_avg, pm25_max,
    no2_avg,  no2_max,
    pm25_hours, no2_hours,
    pm25_coverage, no2_coverage
FROM LH_Silver.dbo.silver_air_daily
WHERE obs_date >= '2025-01-01' AND obs_date < '2025-04-01';